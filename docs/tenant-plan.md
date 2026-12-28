# Tenant plan

Target design of the Microsoft 365 E5 tenant. First written before the trial started and extended
on 2026-12-21, when the scope grew ([ADR 0005](decisions/0005-trial-scope-and-cost-model.md)).
Stages refer to the README; the company behind the design is described in [organization.md](organization.md).
Items that are not built yet are marked *planned*.

## Accounts
| Account | Type | Roles | Sign-in | Notes |
| --- | --- | --- | --- | --- |
| `bg-01@<tenant>.onmicrosoft.com` | Cloud-only, emergency access | Global Administrator, permanent active | Passkeys on both security keys; long password stored offline | Excluded from every CA policy; alert on every sign-in *planned* (stage 6); [runbook](runbooks/break-glass.md) |
| `bg-02@<tenant>.onmicrosoft.com` | Cloud-only, emergency access | Global Administrator, permanent active | As above | As above |
| `kacper.admin@<domain>` | Cloud-only admin | Eligible in PIM: Global, Security, Intune, Exchange, Hybrid Identity Administrator and Global Reader (for assessments); Groups Administrator scoped to `AU-CA-Protected`; Owner of the Azure subscription and Microsoft Sentinel Contributor on `rg-mslab`, also eligible | Passkey on the primary key, backup on the second key | Member of `sg-admins`; E5 license without Exchange Online |
| `tenant-owner@<tenant>.onmicrosoft.com` | Trial sign-up account, renamed | Billing roles only | Sign-in blocked | Billing administration moved to kacper.admin |
| `j.kowalski`, `a.nowak`, `t.cel` (`@<domain>`) | Synced from AD (Cloud Sync) | None | Microsoft Authenticator | Test users with E5 licenses |
| `adm-kacper@ad.<domain>` | On-premises only | Domain Admins | Password | Never synced |

## Groups
| Group | Members | Used by |
| --- | --- | --- |
| `sg-breakglass` | bg-01, bg-02 | Exclusion in every CA policy, admin passkey profile, TAP |
| `sg-admins` | kacper.admin | CA003, CA007, admin passkey profile, TAP |
| `sg-lab-users` | j.kowalski, a.nowak, t.cel | Group-based licensing, TAP, Intune and Defender for Office 365 assignments |
| `sg-dept-finance`, `sg-dept-support`, `sg-dept-engineering` | Dynamic Microsoft 365 groups on the `department` attribute synchronized from AD | Scope for sensitivity labels, DLP policies and attack simulations; mail-enabled, which label encryption and DLP scoping for Exchange need. No policy uses them yet |
| `sg-dev-mde-managed` | WS01; dynamic, devices managed by Defender for Endpoint | Antivirus, ASR and firewall policies |
| `sg-dev-baseline-pilot` | WS02 | Security baseline, Endpoint Privilege Management |
| `sg-dev-paw` | PAW01 | Security baseline |

Quarterly access reviews, without automatic removal, cover Global Administrator and Security
Administrator in PIM and Owner and User Access Administrator on the subscription. They review roles
instead of `sg-admins`, because access reviews do not support groups in a restricted management unit.

## Conditional Access
| ID | Name | Users | Target | Conditions | Control | Stage |
| --- | --- | --- | --- | --- | --- | --- |
| CA001 | Block legacy authentication | All users − sg-breakglass | All resources | Client apps: Exchange ActiveSync, Other clients | Block | 2 |
| CA002 | Require MFA for all users | All users − sg-breakglass | All resources | None | Authentication strength: Multifactor authentication | 2 |
| CA003 | Require phishing-resistant MFA for admins | sg-admins and admin directory roles − sg-breakglass | All resources | None | Authentication strength: Phishing-resistant MFA; sign-in frequency 8 hours | 2 |
| CA004 | Sign-in risk medium or high | All users − sg-breakglass | All resources | Sign-in risk: medium, high | MFA strength, sign-in frequency every time | 2 |
| CA005 | User risk high | All users − sg-breakglass | All resources | User risk: high | Require risk remediation | 2 |
| CA006 | PIM activation step-up | All users − sg-breakglass | Authentication context c1 | None | Phishing-resistant MFA, sign-in frequency every time | 2 |
| CA007 | Require compliant device for admins | sg-admins and admin directory roles − sg-breakglass | All resources | None | Require compliant device | 3, on since 2026-12-24 |
| CA008 | Block device code flow | All users − sg-breakglass | All resources | Authentication flows: device code flow | Block | 2, added after the baseline scan |
| CA009 | Secure security info registration | All users − sg-breakglass | User action: register security information | None (no trusted location: the admin works over a shared commercial VPN) | Authentication strength: Multifactor authentication; new users register with a TAP | 2, added after the baseline scan |
| CA010 | Require MFA to register or join devices | All users − sg-breakglass | User action: register or join devices | None | Require MFA | 2 in report-only; on since stage 3, together with the device registration MFA setting turned off |
| CA011 | Admins only from the managed admin device | sg-admins and admin directory roles − sg-breakglass | All resources | Filter for devices: exclude devices with `extensionAttribute1` = `PAW` | Block | 3, *optional* (PAW01) |
| CA012 | Highly Confidential docs download restriction | sg-lab-users − sg-breakglass | Office 365 | Filter for devices: `isCompliant` is not true | Session: Conditional Access App Control (Defender for Cloud Apps policy blocks download of Highly Confidential files) | 4, on since 2026-12-27 |

New policies start in report-only mode. CA003 was the exception: it was turned on at once, because
every admin already had two tested keys. The groups that CA policies rely on (`sg-breakglass`,
`sg-admins`) sit in the restricted management administrative unit `AU-CA-Protected`: tenant-wide
roles, Global Administrator included, cannot change them; only Groups Administrator scoped to
the unit (eligible in PIM) can. The deployed policies are exported to
[`config-exports/entra/`](../config-exports/).

## Endpoints (stage 3)
Deployed policies: [`config-exports/intune/`](../config-exports/), decisions and test results:
[stage 3 report](assessments/stage3-endpoint-report.md).

| Item | Where |
| --- | --- |
| Windows compliance policies: encryption, Secure Boot, TPM, Defender, firewall, minimum OS; machine risk score from MDE (up to Medium for users, Low for admins) | Intune: Devices → Compliance |
| BitLocker with recovery key in Entra ID, Defender Antivirus, firewall, security baseline | Intune: Endpoint security |
| Windows LAPS, password in Entra ID | Intune: Endpoint security → Account protection |
| Endpoint Privilege Management: elevation settings and rules per file | Intune: Endpoint security → Endpoint Privilege Management |
| ASR rules: three in block, the others in audit until the simulations in stage 6 | Intune: Endpoint security → Attack surface reduction |
| Defender for Endpoint onboarding: WS02 through Intune, WS01 with the local script, DC01 through Defender for Servers (stage 5) | Intune: Endpoint security → EDR; Defender portal |
| Tamper protection, EDR in block mode, network protection, web content filtering, custom indicators | Defender portal: Settings → Endpoints; Intune |
| Device groups with RBAC and automation level Full | Defender portal: Settings → Endpoints → Device groups |
| Managed admin device PAW01: Entra join, own compliance policy; `extensionAttribute1` = `PAW` only if CA011 is used (*optional*, not set) | Intune; Entra ID device object (Graph) |

Windows Update rings, App Control for Business and Windows Hello for Business are deferred as cheap
after the trial (ADR 0005).

## Mail, data and SaaS (stage 4)
Deployed policies: [`config-exports/m365/`](../config-exports/), decisions and test results:
[stage 4 report](assessments/stage4-mail-data-saas-report.md).

| Item | Where |
| --- | --- |
| Preset security policies: Strict for `j.kowalski` (Finance), Standard for all other users; impersonation protection for `j.kowalski` and `lab.<domain>` in both | Defender portal: Email & collaboration → Policies & rules |
| Priority account tag for `j.kowalski` | Defender portal: Settings → Email & collaboration → User tags |
| Tenant-wide Exchange settings | [`scripts/set-exchange-baseline.ps1`](../scripts/set-exchange-baseline.ps1) |
| User reported messages to Microsoft and to a shared mailbox | Defender portal: Settings → Email & collaboration |
| SPF, DKIM and DMARC for `lab.<domain>`: `p=quarantine` from the start (Microsoft 365 is the only sender), aggregate reports to a shared mailbox | DNS provider; Defender portal |
| Attack simulation training: credential harvest campaign for `sg-lab-users`, assigned training | Defender portal: Email & collaboration → Attack simulation training |
| Sensitivity labels: Microsoft's default set without Personal, General by default, a reason required to lower a label; Confidential / All Employees and Highly Confidential / All Employees encrypt for employees | Purview: Information Protection |
| DLP for Exchange, SharePoint, OneDrive and Teams, all users: Poland national ID (PESEL), IBAN, payment cards sent outside; 1–9 matches notify the user, from 10 blocked with an override and a high severity alert | Purview: Data loss prevention |
| Endpoint DLP for `sg-lab-users`: from 10 matches USB, network share and print are blocked with an override, clipboard and upload audited; just-in-time protection for files not evaluated yet | Purview: Data loss prevention |
| Insider Risk Management: analytics, data leak policy triggered by DLP, pseudonyms on | Purview: Insider Risk Management |
| Microsoft 365 app connector with file and label scanning | Defender portal: Settings → Cloud Apps |
| Cloud Discovery from MDE; unsanctioned apps blocked, monitored apps with a warning | Defender portal: SaaS security |
| Session policy: block download of Highly Confidential files on non-compliant devices (with CA012) | Defender portal: SaaS security → Policies |
| Activity policy: alert on 10 downloads by one user in 5 minutes | Defender portal: SaaS security → Policies |
| Review of OAuth apps and their permissions | Defender portal: SaaS security → OAuth apps |

## Detections (stage 6, *planned*)
| Rule | Source | ATT&CK |
| --- | --- | --- |
| Break-glass account sign-in | `SigninLogs` | T1078.004 |
| PIM role activation outside working hours | `AuditLogs` | T1078.004 |
| Consent request or new consent to an OAuth app | `AuditLogs` | T1528 |
| Many failed sign-ins followed by a success | `SigninLogs` | T1110 |
| PowerShell download cradle (IEX, DownloadString) | `DeviceProcessEvents` (custom detection) | T1059.001 |
| New Run key persistence | `DeviceRegistryEvents` (custom detection) | T1547.001 |
| Member added to a privileged AD group | `SecurityEvent` from DC01 | T1098 |
| Cloud Sync job in quarantine | `AuditLogs` or `AADProvisioningLogs` (source to verify) | Health, no technique |

Every rule gets a description, an Atomic Red Team or manual test and its result. A watchlist of
Tier 0 accounts and UEBA support the identity rules; playbooks answer the break-glass rule and
compromised accounts (with approval).
