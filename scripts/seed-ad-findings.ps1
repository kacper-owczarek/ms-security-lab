<#
.SYNOPSIS
    Seeds two classic Active Directory weaknesses for the PingCastle assessment.
.DESCRIPTION
    LAB ONLY. Run on DC01 before the baseline scan:
        .\seed-ad-findings.ps1 -WeakPassword (Read-Host -AsSecureString)
    Creates:
      - svc-sql:    service account with an SPN, weak password and Domain Admin rights (Kerberoasting)
      - svc-legacy: account without Kerberos pre-authentication (AS-REP roasting)
    The fixes are described in docs/assessments/pingcastle.md.
#>
param([Parameter(Mandatory)] [SecureString] $WeakPassword)

$base = (Get-ADDomain).DistinguishedName
$dns  = (Get-ADDomain).DNSRoot

if (-not (Get-ADOrganizationalUnit -Filter 'Name -eq "ServiceAccounts"' -SearchBase "OU=Lab,$base")) {
    New-ADOrganizationalUnit -Name "ServiceAccounts" -Path "OU=Lab,$base"
}

# Kerberoasting: service account with an SPN, a weak password and Domain Admin rights
New-ADUser -Name "svc-sql" -SamAccountName "svc-sql" -Path "OU=ServiceAccounts,OU=Lab,$base" `
    -AccountPassword $WeakPassword -PasswordNeverExpires $true -Enabled $true
Set-ADUser -Identity "svc-sql" -ServicePrincipalNames @{ Add = "MSSQLSvc/sql01.$($dns):1433" }
Add-ADGroupMember -Identity "Domain Admins" -Members "svc-sql"

# AS-REP roasting: account without Kerberos pre-authentication
New-ADUser -Name "svc-legacy" -SamAccountName "svc-legacy" -Path "OU=ServiceAccounts,OU=Lab,$base" `
    -AccountPassword $WeakPassword -Enabled $true
Set-ADAccountControl -Identity "svc-legacy" -DoesNotRequirePreAuth $true