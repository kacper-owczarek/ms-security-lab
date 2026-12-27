# Custom Maester test: the emergency access group must be excluded from every Conditional Access policy.
# Copy to <maester-tests>/Custom/ and run Invoke-Maester (or Invoke-Maester -Tag Custom). Needs Pester 5.7.1+.
Describe "Break-glass" -Tag "Custom" {
    It "sg-breakglass is excluded from every Conditional Access policy" {
        $groups = @((Invoke-MgGraphRequest -Method GET -Uri "v1.0/groups?`$filter=displayName eq 'sg-breakglass'").value)
        $policies = @((Invoke-MgGraphRequest -Method GET -Uri "v1.0/identity/conditionalAccess/policies").value)

        # Without these two checks an empty answer from Graph would pass as "nothing to report"
        $groups.Count | Should -Be 1 -Because "exactly one group named sg-breakglass must exist"
        $policies.Count | Should -BeGreaterThan 0 -Because "a tenant without Conditional Access policies must not pass"

        foreach ($p in $policies) {
            $p.conditions.users.excludeGroups | Should -Contain $groups[0].id -Because "'$($p.displayName)' must exclude break-glass"
        }
    }
}
