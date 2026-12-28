#Requires -Version 7.2
#Requires -Modules ExchangeOnlineManagement
<#
.SYNOPSIS
  Exports mail protection and Purview configuration to sanitized JSON for the public repository.

.DESCRIPTION
  Read-only. Exports preset security policies, DKIM state and user reported settings (Defender for
  Office 365), and sensitivity labels, label policies, DLP policies with rules and insider risk
  policies (Purview). Only the properties listed below are written, never whole objects.
  Before anything is written (ADR 0001) the tenant ID and accepted domains are replaced with
  placeholders and label IDs with label names. GUIDs and mail addresses that remain are listed at
  the end for a manual check before committing.

  Run on the managed admin device with Global Reader active in PIM.
  Insider risk policies need a role in the Insider Risk Management role group and are skipped without it.
  Defender for Cloud Apps policies are not exported; the stage 4 report describes them.

.EXAMPLE
  ./export-m365-config.ps1 -OutDir "$HOME\Downloads\export\m365"
#>
[CmdletBinding()]
param(
    [string]$OutDir = (Join-Path $PSScriptRoot '..' 'config-exports' 'm365')
)
$ErrorActionPreference = 'Stop'

Connect-ExchangeOnline -ShowBanner:$false
Connect-IPPSSession -ShowBanner:$false

# Tenant and domains -> placeholders; longest domain first, so lab.example.com goes before example.com
$replace = [ordered]@{}
foreach ($id in (Get-ConnectionInformation).TenantID | Where-Object { $_ } | Sort-Object -Unique) { $replace["$id"] = '<tenant-id>' }
$domains = @((Get-AcceptedDomain).DomainName | ForEach-Object { "$_" } | Sort-Object Length -Descending)
if (-not $domains) { throw 'No accepted domains returned: the export could not be sanitized.' }
foreach ($d in $domains) { $replace[$d] = if ($d -like '*.onmicrosoft.com') { '<tenant>.onmicrosoft.com' } else { '<domain>' } }

# Several sublabels share a name ("All Employees"), so labels are written with their parent
$labels = @(Get-Label)
$labelNames = @{}; foreach ($l in $labels) { $labelNames["$($l.Guid)"] = $l.DisplayName }
function Get-LabelPath($Label) {
    $parent = if ($Label.ParentId) { $labelNames["$($Label.ParentId)"] }
    if ($parent) { "$parent / $($Label.DisplayName)" } else { $Label.DisplayName }
}
foreach ($l in $labels) { foreach ($id in $l.Guid, $l.ImmutableId) { if ($id) { $replace["$id"] = "<label:$(Get-LabelPath $l)>" } } }

# Values that are JSON inside a string become objects; locations and groups become their names
function ConvertTo-Plain($Value) {
    if ($Value -is [string]) {
        if ($Value -match '^\s*[\[{]') { try { return , ($Value | ConvertFrom-Json) } catch { return $Value } }
        return $Value
    }
    if ($null -eq $Value -or $Value -is [bool] -or $Value -is [int] -or $Value -is [long]) { return $Value }
    if ($Value -is [System.Collections.IDictionary]) {
        $h = [ordered]@{}
        foreach ($k in $Value.Keys | Sort-Object) { $h["$k"] = ConvertTo-Plain $Value[$k] }
        return $h
    }
    if ($Value -is [System.Collections.IEnumerable]) { return , @($Value | ForEach-Object { ConvertTo-Plain $_ }) }
    if ($Value.PSObject.Properties['DisplayName'] -and $Value.DisplayName) { return "$($Value.DisplayName)" }
    return "$Value"
}

$script:written = @()
function Export-Object([string]$Kind, [string]$Name, $Object, [string[]]$Property) {
    $clean = [ordered]@{}
    foreach ($p in $Property) {
        $value = ConvertTo-Plain $Object.$p
        if ($null -eq $value -or ($value -is [string] -and -not $value) -or ($value -is [array] -and -not $value.Count)) { continue }
        $clean[$p] = $value
    }
    $json = $clean | ConvertTo-Json -Depth 30
    foreach ($key in $replace.Keys) { $json = $json -replace [regex]::Escape($key), $replace[$key] }
    # Encryption templates are objects of this tenant
    $json = $json -replace '("Key":\s*"(?:linked)?templateid",\s*"Value":\s*")[^"]*', '${1}<template-id>'
    $dir = Join-Path $OutDir $Kind
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $safe = ($Name -replace '[^\w\- ]', '' -replace '\s+', '-' -replace '-{2,}', '-').Trim('-')
    $path = Join-Path $dir "$safe.json"
    if ($script:written -contains $path) { throw "Two objects would be written to $path. Rename one of them." }
    $json | Set-Content -Path $path -Encoding utf8NoBOM
    $script:written += $path
}

if (Test-Path $OutDir) { Get-ChildItem -Path $OutDir -Recurse -Filter *.json | Remove-Item }   # removed policies disappear from the export too

# One missing permission or feature must not stop the rest
function Invoke-Part([string]$What, [scriptblock]$Do) {
    try { & $Do } catch { Write-Warning "$What skipped: $(($_.Exception.Message -split "`n")[0])" }
}

# Defender for Office 365
$ruleProps = 'Identity', 'State', 'Priority', 'SentTo', 'SentToMemberOf', 'RecipientDomainIs', 'ExceptIfSentTo', 'ExceptIfSentToMemberOf', 'ExceptIfRecipientDomainIs'
Invoke-Part 'Preset policies (anti-spam, anti-malware, anti-phishing)' { foreach ($r in Get-EOPProtectionPolicyRule) { Export-Object 'mail' "EOP $($r.Identity)" $r $ruleProps } }
Invoke-Part 'Preset policies (Safe Links, Safe Attachments)' { foreach ($r in Get-ATPProtectionPolicyRule) { Export-Object 'mail' "MDO $($r.Identity)" $r $ruleProps } }
Invoke-Part 'Impersonation protection' {
    foreach ($p in Get-AntiPhishPolicy | Where-Object { $_.RecommendedPolicyType -in 'Standard', 'Strict' }) {
        Export-Object 'mail' "Anti-phishing $($p.RecommendedPolicyType)" $p @('RecommendedPolicyType', 'PhishThresholdLevel', 'EnableTargetedUserProtection',
            'TargetedUsersToProtect', 'EnableTargetedDomainsProtection', 'TargetedDomainsToProtect', 'EnableOrganizationDomainsProtection',
            'EnableMailboxIntelligenceProtection', 'EnableSpoofIntelligence', 'HonorDmarcPolicy')
    }
}
Invoke-Part 'DKIM' {
    foreach ($d in Get-DkimSigningConfig) {
        $name = if ("$($d.Domain)" -like '*.onmicrosoft.com') { 'DKIM onmicrosoft' } else { 'DKIM custom domain' }
        Export-Object 'mail' $name $d @('Domain', 'Enabled', 'Status', 'Selector1KeySize')
    }
}
Invoke-Part 'User reported settings' {
    foreach ($p in Get-ReportSubmissionPolicy) {
        Export-Object 'mail' 'User reported messages' $p @('EnableReportToMicrosoft', 'ReportJunkToCustomizedAddress', 'ReportPhishToCustomizedAddress',
            'ReportNotJunkToCustomizedAddress', 'ReportPhishAddresses')
    }
}

# Purview
Invoke-Part 'Sensitivity labels' {
    foreach ($l in $labels) {
        Export-Object 'labels' ((Get-LabelPath $l) -replace ' / ', ' - ') $l @('DisplayName', 'ParentId', 'Priority', 'Disabled', 'ContentType', 'Tooltip', 'LabelActions')
    }
}
Invoke-Part 'Label policies' {
    foreach ($p in Get-LabelPolicy) { Export-Object 'label-policies' $p.Name $p @('Name', 'Enabled', 'Mode', 'Priority', 'Labels', 'Settings', 'ExchangeLocation', 'ModernGroupLocation') }
}
Invoke-Part 'DLP policies' {
    foreach ($p in Get-DlpCompliancePolicy) {
        Export-Object 'dlp-policies' $p.Name $p @('Name', 'Comment', 'Mode', 'Enabled', 'Priority', 'Workload', 'ExchangeLocation', 'SharePointLocation',
            'OneDriveLocation', 'TeamsLocation', 'EndpointDlpLocation', 'EndpointDlpLocationException')
    }
}
Invoke-Part 'DLP rules' {
    # Rules of disabled policies (Microsoft's defaults) change nothing in the tenant and are long
    $enabled = @(Get-DlpCompliancePolicy | Where-Object Enabled | ForEach-Object { "$($_.Name)" })
    foreach ($r in Get-DlpComplianceRule | Where-Object { "$($_.ParentPolicyName)" -in $enabled }) {
        $condition = if ($r.AdvancedRule) { 'AdvancedRule' } else { 'ContentContainsSensitiveInformation' }   # the same condition in two formats
        Export-Object 'dlp-rules' "$($r.ParentPolicyName) - $($r.Name)" $r @('Name', 'ParentPolicyName', 'Comment', 'Disabled', 'Priority', 'AccessScope',
            $condition, 'BlockAccess', 'BlockAccessScope', 'NotifyUser', 'NotifyEndpointUser', 'NotifyAllowOverride',
            'NotifyPolicyTipCustomText', 'GenerateAlert', 'ReportSeverityLevel', 'EndpointDlpRestrictions')
    }
}
Invoke-Part 'Insider risk policies' {
    foreach ($p in Get-InsiderRiskPolicy) { Export-Object 'insider-risk' $p.Name $p @('Name', 'InsiderRiskScenario', 'Enabled', 'Mode') }
}

$text = $script:written | ForEach-Object { Get-Content $_ -Raw }
$guids = [regex]::Matches("$text", '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}').Value | Sort-Object -Unique
$mails = [regex]::Matches("$text", '[\w.+-]+@[\w-]+(\.[\w-]+)+').Value | Sort-Object -Unique
Write-Host "Written $($script:written.Count) files to $OutDir"
if ($guids) { Write-Host 'GUIDs left (expected: Microsoft sensitive information types). Check before committing:'; $guids | ForEach-Object { Write-Host "  $_" } }
if ($mails) { Write-Host 'Mail addresses outside the tenant left in the export. Remove them before committing:'; $mails | ForEach-Object { Write-Host "  $_" } }
