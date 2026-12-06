param(
    [Parameter(Mandatory)] [SecureString] $Password,
    [Parameter(Mandatory)] [string] $UpnSuffix
)
$base = (Get-ADDomain).DistinguishedName
New-ADOrganizationalUnit -Name "Lab" -Path $base
foreach ($ou in "Users", "Admins", "Workstations", "Servers") {
    New-ADOrganizationalUnit -Name $ou -Path "OU=Lab,$base"
}

$users = @(
    @{ Sam = "j.kowalski"; Given = "Jan";    Sur = "Kowalski"; Title = "Accountant" },
    @{ Sam = "a.nowak";    Given = "Anna";   Sur = "Nowak";    Title = "HR Specialist" },
    @{ Sam = "t.cel";      Given = "Tomasz"; Sur = "Cel";      Title = "Sales" }
)
foreach ($u in $users) {
    New-ADUser -Name "$($u.Given) $($u.Sur)" -GivenName $u.Given -Surname $u.Sur -Title $u.Title `
        -SamAccountName $u.Sam -UserPrincipalName "$($u.Sam)@$UpnSuffix" `
        -Path "OU=Users,OU=Lab,$base" -AccountPassword $Password -Enabled $true
}

# On-premises admin: never synchronized to Entra ID
New-ADUser -Name "adm-kacper" -SamAccountName "adm-kacper" `
    -UserPrincipalName "adm-kacper@$((Get-ADDomain).DNSRoot)" `
    -Path "OU=Admins,OU=Lab,$base" -AccountPassword $Password -Enabled $true
Add-ADGroupMember -Identity "Domain Admins" -Members "adm-kacper"

# New computers land in Lab\Workstations instead of the default Computers container
redircmp "OU=Workstations,OU=Lab,$base"