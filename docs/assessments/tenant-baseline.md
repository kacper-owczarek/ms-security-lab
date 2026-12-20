# Tenant baseline – Maester and Zero Trust Assessment

**Date:** 2026-12-09, right after the tenant, break-glass accounts and domain were set up (stage 1.1–1.2)
and before any identity hardening.
**Tools:** Maester 3.0.0, Zero Trust Assessment 3.1.0, run as the lab administrator.
**Purpose:** the "before" state for the [stage 2 report](stage2-identity-report.md).

| Measure | Result |
| --- | --- |
| Maester, all tests that ran | 58 passed, 181 failed, 4 errors (24% passed) |
| Maester, high-severity failures | 56 |
| Zero Trust Assessment, Identity pillar | 45 of 95 tests passed |
| Microsoft Secure Score | not meaningful yet: the score history starts at 0% on this date, while products were still being onboarded |

## Top findings
1. **No Conditional Access.** Only security defaults: no MFA policy for users and admins, legacy
   authentication and the device code flow not blocked (CIS 5.2.2.x, CISA 1.1, MT.1003–MT.1010).
2. **Standing Global Administrator with a mailbox.** The trial sign-up account held a permanent
   Global Administrator role and an Exchange mailbox; no PIM (ASD ISM-1175, CISA 7.4, DISA V-270335).
3. **Users could consent to applications**, and no admin consent workflow existed
   (CIS 5.1.5.2, CISA 5.2–5.3).
4. **Weak authentication methods enabled**: SMS, voice call and email one-time passcodes (CISA 3.5).
5. **Password protection in audit mode** and no phishing-resistant MFA requirement for administrators
   (EIDSCA PR01, CIS 5.2.2.5).

Raw reports stay in `evidence/raw/` (git-ignored): they contain tenant identifiers and user names.
