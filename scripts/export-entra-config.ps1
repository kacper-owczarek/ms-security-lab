#Requires -Version 7.2
#Requires -Modules Microsoft.Graph.Authentication
<#
.SYNOPSIS
  Exports Entra ID security configuration to sanitized JSON for the public repository.

.DESCRIPTION
  Read-only. Exports Conditional Access policies, named locations, authentication strengths,
  the authentication methods policy and the authorization policy (user consent settings).
  Tenant-specific values are replaced before anything is written (ADR 0001):
    - tenant ID                      -> <tenant-id>
    - verified domains               -> <domain>, <tenant>.onmicrosoft.com
    - users, groups, service principals referenced by ID -> <user:alias>, <group:name>, <sp:name>
    - IP ranges of named locations   -> <ip-range>
    - object IDs, timestamps and OData metadata are dropped
  Well-known Microsoft IDs (role templates, first-party apps, FIDO2 AAGUIDs) stay as they are.
  GUIDs that remain are listed at the end for a manual check before committing.

  Run with Global Reader active in PIM. Graph consent: for yourself only.

.EXAMPLE
  ./scripts/export-entra-config.ps1
#>
[CmdletBinding()]
param(
    [string]$OutDir = (Join-Path $PSScriptRoot '..' 'config-exports' 'entra')
)
$ErrorActionPreference = 'Stop'

Connect-MgGraph -Scopes 'Policy.Read.All', 'Directory.Read.All' -NoWelcome
$tenantId = (Get-MgContext).TenantId

function Get-GraphAll([string]$Uri) {
    $items = @()
    do {
        $page = Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject
        if ($null -ne $page.value) { $items += $page.value } else { $items += $page }
        $Uri = $page.'@odata.nextLink'
    } while ($Uri)
    return $items
}

# Strip volatile metadata. Only the top-level object ID is dropped: nested IDs (for example
# the target groups of an authentication method) carry meaning and are mapped to names instead.
function Remove-Metadata($Node, [int]$Depth = 0) {
    if ($null -eq $Node -or $Node -is [string] -or $Node -is [valuetype]) { return $Node }
    if ($Node -is [System.Collections.IEnumerable]) {
        return , @($Node | ForEach-Object { Remove-Metadata $_ ($Depth + 1) })   # comma keeps arrays as arrays
    }
    $clean = [ordered]@{}
    foreach ($p in $Node.PSObject.Properties) {
        if ($Depth -eq 0 -and $p.Name -eq 'id') { continue }
        if ($p.Name -in 'createdDateTime', 'modifiedDateTime', 'lastModifiedDateTime', 'deletedDateTime', '@odata.context') { continue }
        # Public addresses of offices and homes never go to the repository
        if ($p.Name -eq 'cidrAddress') { $clean[$p.Name] = '<ip-range>'; continue }
        if ($p.Name -like '*@odata.*' -or $p.Name -like '@odata.*' -and $p.Name -ne '@odata.type') { continue }
        $clean[$p.Name] = Remove-Metadata $p.Value ($Depth + 1)
    }
    return [pscustomobject]$clean
}

$exports = [ordered]@{
    'conditional-access'       = Get-GraphAll 'v1.0/identity/conditionalAccess/policies'
    'named-locations'          = Get-GraphAll 'v1.0/identity/conditionalAccess/namedLocations'
    'authentication-strengths' = Get-GraphAll 'v1.0/policies/authenticationStrengthPolicies' | Where-Object policyType -eq 'custom'
    'authentication-methods'   = @(Get-GraphAll 'v1.0/policies/authenticationMethodsPolicy')
    'authorization-policy'     = @(Get-GraphAll 'v1.0/policies/authorizationPolicy')
}

# Build the replacement map: tenant, domains, then every directory object referenced by ID
$map = [ordered]@{ $tenantId = '<tenant-id>' }
$org = Get-GraphAll 'v1.0/organization'
# Longest domain first, so lab.example.com is replaced before example.com
foreach ($d in $org.verifiedDomains | Sort-Object { $_.name.Length } -Descending) {
    $map[$d.name] = if ($d.name -like '*.onmicrosoft.com') { '<tenant>.onmicrosoft.com' } else { '<domain>' }
}
$guidPattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
$allJson = $exports.Values | ConvertTo-Json -Depth 30
$ids = @([regex]::Matches($allJson, $guidPattern).Value | Sort-Object -Unique | Where-Object { $_ -ne $tenantId })
for ($i = 0; $i -lt $ids.Count; $i += 1000) {
    $batch = $ids[$i..([Math]::Min($i + 999, $ids.Count - 1))]
    $body = @{ ids = $batch; types = @('user', 'group', 'servicePrincipal') } | ConvertTo-Json
    $resolved = Invoke-MgGraphRequest -Method POST -Uri 'v1.0/directoryObjects/getByIds' -Body $body -OutputType PSObject
    foreach ($o in $resolved.value) {
        $map[$o.id] = switch -Wildcard ($o.'@odata.type') {
            '*user'             { "<user:$(($o.userPrincipalName -split '@')[0])>" }
            '*group'            { "<group:$($o.displayName)>" }
            '*servicePrincipal' { "<sp:$($o.displayName)>" }
        }
    }
}

# Named configuration objects inside the exports (for example passkey profiles) are mapped to their names.
# Built-in objects with 00000000-... IDs are Microsoft constants and stay as they are.
function Add-NamedIds($Node) {
    if ($null -eq $Node -or $Node -is [string] -or $Node -is [valuetype]) { return }
    if ($Node -is [System.Collections.IEnumerable]) { foreach ($n in $Node) { Add-NamedIds $n }; return }
    $name = $Node.displayName ?? $Node.name
    if ($Node.id -match "^$guidPattern$" -and $name -and $Node.id -notlike '00000000-*' -and -not $map.Contains($Node.id)) {
        $map[$Node.id] = "<$name>"
    }
    foreach ($p in $Node.PSObject.Properties) { Add-NamedIds $p.Value }
}
foreach ($v in $exports.Values) { Add-NamedIds $v }

function ConvertTo-Sanitized([object]$Object) {
    $json = Remove-Metadata $Object | ConvertTo-Json -Depth 30
    foreach ($key in $map.Keys) { $json = $json -replace [regex]::Escape($key), $map[$key] }
    return $json
}

function Get-SafeName([string]$Name) { ($Name -replace '[^\w\- ]', '' -replace '\s+', '-' -replace '-{2,}', '-').Trim('-') }

$written = @()
foreach ($kind in $exports.Keys) {
    $dir = Join-Path $OutDir $kind
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Get-ChildItem -Path $dir -Filter *.json | Remove-Item   # removed policies disappear from the export too
    foreach ($item in $exports[$kind]) {
        $name = if ($item.displayName) { Get-SafeName $item.displayName } else { $kind }
        $path = Join-Path $dir "$name.json"
        ConvertTo-Sanitized $item | Set-Content -Path $path -Encoding utf8NoBOM
        $written += $path
    }
}

# Report what is left for the manual check
$leftover = $written | ForEach-Object { Select-String -Path $_ -Pattern $guidPattern -AllMatches } |
    ForEach-Object { $_.Matches.Value } | Sort-Object -Unique
Write-Host "Written $($written.Count) files to $OutDir"
if ($leftover) {
    Write-Host "GUIDs left in the export (expected: role templates, Microsoft apps, AAGUIDs). Check before committing:"
    $leftover | ForEach-Object { Write-Host "  $_" }
}
Disconnect-MgGraph | Out-Null
