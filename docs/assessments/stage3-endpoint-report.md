# Stage 3 – Endpoint hardening report

**Period:** 2026-12-22 to 2026-12-26
**Scope:** three Windows 11 workstations (WS01, WS02, PAW01), Intune, Defender for Endpoint, the two device-related Conditional Access policies.
**Evidence:** sanitized configuration in [`config-exports/intune/`](../../config-exports/) and [`config-exports/entra/`](../../config-exports/), raw evidence in `evidence/raw/` (git-ignored).

## Result
Cloud administration now works only from a compliant, managed device with a hardware key. Users have
no local administrator rights, but can still get a single program elevated. All three workstations
report to Defender for Endpoint.

| Control | WS01 (domain-joined) | WS02 (Entra-joined) | PAW01 (admin device) |
| --- | --- | --- | --- |
| Management channel | Group Policy, Defender security settings management | Intune | Intune |
| Compliance policy | – | Yes, MDE risk up to Medium | Yes, MDE risk up to Low |
| BitLocker, key in Entra ID | – | Yes | Yes |
| Windows LAPS | In AD | In Entra ID | In Entra ID |
| Security baseline (Windows 11 26H2) | Deferred (Group Policy version) | Yes | Yes |
| Antivirus, ASR and firewall policies | Yes | Yes | Yes |
| Endpoint Privilege Management | – | Yes | No, on purpose |

## What was tested

| Test | Result |
| --- | --- |
| Admin sign-in from an unmanaged computer | Blocked by CA007; the same account works from PAW01 |
| Break-glass sign-in from an unmanaged computer | Works for both accounts ([runbook](../runbooks/break-glass.md)) |
| Defender for Endpoint detection test on WS01 | Alert raised |
| Live Response on WS02 | Session works |
| Security baseline on WS02 | Credential Guard and memory integrity running, LSASS protected (event 12), NTLMv2 only |
| UAC as a standard user on WS02 | Asks for credentials and accepts the LAPS account |
| LAPS password after use | Rotated about an hour later |
| Elevation of an unknown installer | Waits for administrator approval |
| Elevation of an installer with a rule | Starts after the user gives a reason, without approval |
| Network protection on WS02 | Microsoft's test site is blocked in PowerShell |
| Custom indicator for a test domain, scoped to the workstation device group | Blocked on WS02 |

## Design decisions

**One owner for each setting.** LAPS, antivirus, ASR, firewall and Edge SmartScreen have their own
policies, so the same settings are not configured in the security baseline. These controls change
often (audit to block, exceptions); the baseline rarely does.

**Deviations from the security baseline**

| Setting | Baseline | Here | Reason |
| --- | --- | --- | --- |
| Credential Guard, memory integrity, LSA protection | UEFI lock | On, without the lock | A lock cannot be removed by policy; production adds it after a pilot |
| UAC for standard users | Deny automatically | Ask for credentials | Needed to use the LAPS account; automatic denial fits once EPM covers all needs |
| Minimum password length in Device Lock | 14 | Not configured | It forced a 14-character Windows Hello PIN. The PIN is bound to the device and protected by the TPM, and LAPS sets the length for the local administrator |
| Administrator protection | Recommended | Not used | [Not supported together with EPM elevations](https://learn.microsoft.com/en-us/intune/epm/troubleshoot-known-issues) |

**ASR: three rules in block, 15 in audit.** Credential theft from LSASS, abuse of vulnerable signed
drivers and persistence through WMI belong to Microsoft's standard protection rules, which usually do
not need a long audit. The review of seven days of audit data showed 15 events, all for the LSASS rule
and all from `svchost.exe`, a known source of noise. On WS02 and PAW01 the LSASS rule overlaps with LSA
protection from the baseline; WS01 has no baseline yet, so the rule stays on everywhere. The other
rules stay in audit so that the simulations in stage 6 show what they would have caught. Controlled
folder access is also in audit.

**EPM: hash or publisher.** The 7-Zip installer has no trusted signature, so its rule matches one file
hash and needs an update with every version. Signed applications can use a rule for the publisher and
product name. A downloaded file has to be unblocked first, because EPM does not elevate files with the
Mark of the Web; production would distribute common applications through Company Portal.

**PAW01 as a lighter privileged access workstation.** For three administrators in a company of 200
people: separate admin accounts, PIM, hardware keys and one managed device, without dedicated hardware.
It has no EPM, because an admin device should not offer a way to ask for elevation. It sits on a
virtual switch outside the office network and works when DC01 is off.

## Lessons
- **A Global Administrator was silently a local administrator.** By default Entra ID adds the Global
  Administrator role to local administrators on every device joined to it, so activating the role in PIM
  also opened every workstation. `net localgroup` does not show this entry; ADSI does. The setting is
  off and the role was removed from both devices.
- **Green in Intune means delivered, not correct.** The Edge policy reported success while it forced
  SmartScreen *off*: the settings catalog adds settings as Disabled. `edge://policy` showed it.
- **Pilot groups pay off.** The baseline changed the PIN requirement for one test user, not for the
  whole company.
- **Check who is in a group, not how many.** The baseline was first assigned to a group whose only
  member was WS01, a device that this kind of policy cannot reach.
- **A PAW blocks files in both directions.** The baseline turns off drive redirection, so this export
  left PAW01 as Base64 text in the clipboard and was verified with a file hash.
- **DHCP can look healthy and not work.** On DC01 it started before Active Directory and stopped
  serving clients while the service was still running. A delayed start fixed it.
- **Check the object before the mechanism.** The custom indicator looked broken for a day and a half,
  because the test used a different domain than the one in the indicator. Reading the entry back in the
  portal would have taken a minute.

## Open items

| Item | Decision |
| --- | --- |
| Remaining ASR rules, outbound connections of `mshta.exe` | Decide after the simulations in stage 6 |
| Security baseline for WS01 | Deferred: Group Policy version from the Security Compliance Toolkit, free after the trial |
| Startup PIN for BitLocker | Not used: silent encryption relies on the TPM only. Production should consider it for admin devices and executives |
| Disabling NTLM, LDAP signing and encryption on clients | Deferred: needs an audit of dependencies first |
| Windows Update rings, App Control, Windows Hello for Business | Deferred as cheap after the trial ([ADR 0005](../decisions/0005-trial-scope-and-cost-model.md)) |

## Lab versus production
- PAW01 is a VM on the administrator's own computer, so the host could compromise it. Production uses a
  physical device.
- One device per pilot group and days of audit data; production uses rings and about 30 days.
- Windows Hello is not set up on PAW01: registration needs the security key, which the basic Hyper-V
  session does not see, while the enhanced session does not allow Windows Hello registration.
