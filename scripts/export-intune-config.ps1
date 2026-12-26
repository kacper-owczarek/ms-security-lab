#Requires -Version 7.2
#Requires -Modules Microsoft.Graph.Authentication
<#
.SYNOPSIS
  Exports Intune policies to short, sanitized JSON for the public repository.

.DESCRIPTION
  Read-only. Exports settings catalog and endpoint security policies (including the security
  baseline and Endpoint Privilege Management) and compliance policies, with their assignments.
  Settings are flattened to "definition ID: value", so a change in one setting is a one-line diff.
  Before anything is written (ADR 0001):
    - tenant ID and verified domains are replaced with placeholders
    - assignments show group names instead of object IDs
    - secret values and Defender onboarding packages are replaced with <redacted>
  GUIDs that remain are listed at the end for a manual check before committing.

  Run on the managed admin device with an Intune reader role active in PIM (Global Reader).
  Graph consent: for yourself only.

.EXAMPLE
  ./export-intune-config.ps1 -OutDir "$HOME\Downloads\export\intune"
#>
[CmdletBinding()]
param(
    [string]$OutDir = (Join-Path $PSScriptRoot '..' 'config-exports' 'intune')
)
$ErrorActionPreference = 'Stop'

Connect-MgGraph -Scopes 'DeviceManagementConfiguration.Read.All', 'Directory.Read.All' -NoWelcome
$tenantId = (Get-MgContext).TenantId
$guidPattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'

function Get-GraphAll([string]$Uri) {
    do {
        $page = Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject
        $page.value
        $Uri = $page.'@odata.nextLink'
    } while ($Uri)
}

# One setting instance -> entries in $Into. Children of a choice or a group are added next to it;
# repeated groups (for example firewall or elevation rules) stay as a list of objects.
function Add-Setting($Instance, [System.Collections.IDictionary]$Into) {
    $id = $Instance.settingDefinitionId
    switch -Wildcard ($Instance.'@odata.type') {
        '*ChoiceSettingInstance' {
            $Into[$id] = ([string]$Instance.choiceSettingValue.value) -replace "^$([regex]::Escape($id))_", ''
            foreach ($c in $Instance.choiceSettingValue.children) { Add-Setting $c $Into }
        }
        '*ChoiceSettingCollectionInstance' {
            $Into[$id] = @($Instance.choiceSettingCollectionValue | ForEach-Object { ([string]$_.value) -replace "^$([regex]::Escape($id))_", '' })
            foreach ($v in $Instance.choiceSettingCollectionValue) { foreach ($c in $v.children) { Add-Setting $c $Into } }
        }
        '*SimpleSettingInstance' { $Into[$id] = Get-SimpleValue $id $Instance.simpleSettingValue }
        '*SimpleSettingCollectionInstance' {
            $Into[$id] = @($Instance.simpleSettingCollectionValue | ForEach-Object { Get-SimpleValue $id $_ })
        }
        '*GroupSettingCollectionInstance' {
            $Into[$id] = @(foreach ($g in $Instance.groupSettingCollectionValue) {
                    $entry = [ordered]@{}
                    foreach ($c in $g.children) { Add-Setting $c $entry }
                    [pscustomobject]$entry
                })
        }
        default { $Into[$id] = "<unsupported type: $($Instance.'@odata.type')>" }
    }
}

function Get-SimpleValue([string]$Id, $Value) {
    if ($Value.'@odata.type' -like '*SecretSettingValue' -or $Id -match 'onboarding|offboarding') { return '<redacted>' }
    return $Value.value
}

$policies = @(Get-GraphAll 'beta/deviceManagement/configurationPolicies')
$compliance = @(Get-GraphAll 'beta/deviceManagement/deviceCompliancePolicies?$expand=assignments')
$assignments = @{}
foreach ($p in $policies) { $assignments[$p.id] = @(Get-GraphAll "beta/deviceManagement/configurationPolicies/$($p.id)/assignments") }
foreach ($p in $compliance) { $assignments[$p.id] = @($p.assignments) }

# Group IDs used in assignments -> names
$groupNames = @{}
$groupIds = @($assignments.Values | ForEach-Object { $_ } | ForEach-Object { $_.target.groupId } | Where-Object { $_ } | Sort-Object -Unique)
if ($groupIds) {
    $body = @{ ids = $groupIds; types = @('group') } | ConvertTo-Json
    $resolved = Invoke-MgGraphRequest -Method POST -Uri 'v1.0/directoryObjects/getByIds' -Body $body -OutputType PSObject
    foreach ($g in $resolved.value) { $groupNames[$g.id] = $g.displayName }
}

function Get-AssignmentList([string]$PolicyId) {
    return @(foreach ($a in $assignments[$PolicyId]) {
            $group = if ($a.target.groupId) { $groupNames[$a.target.groupId] ?? '<unknown group>' }
            switch -Wildcard ($a.target.'@odata.type') {
                '*.exclusionGroupAssignmentTarget' { "exclude: $group" }
                '*.groupAssignmentTarget'          { "include: $group" }
                '*.allDevicesAssignmentTarget'     { 'include: all devices' }
                '*.allLicensedUsersAssignmentTarget' { 'include: all users' }
            }
        }) | Sort-Object -Unique
}

$replace = [ordered]@{ $tenantId = '<tenant-id>' }
$org = Get-GraphAll 'v1.0/organization'
# Longest domain first, so lab.example.com is replaced before example.com
foreach ($d in $org.verifiedDomains | Sort-Object { $_.name.Length } -Descending) {
    $replace[$d.name] = if ($d.name -like '*.onmicrosoft.com') { '<tenant>.onmicrosoft.com' } else { '<domain>' }
}

$script:written = @()
function Write-Policy([string]$Kind, [string]$Name, $Object) {
    $dir = Join-Path $OutDir $Kind
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $json = $Object | ConvertTo-Json -Depth 30
    foreach ($key in $replace.Keys) { $json = $json -replace [regex]::Escape($key), $replace[$key] }
    $safe = ($Name -replace '[^\w\- ]', '' -replace '\s+', '-' -replace '-{2,}', '-').Trim('-')
    $path = Join-Path $dir "$safe.json"
    if ($script:written -contains $path) { throw "Two policies would be written to $path. Rename one of them." }
    $json | Set-Content -Path $path -Encoding utf8NoBOM
    $script:written += $path
}

foreach ($kind in 'configuration', 'compliance') {   # removed policies disappear from the export too
    $dir = Join-Path $OutDir $kind
    if (Test-Path $dir) { Get-ChildItem -Path $dir -Filter *.json | Remove-Item }
}

foreach ($p in $policies) {
    $settings = [ordered]@{}
    foreach ($s in @(Get-GraphAll "beta/deviceManagement/configurationPolicies/$($p.id)/settings")) {
        Add-Setting $s.settingInstance $settings
    }
    Write-Policy 'configuration' $p.name ([ordered]@{
            name         = $p.name
            description  = $p.description
            template     = (@($p.templateReference.templateDisplayName, $p.templateReference.templateDisplayVersion) | Where-Object { $_ }) -join ' '
            technologies = $p.technologies
            assignments  = @(Get-AssignmentList $p.id)
            settings     = $settings
        })
}

$skip = 'id', 'version', 'createdDateTime', 'lastModifiedDateTime', 'roleScopeTagIds', 'assignments', 'displayName', 'description', '@odata.type'
foreach ($p in $compliance) {
    $settings = [ordered]@{}
    foreach ($prop in $p.PSObject.Properties | Sort-Object Name) {
        if ($prop.Name -in $skip -or $prop.Name -like '*@odata*' -or $null -eq $prop.Value) { continue }
        $settings[$prop.Name] = $prop.Value
    }
    Write-Policy 'compliance' $p.displayName ([ordered]@{
            name        = $p.displayName
            description = $p.description
            type        = $p.'@odata.type' -replace '^#microsoft\.graph\.', ''
            assignments = @(Get-AssignmentList $p.id)
            settings    = $settings
        })
}

$leftover = $script:written | ForEach-Object { Select-String -Path $_ -Pattern $guidPattern -AllMatches } |
    ForEach-Object { $_.Matches.Value } | Sort-Object -Unique
Write-Host "Written $($script:written.Count) files to $OutDir"
if ($leftover) {
    Write-Host 'GUIDs left in the export (expected: setting identifiers). Check before committing:'
    $leftover | ForEach-Object { Write-Host "  $_" }
}
Disconnect-MgGraph | Out-Null
