# Active Directory assessment – PingCastle

**Date:** 2026-12-06 – 2026-12-07
**Scope:** lab forest `ad.lab.<domain>` – one domain controller (DC01), one domain-joined Windows 11 (WS01)
**Tool:** PingCastle Community, `--healthcheck --level Full`, run from WS01 as a standard domain user

> Lab environment. Two weaknesses were seeded on purpose with `scripts/seed-ad-findings.ps1`.
> Raw reports stay in `evidence/raw/pingcastle/` (git-ignored) because they contain domain details.

## Result

PingCastle scores each category from 0 (clean) to 100; the overall score is the worst category.

| Category            | Baseline | After batch 1 | Final |
|---------------------|---------:|--------------:|------:|
| **Overall**         |   **50** |        **35** | **10** |
| Stale Objects       |       45 |             5 |     5 |
| Privileged Accounts |       50 |            10 |    10 |
| Trusts              |        0 |             0 |     0 |
| Anomalies           |       45 |            35 |     5 |

## Method

1. Seed two known weaknesses (Kerberoastable Domain Admin, account without pre-authentication).
2. Baseline scan with a standard user account – this is what any phished user can read about the domain.
3. Fix in batches, highest risk first; checkpoint the VMs before each batch.
4. Rescan after each batch and compare scores and rules.

## Changes

| Issue | Why it matters | Change |
|-------|----------------|--------|
| Service account with an SPN in Domain Admins | Kerberoasting: offline cracking of the service ticket gives Domain Admin | Removed from Domain Admins, AES only; `adminCount` cleared and ACL inheritance restored (AdminSDHolder leftovers) |
| Account without Kerberos pre-authentication | AS-REP roasting: offline cracking without any credentials | Pre-authentication re-enabled |
| `ms-DS-MachineAccountQuota` = 10 | Any user can create computer accounts (start of RBCD-style attacks) | Set to 0; joins done by `svc-domainjoin`, delegated only on `OU=Workstations` |
| Print Spooler running on the DC | Authentication coercion of the DC | Service stopped and disabled |
| Admin accounts delegable | Credentials can be delegated to a compromised service | "Account is sensitive and cannot be delegated" on admin accounts |
| AD Recycle Bin disabled | Slow, risky recovery of deleted objects | Enabled |
| Minimum password length below 14 | Weak passwords for accounts without MFA | 14 characters |
| LM / NTLMv1 accepted | Fast cracking and downgrade | GPO `SEC - NTLMv2 only` (send NTLMv2 only, refuse LM and NTLM) |
| No hardened UNC paths | Man-in-the-middle on GPO and logon scripts (MS15-011) | GPO `SEC - Hardened UNC Paths`: SYSVOL and NETLOGON require mutual authentication and integrity |
| Incomplete DC audit policy | No visibility for Defender for Identity or a SIEM | `DefenderForIdentity` module configuration plus GPO `SEC - DC Audit` (Kerberos, logon, process creation, privilege use; subcategory settings forced) |
| No LAPS | One local admin password reused across machines enables lateral movement | Windows LAPS on WS01: built-in Administrator (RID 500), 8-word passphrase, encrypted in AD, 30-day rotation, reset 8 h after use; setup account disabled |
| Schema Admins populated | Standing, rarely needed privilege | Emptied right after the LAPS schema extension |

## Accepted and remaining

- **Single domain controller** – accepted lab simplification, see [ADR 0004](../decisions/0004-on-prem-lab-simplifications.md).
- **Stale Objects (5) and Privileged Accounts (10)** – low-score rules left to review.

## What would differ in production

- **NTLM:** audit NTLM usage first, list the systems that still need it, pilot on one OU, then block.
- **Machine account quota:** find who joins computers today (service desk, deployment tooling), delegate to them, then set the quota to 0.
- **LAPS:** roll out per OU; decide who may read passwords (service desk or Tier 0 only) and audit the reads.
- **Audit policy:** more events means more SIEM data – estimate the volume and cost before enabling it everywhere.
- **Scale:** in an AD with years of history the same score is weeks of work and change approvals, not two evenings.