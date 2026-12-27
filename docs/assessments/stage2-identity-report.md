# Stage 2 – Identity hardening report

**Period:** 2026-12-09 (baseline) to 2026-12-20 (final scan)
**Scope:** Microsoft Entra ID tenant (M365 E5 trial), on-premises AD forest synced with Cloud Sync, Defender for Identity on the domain controller.
**Tools:** Maester 3.0.0 (same test catalog in every run), Zero Trust Assessment (ZTA) 3.1.0, Microsoft Secure Score, PingCastle for AD (stage 0).
**Evidence:** sanitized configuration in [`config-exports/entra/`](../../config-exports/), raw reports in `evidence/raw/` (git-ignored).

## Result

Identity hardening doubled the share of passed checks. On the 239 Maester tests that ran in every scan,
the pass rate went from 24% to 51%; on the 180 Entra ID tests among them, from 29% to 64%.
High-severity Maester failures fell from 56 to 29, and every remaining one has a recorded decision.

| Measure | Baseline 2026-12-09 | 2026-12-11 | 2026-12-19 | Final 2026-12-20 |
| --- | ---: | ---: | ---: | ---: |
| Maester, 239 tests run in all scans | 24.3% | 36.4% | 46.9% | **51.0%** |
| Maester, Entra ID subset (180 tests) | 28.9% | – | – | **63.9%** |
| Maester, high-severity failures (all tests run) | 56 | 33 | 29 | **29** |
| ZTA Identity pillar, passed tests | 45 / 95 | 51 / 95 | 60 / 94 | **67 / 94** |
| Identity Secure Score | not recorded | – | – | **87.26%** |
| Microsoft Secure Score | see note | – | – | **68.68%** (346.16 points) |

- **Changes between scans:** 65 Maester tests moved from failed to passed (33 high, 29 medium, 3 low), 1 moved the other way (MT.1036, see *Remaining findings*). In ZTA, 22 identity tests were fixed, 12 of them high risk.
- **The Intune subset stays at 2 of 50:** endpoints are stage 3. That is why the overall Maester figure is lower than the Entra ID one.
- **Microsoft Secure Score is not used as a before/after metric.** Its history starts at 0% on the day of onboarding and its jumps on 10–12 December came from controls "becoming relevant" as Defender for Office, Defender for Identity and Entra ID were onboarded, not from configuration changes. It also recalculates once a day, so the 2026-12-20 value does not yet include the changes of 19 December.
- **Measurement caveats:**
  - Maester and ZTA ran with only the Global Reader role active, except on 19 December, when Global Administrator was also active. That inflates MT.1028.
  - ZTA ran without Exchange Online and Purview sessions in the final run, so only its Identity pillar is compared.

## What changed

**Authentication methods**
- Passkey profiles: device-bound keys with attestation and two allowed AAGUIDs for admins and break-glass; the default profile for users.
- SMS, voice, email OTP and OATH tokens disabled. Authenticator one-time codes disabled for users (push with number matching, app name and location shown, *Report suspicious activity* on).
- Temporary Access Pass, one-time use, for onboarding.
- Password protection enforced with a custom banned list.
- SSPR with password writeback for users; SSPR blocked for admins.

**Conditional Access** (exported in [`config-exports/entra/conditional-access/`](../../config-exports/entra/conditional-access/))

| Policy | Control | State |
| --- | --- | --- |
| CA001 | Block legacy authentication | On |
| CA002 | MFA (authentication strength) for all users | On |
| CA003 | Phishing-resistant MFA for `sg-admins` and 46 admin roles, including all 38 that ZTA treats as privileged | On |
| CA004 | Sign-in risk medium/high → MFA, sign-in every time | On (after report-only review) |
| CA005 | User risk high → risk remediation | On (after report-only review) |
| CA006 | PIM activation step-up: authentication context `c1` → phishing-resistant MFA | On |
| CA008 | Block device code flow and authentication transfer | On |
| CA009 | Register security information → MFA (new users onboard with TAP) | On |
| CA010 | Register or join devices → MFA | Report-only until stage 3 |

Every policy excludes `sg-breakglass`; a custom Maester test ([`tests/maester/BreakGlass.Tests.ps1`](../../tests/maester/BreakGlass.Tests.ps1)) checks it on every scan.

**Privileged access**
- No standing admin roles except the two break-glass accounts.
- PIM for Global, Security, Intune, Exchange, Hybrid Identity, Global Reader and Groups Administrator (scoped to an administrative unit):
  - activation of 2 hours (4 for Global Reader), with authentication context `c1` and justification,
  - permanent active assignment disallowed in role settings for every role except Global Administrator.
- Protected actions require `c1` for changes to Conditional Access policies, named locations, cross-tenant access settings, permanent deletion and authentication context assignments.
- `sg-breakglass` and `sg-admins` sit in the restricted management administrative unit `AU-CA-Protected`: tenant-wide roles, Global Administrator included, cannot change them; only an AU-scoped Groups Administrator can. A Global Administrator could still assign themselves a role scoped to the unit, but that is a separate step in the audit log.

**Applications and tenant settings**
- User consent disabled; admin consent workflow tested end to end (request, review, deny).
- Users cannot register applications or agent identity blueprints, create tenants or security groups.
- Guest access is restricted, and only admin roles can invite guests.
- Entra admin center: common pages hidden from non-admins (friction, not a security boundary); legacy MSOnline and Azure AD PowerShell blocked.
- SharePoint: legacy authentication blocked, idle session sign-out after 1 hour.
- Device settings:
  - users cannot read BitLocker keys,
  - at most 10 devices per user,
  - Entra LAPS enabled.

**Hybrid identity and Active Directory**
- Cloud Sync with password hash sync and writeback; only the Users OU in scope, so Tier 0 accounts stay on-premises.
- LDAP signing required on the domain controller (after checking event 2889 for unsigned binds).
- Admin accounts not delegatable; the on-premises admin is in Protected Users.
- Defender for Identity sensor healthy, with a honeytoken account tagged.
- PingCastle risk score 50 → 10 ([stage 0](pingcastle.md)).

## Lessons
- **The configuration export found what the portal hid.** CA001 still excluded the admin account: the policy template excludes its creator automatically.
- **Hardening has to be checked against the access model.** Restricting the Entra admin center to admins also hides its common pages from admins who hold only eligible roles. PIM stays reachable through the search bar or the Azure portal, so roles can still be activated, and for the same reason [Microsoft does not treat the switch as a security measure](https://learn.microsoft.com/en-us/entra/fundamentals/users-default-permissions).
- **PIM settings are per role.** A newly eligible role starts with default settings (plain MFA, 8 hours, permanent active assignment allowed), so reviewing them is a step of every role assignment.
- **A test can push the wrong way.** ZTA asks for an owner on Microsoft Graph Command Line Tools, but an owner can add credentials to that service principal, which ZTA itself checks against. No owner was added.
- **One Cloud Sync agent is a single point of failure.**
  - With DC01 off, users still sign in to the cloud (password hash sync).
  - Password changes, SSPR and user-risk remediation fail.
  - After a while the sync job goes into quarantine and does not resume on its own.
- **Risk signals depend on the network.** Sign-ins through the administrator's commercial VPN were flagged as `anonymizedIPAddress`; corporate VPN egress would be a named location instead.

## Remaining findings and decisions

| Finding (source) | Decision | Reason |
| --- | --- | --- |
| Permanent Global Administrator, accounts excluded from CA (CIS 5.3.1, CISA 7.4/7.5, DISA V-270335, ASD 1649, MT.1036, Entra recommendations on admin MFA and legacy auth) | Accepted | Two break-glass accounts follow Microsoft's emergency access guidance: cloud-only, passkeys on two hardware keys, excluded from CA, group protected by a restricted AU, exclusion tested by Maester, sign-ins alerted in Sentinel (stage 6) |
| High-risk users and sign-ins are not blocked (CISA 2.1, 2.3) | By design | MFA and risk remediation instead of a block, as Microsoft recommends; remediation relies on password writeback |
| Phishing-resistant MFA not enforced for all users (CISA 3.1, ASD 1872) | By design | Required for admins; users have Authenticator push with number matching and can register passkeys |
| FIDO2 attestation not enforced globally (EIDSCA AF03, ZTA) | Tool limitation | Enforced in the admin passkey profile; synced passkeys for users cannot be attested |
| Security info registration not limited to a trusted location (MT.1011) | By design | No trusted network: the admin works over a shared commercial VPN; CA009 requires MFA instead |
| Global Administrator ratio, approval for activation, PAW, tenant restrictions v2, outbound cross-tenant settings (ZTA) | Lab limitation | One administrator, no proxy infrastructure; a managed admin device (PAW01) is planned in stage 3 |
| PIM for Intune Administrator: "MFA on activation" (ZTA 51016) | Tool limitation | Activation requires authentication context `c1`, which is stronger; PIM offers MFA and authentication context as alternatives |
| Microsoft Graph Command Line Tools without owner (ZTA) | Accepted | Microsoft first-party app with delegated consent only; an owner would add a credential path |
| Admin with mailbox and permanent role (MT.1028) | Tool limitation | The test treats a role activated in PIM as permanent; the account has no Exchange recipient |
| RMS not excluded from CA (ZTA 35001) | Stage 4 | Decided together with sensitivity labels that encrypt content |
| Device compliance, ASR, BitLocker, App Control, patching, token protection, CA010 enforcement (Maester MT.1014, MT.1123, MT.1178–MT.1179, ASD) | Stage 3 | Intune and Defender for Endpoint; App Control, update rings and token protection are deferred as cheap after the trial ([ADR 0005](../decisions/0005-trial-scope-and-cost-model.md)) |
| Defender for Office impersonation and anti-spam settings (Secure Score, about 21 percentage points) | Stage 4 | Preset security policies and an Exchange hardening script |
| Diagnostic settings test errored (ZTA 21860) | Tool limitation | Global Reader cannot read the setting; logs reach Sentinel, see [`kql/hunting/data-sources-health.kql`](../../kql/hunting/data-sources-health.kql) |

## Next steps
1. Stage 3, endpoints: Intune compliance and CA007, CA010 enforcement, Windows LAPS, Endpoint Privilege Management, Defender for Endpoint configuration, ASR in audit first, a managed admin device (PAW01).
2. Stage 4, mail, data and SaaS: Defender for Office 365 preset policies and attack simulation, Purview labels and DLP, Defender for Cloud Apps.
3. Stage 5, Azure and servers: Defender for Cloud, Azure Arc for DC01 (Defender for Endpoint and the MDI sensor v3), hub-spoke network.
4. Stage 6, detections and SOAR: rules for break-glass sign-ins, PIM activations outside working hours, consent requests and Cloud Sync quarantine; honeytoken test; playbooks.
5. Re-run Maester and ZTA before the trial ends, with the same versions and only Global Reader active.

The stage order follows cost after the trial ([ADR 0005](../decisions/0005-trial-scope-and-cost-model.md)).

The [control map](stage2-control-map.md) lists each control with its minimum license, the option for a Microsoft 365 E3 customer, the Zero Trust principle and the NIS2 Article 21 measure it supports.
