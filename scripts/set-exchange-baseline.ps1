#Requires -Version 7.2
#Requires -Modules ExchangeOnlineManagement
<#
.SYNOPSIS
  Compares tenant-wide Exchange Online settings with the lab baseline and, with -Apply, corrects them.

.DESCRIPTION
  Covers settings that the preset security policies of Defender for Office 365 do not touch.
  Without -Apply nothing is changed. Safe to re-run: only settings that differ are written.
  Run with Exchange Administrator and Security Administrator active in PIM.

.EXAMPLE
  ./scripts/set-exchange-baseline.ps1          # report only
  ./scripts/set-exchange-baseline.ps1 -Apply   # correct the differences
#>
[CmdletBinding()]
param([switch]$Apply)
$ErrorActionPreference = 'Stop'

if (-not (Get-ConnectionInformation | Where-Object State -eq 'Connected')) { Connect-ExchangeOnline -ShowBanner:$false }

$baseline = @(
    @{ Name = 'Automatic forwarding to external addresses'; Target = 'Off'      # classic step after a mailbox takeover
       Get = { (Get-HostedOutboundSpamFilterPolicy -Identity Default).AutoForwardingMode }
       Set = { Set-HostedOutboundSpamFilterPolicy -Identity Default -AutoForwardingMode Off } }
    @{ Name = 'Action when a user exceeds sending limits'; Target = 'BlockUser'
       Get = { (Get-HostedOutboundSpamFilterPolicy -Identity Default).ActionWhenThresholdReached }
       Set = { Set-HostedOutboundSpamFilterPolicy -Identity Default -ActionWhenThresholdReached BlockUser } }
    @{ Name = 'SMTP AUTH disabled for the tenant'; Target = 'True'              # basic authentication without MFA
       Get = { (Get-TransportConfig).SmtpClientAuthenticationDisabled }
       Set = { Set-TransportConfig -SmtpClientAuthenticationDisabled $true } }
    @{ Name = 'Direct Send rejected'; Target = 'True'                           # unauthenticated mail that pretends to be internal
       Get = { (Get-OrganizationConfig).RejectDirectSend }
       Set = { Set-OrganizationConfig -RejectDirectSend $true } }
    @{ Name = 'Mailbox auditing disabled'; Target = 'False'
       Get = { (Get-OrganizationConfig).AuditDisabled }
       Set = { Set-OrganizationConfig -AuditDisabled $false } }
    @{ Name = '"External" tag in Outlook'; Target = 'True'
       Get = { (Get-ExternalInOutlook).Enabled }
       Set = { Set-ExternalInOutlook -Enabled $true } }
    @{ Name = 'MailTip for external recipients'; Target = 'True'
       Get = { (Get-OrganizationConfig).MailTipsExternalRecipientsTipsEnabled }
       Set = { Set-OrganizationConfig -MailTipsExternalRecipientsTipsEnabled $true } }
    @{ Name = 'Calendar sharing with external people (default policy)'; Target = 'False'
       Get = { (Get-SharingPolicy -Identity 'Default Sharing Policy').Enabled }
       Set = { Set-SharingPolicy -Identity 'Default Sharing Policy' -Enabled $false } }
    @{ Name = 'Third-party storage in Outlook on the web'; Target = 'False'
       Get = { (Get-OwaMailboxPolicy -Identity 'OwaMailboxPolicy-Default').AdditionalStorageProvidersAvailable }
       Set = { Set-OwaMailboxPolicy -Identity 'OwaMailboxPolicy-Default' -AdditionalStorageProvidersAvailable $false } }
    @{ Name = 'Connection filter safe list'; Target = 'False'                   # skips spam filtering for senders Microsoft trusts
       Get = { (Get-HostedConnectionFilterPolicy -Identity Default).EnableSafeList }
       Set = { Set-HostedConnectionFilterPolicy -Identity Default -EnableSafeList $false } }
    @{ Name = 'Safe Attachments for SharePoint, OneDrive and Teams'; Target = 'True'
       Get = { (Get-AtpPolicyForO365).EnableATPForSPOTeamsODB }
       Set = { Set-AtpPolicyForO365 -EnableATPForSPOTeamsODB $true } }
    @{ Name = 'Safe Documents'; Target = 'True'
       Get = { (Get-AtpPolicyForO365).EnableSafeDocs }
       Set = { Set-AtpPolicyForO365 -EnableSafeDocs $true } }
    @{ Name = 'Users can bypass Safe Documents'; Target = 'False'
       Get = { (Get-AtpPolicyForO365).AllowSafeDocsOpen }
       Set = { Set-AtpPolicyForO365 -AllowSafeDocsOpen $false } }
)

$report = foreach ($item in $baseline) {
    $before = "$(& $item.Get)"
    $result = 'OK'
    if ($before -ne $item.Target) {
        $result = 'Differs'
        if ($Apply) {
            # One failed setting must not hide the state of the others
            try { & $item.Set | Out-Null; $result = 'Changed' } catch { $result = "Failed: $($_.Exception.Message)" }
        }
    }
    [pscustomobject]@{ Setting = $item.Name; Before = $before; Target = $item.Target; Result = $result }
}
$report | Format-Table -AutoSize -Wrap
