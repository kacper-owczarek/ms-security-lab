# Usage on DC01:
#   .\ad-bootstrap.ps1 -UserPassword (Read-Host -AsSecureString "Test users") `
#                      -AdminPassword (Read-Host -AsSecureString "adm-kacper") -UpnSuffix lab.<domain>
# The Tier 0 admin never shares a password with standard users.
param(
    [Parameter(Mandatory)] [SecureString] $UserPassword,
    [Parameter(Mandatory)] [SecureString] $AdminPassword,
    [Parameter(Mandatory)] [string] $UpnSuffix
)
$base = (Get-ADDomain).DistinguishedName
New-ADOrganizationalUnit -Name "Lab" -Path $base
foreach ($ou in "Users", "Admins", "Workstations", "Servers") {
    New-ADOrganizationalUnit -Name $ou -Path "OU=Lab,$base"
}

$users = @(
    # Department drives the dynamic groups in Entra ID (docs/tenant-plan.md)
    @{ Sam = "j.kowalski"; Given = "Jan";    Sur = "Kowalski"; Title = "Accountant";                  Dept = "Finance" },
    @{ Sam = "a.nowak";    Given = "Anna";   Sur = "Nowak";    Title = "Customer Support Specialist"; Dept = "Support" },
    @{ Sam = "t.cel";      Given = "Tomasz"; Sur = "Cel";      Title = "Software Developer";          Dept = "Engineering" }
)
foreach ($u in $users) {
    New-ADUser -Name "$($u.Given) $($u.Sur)" -GivenName $u.Given -Surname $u.Sur -Title $u.Title -Department $u.Dept `
        -SamAccountName $u.Sam -UserPrincipalName "$($u.Sam)@$UpnSuffix" `
        -Path "OU=Users,OU=Lab,$base" -AccountPassword $UserPassword -Enabled $true
}

# On-premises admin: never synchronized to Entra ID
New-ADUser -Name "adm-kacper" -SamAccountName "adm-kacper" `
    -UserPrincipalName "adm-kacper@$((Get-ADDomain).DNSRoot)" `
    -Path "OU=Admins,OU=Lab,$base" -AccountPassword $AdminPassword -Enabled $true
Add-ADGroupMember -Identity "Domain Admins" -Members "adm-kacper"

# New computers land in Lab\Workstations instead of the default Computers container
redircmp "OU=Workstations,OU=Lab,$base"
