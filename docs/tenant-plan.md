# Tenant plan

Target design of the Microsoft 365 E5 tenant, written before the trial starts.
Stages refer to the lab plan in the README.

## Accounts
| Account | Type | Roles | Sign-in | Notes |
| --- | --- | --- | --- | --- |
| `bg-01@<tenant>.onmicrosoft.com` | Cloud-only, emergency access | Global Administrator, permanent active | Passkeys on both security keys; long password stored offline | Excluded from every CA policy; each sign-in raises an alert |
| `bg-02@<tenant>.onmicrosoft.com` | Cloud-only, emergency access | Global Administrator, permanent active | As above | As above |
| `kacper.admin@<domain>` | Cloud-only admin | Eligible in PIM: Global, Security, Intune, Exchange and Hybrid Identity Administrator | Passkey on the primary key, backup on the second key | Member of `sg-admins`; E5 license without Exchange Online |
| `admin@<tenant>.onmicrosoft.com` | Trial sign-up account | Global Administrator until the end of Stage 2 | Passkey | Roles removed once PIM works |
| `j.kowalski`, `a.nowak`, `t.cel` (`@<domain>`) | Synced from AD (Cloud Sync) | None | Microsoft Authenticator | Test users with E5 licenses |
| `adm-kacper@ad.<domain>` | On-premises only | Domain Admins | Password | Never synced |

## Groups
| Group | Members | Used by |
| --- | --- | --- |
| `sg-breakglass` | bg-01, bg-02 | Exclusion in every CA policy, admin passkey profile, TAP |
| `sg-admins` | kacper.admin (and admin@ until Stage 2 ends) | CA003, CA007, admin passkey profile, TAP |
| `sg-lab-users` | j.kowalski, a.nowak, t.cel | Group-based licensing, Intune and Defender for Office 365 assignments |

## Conditional Access
| ID | Name | Users | Target | Conditions | Control | Stage |
| --- | --- | --- | --- | --- | --- | --- |
| CA001 | Block legacy authentication | All users − sg-breakglass | All resources | Client apps: Exchange ActiveSync, Other clients | Block | 2 |
| CA002 | Require MFA for all users | All users − sg-breakglass | All resources | None | Authentication strength: Multifactor authentication | 2 |
| CA003 | Require phishing-resistant MFA for admins | sg-admins and admin directory roles − sg-breakglass | All resources | None | Authentication strength: Phishing-resistant MFA | 2 |
| CA004 | Sign-in risk medium or high | All users − sg-breakglass | All resources | Sign-in risk: medium, high | MFA strength, sign-in frequency every time | 2 |
| CA005 | User risk high | All users − sg-breakglass | All resources | User risk: high | Require risk remediation | 2 |
| CA006 | PIM activation step-up | All users − sg-breakglass | Authentication context c1 | None | Phishing-resistant MFA, sign-in frequency every time | 2 |
| CA007 | Require compliant device for admins | sg-admins − sg-breakglass | All resources | None | Require compliant device | 3 |

Every policy starts in report-only mode.

## Intune and Defender
| Item | Where |
| --- | --- |
| Windows compliance policy: BitLocker, Defender, firewall, minimum OS | Intune: Devices → Compliance |
| Windows security baseline | Intune: Endpoint security → Security baselines |
| BitLocker with recovery key in Entra ID | Intune: Endpoint security → Disk encryption |
| Update ring | Intune: Devices → Windows updates |
| Windows LAPS | Intune: Endpoint security → Account protection |
| ASR rules, audit then block | Intune: Endpoint security → Attack surface reduction |
| Defender for Endpoint onboarding of WS02 | Intune: Endpoint security → Endpoint detection and response |
| Defender for Endpoint onboarding of WS01 | Local script from the Defender portal |
| Defender for Office 365 preset policy (Standard) | Defender portal: Email & collaboration → Policies & rules |

## Detections
| Rule | Table | ATT&CK |
| --- | --- | --- |
| Break-glass account sign-in | SigninLogs | T1078.004 |
| Many failed sign-ins followed by a success | SigninLogs | T1110 |
| PowerShell download cradle (IEX, DownloadString) | DeviceProcessEvents | T1059.001 |
| New Run key persistence | DeviceRegistryEvents | T1547.001 |
| PIM role activation outside working hours | AuditLogs | T1078.004 |