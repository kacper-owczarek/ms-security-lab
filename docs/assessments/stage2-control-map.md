# Stage 2 – Control map

Each identity control deployed in stage 2 with the minimum license it needs, what a customer on
Microsoft 365 E3 (Entra ID P1, no P2, no Defender for Identity) can do instead, the Zero Trust principle
it serves and the NIS2 Article 21(2) measure it supports. Licensing is summarized for planning; check
current Microsoft licensing terms before quoting it to a customer.

**Zero Trust:** VE = verify explicitly, LP = use least privilege, AB = assume breach.
**NIS2 Art. 21(2):** (b) incident handling, (c) business continuity, (d) supply chain security,
(e) security in acquisition, development and maintenance, (f) assessing effectiveness,
(g) basic cyber hygiene, (i) access control and asset management, (j) multi-factor authentication.

| Control | Minimum license | With M365 E3 | ZT | NIS2 |
| --- | --- | --- | --- | --- |
| Phishing-resistant MFA for admins: passkey profiles, attestation, allowed key models (CA003) | Entra ID P1 (authentication strength) | Same | VE | (i), (j) |
| MFA for all users, Authenticator with number matching and context (CA002) | Entra ID P1 | Same | VE | (j) |
| Weak methods disabled (SMS, voice, email OTP, OATH codes) | Free | Same | VE | (j) |
| Block legacy authentication, device code flow and authentication transfer (CA001, CA008) | Entra ID P1 | Same | VE | (i) |
| Security info and device registration require MFA, onboarding with TAP (CA009, CA010) | Entra ID P1 | Same | VE | (i), (j) |
| Risk-based Conditional Access: sign-in risk → MFA, user risk → remediation (CA004, CA005) | Entra ID P2 | Not included: add Entra ID P2 (or E5 Security) for all users, or keep static MFA everywhere and review risky sign-ins manually | AB | (b), (i) |
| Just-in-time admin roles with step-up (PIM, authentication context `c1`, CA006) | Entra ID P2 for each admin | P2 licenses for admins only; without them, separate admin accounts with standing roles and periodic manual reviews | LP | (i) |
| No permanent active role assignments in PIM role settings | Entra ID P2 | As above | LP | (i) |
| Quarterly access reviews: Global and Security Administrator, Owner and User Access Administrator on the subscription | Entra ID P2 | Not included: review role assignments by hand | LP | (i) |
| Protected actions for CA, named locations, cross-tenant settings, permanent deletion | Entra ID P1 | Same | LP, AB | (i) |
| Restricted management administrative unit for CA groups | Entra ID P1 | Same | LP | (i) |
| Two break-glass accounts: cloud-only, passkeys, excluded from CA, custom Maester test | Free (P1 for CA) | Same | AB | (c) |
| User consent disabled, admin consent workflow | Free | Same | LP | (d), (i) |
| Tenant settings: no app registration, tenant or group creation by users; restricted guests; admin center pages hidden (friction only); legacy PowerShell blocked | Free | Same | LP | (g), (i) |
| Password protection with custom banned list (cloud) | Entra ID P1 | Same | VE | (g) |
| Cloud Sync with password hash sync; Tier 0 accounts out of scope | Free | Same | LP | (i) |
| SSPR with password writeback for users, blocked for admins | Entra ID P1 | Same | VE | (c), (i) |
| Device settings: BitLocker key read blocked for users, device limit, Entra LAPS | Free (Intune for LAPS policy) | Same | LP | (i) |
| SharePoint: legacy authentication blocked, idle session sign-out | SharePoint Online (in E3) | Same | VE | (i) |
| Defender for Identity sensor and honeytoken account | Defender for Identity (E5, E5 Security or standalone) | Not included: buy MDI, or run PingCastle regularly and forward DC security events to Sentinel | AB | (b) |
| AD hardening: LDAP signing, admin accounts not delegatable, Protected Users | Windows Server | Same | AB | (e), (g) |
| Identity logs in Sentinel: Entra ID, Microsoft 365 audit, Azure Activity | Azure pay-as-you-go (several sources free) | Same | AB | (b) |
| Measurement and configuration as code: Maester, ZTA, sanitized exports in Git | Free tools | Same | – | (f) |

**For an E3 customer:** almost every control in this stage fits in Entra ID P1. The gap is P2
(risk-based policies and PIM) and Defender for Identity. The cheapest way to close the most important
part of it is P2 for administrators only, which brings just-in-time roles with step-up to the accounts
with the highest impact.
