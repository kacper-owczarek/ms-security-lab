# Runbook: emergency access (break-glass)

Two cloud-only accounts, `bg-01` and `bg-02`, keep the tenant reachable when normal admin access
fails. They hold Global Administrator permanently and are excluded from every Conditional Access
policy through `sg-breakglass`. Use them only for the situations below.

## When to use
| Situation | Symptom | First action |
| --- | --- | --- |
| Admin device lost, broken or non-compliant | CA007 blocks `kacper.admin` everywhere, "device must be compliant" | [Restore admin device access](#restore-admin-device-access) |
| Wrong Conditional Access change | Admins or users blocked right after a policy change | [Roll back a policy](#roll-back-a-conditional-access-policy) |
| Passkeys of the admin deleted or not accepted, security keys still at hand | CA003 cannot be satisfied | [Give the admin a new passkey](#give-the-admin-a-new-passkey) |
| PIM activation fails | No role can be activated | Sign in with break-glass, fix the PIM role setting or CA006 |
| No Azure Owner available | `kacper.admin` cannot activate Owner | [Recover the Azure subscription](#recover-the-azure-subscription) |

Not a reason: saving time, skipping PIM, or testing something. DC01 being offline does not block
cloud sign-in either.

## Sign in
1. Take a security key registered for the account. Both keys work for both accounts.
2. Use any computer with a private browser window. No managed device is needed: that is the point.
3. Open `https://entra.microsoft.com`, enter `bg-01@<tenant>.onmicrosoft.com` and use the key.
4. If `bg-01` fails, use `bg-02`.
5. Write down the time, the reason and the person before changing anything.

The long passwords are stored offline, but they do not replace the keys: Microsoft enforces MFA on
its admin portals for emergency accounts too, so a password alone does not open them. Losing both
keys means losing emergency access.

## Restore admin device access
1. Intune → Devices → PAW01 → Device compliance: find the setting that failed.
2. Fix the cause if possible, for example a stuck policy, encryption or a machine risk score raised
   by a false positive.
3. If only the risk score blocks access, remove the assignment of `WIN - Compliance - MDE risk - PAW`.
   Check the alert first: the block may be correct.
4. If PAW01 is lost, set CA007 to report-only, build a new admin device and turn CA007 back on.
5. Never exclude the admin account from CA007 or CA003 permanently.

## Roll back a Conditional Access policy
1. Entra → Conditional Access → Policies: set the last changed policy to **Report-only**. Do not delete it.
2. If it is unclear which one is at fault, check the failed sign-in: Sign-in logs → Conditional Access tab.
3. Compare the policy with the last export in [`config-exports/entra/`](../../config-exports/).

## Give the admin a new passkey
1. Confirm the person's identity outside the tenant (in person or by a known phone number).
2. Delete the lost passkeys from the account and revoke its sessions.
3. A Temporary Access Pass does not satisfy the phishing-resistant strength in CA003. Set CA003 to
   report-only for the few minutes of registration, register a new key, turn CA003 back on.
4. Order and register a second key: one key is a single point of failure.

## Recover the Azure subscription
1. Entra → Properties → **Access management for Azure resources** → Yes, save, sign in again.
2. Subscription → Access control (IAM): restore the eligible Owner assignment in PIM.
3. Set the switch back to **No** and check that no User Access Administrator remains at root scope.

## After every use
1. Undo temporary changes: CA policies back to On, elevated access off.
2. Sign out and revoke the break-glass account's sessions.
3. Review what was done:

```kql
let bg = dynamic(["bg-01", "bg-02"]);
SigninLogs
| where TimeGenerated > ago(1d) and UserPrincipalName has_any (bg)
| project TimeGenerated, UserPrincipalName, IPAddress, AppDisplayName, ResultType
```

```kql
AuditLogs
| where TimeGenerated > ago(1d)
| where tostring(InitiatedBy.user.userPrincipalName) has_any ("bg-01", "bg-02")
| project TimeGenerated, OperationName, Result, TargetResources
```

4. If the password was used, change it and store the new one offline.
5. Record the event in the log below. A sign-in nobody can explain is a security incident.

The alert on break-glass sign-ins is planned for stage 6. Until then, these queries are the only control.

## Test (every 90 days and after changes to CA policies)
- [ ] Sign in with `bg-01` and `bg-02`, each with both keys, from a device that is not managed.
- [ ] Open a CA policy and confirm that it can be saved. Protected actions ask for context `c1`,
      and `sg-breakglass` is excluded from CA006, so there should be no extra prompt.
- [ ] Run the Maester test [`BreakGlass.Tests.ps1`](../../tests/maester/BreakGlass.Tests.ps1):
      `sg-breakglass` is excluded from every policy.
- [ ] Find the sign-ins in `SigninLogs`.

| Date | Account | Reason | Result |
| --- | --- | --- | --- |
| 2026-12-18 | bg-01 | Test | Signed in with a passkey, visible in `SigninLogs` |
| 2026-12-26 | bg-01 | Test after CA007 was turned on | Signed in from an unmanaged computer; `kacper.admin` was blocked there |
| 2026-12-26 | bg-02 | Test after CA007 was turned on | Signed in from an unmanaged computer with the second key |

## Normal admin access, for comparison
- `kacper.admin` works on PAW01 only (CA007), with a security key (CA003).
- Without an active role the Entra admin center hides its common pages (home, tenant overview, users),
  but Privileged Identity Management still opens from the search bar. Activate roles there or in the
  Azure portal: PIM → My roles.
- After signing in to Windows with a password, use the key once in Edge. Intune sync and PowerShell
  need it because CA003 covers every resource.
- Before an assessment (Maester, Zero Trust Assessment) deactivate every role except Global Reader.

## Lab versus production
- One person holds both keys, and the same two keys carry the passkeys of `kacper.admin` and of both
  break-glass accounts, so losing both locks out everyone. Production keeps separate keys for emergency
  access, as Microsoft recommends, and splits keys and passwords between people and safes.
- One admin device; production keeps at least two, so a false positive does not need break-glass.
- No on-call rotation; production sends the alert to a monitored channel around the clock.
