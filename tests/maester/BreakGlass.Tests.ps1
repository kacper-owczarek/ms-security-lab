# Custom Maester test: the emergency access group must be excluded from every Conditional Access policy.
# Copy to <maester-tests>/Custom/ and run Invoke-Maester (or Invoke-Maester -Tag Custom). Needs Pester 5.7.1+.
Describe "Break-glass" -Tag "Custom" {
    It "sg-breakglass is excluded from every Conditional Access policy" {
        $bg = (Invoke-MgGraphRequest -Method GET -Uri "v1.0/groups?`$filter=displayName eq 'sg-breakglass'").value[0]
        $policies = (Invoke-MgGraphRequest -Method GET -Uri "v1.0/identity/conditionalAccess/policies").value
        foreach ($p in $policies) {
            $p.conditions.users.excludeGroups | Should -Contain $bg.id -Because "'$($p.displayName)' must exclude break-glass"
        }
    }
}
