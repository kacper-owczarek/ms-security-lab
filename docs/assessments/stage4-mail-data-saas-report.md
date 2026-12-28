# Stage 4 – Mail, data and SaaS report

**Period:** 2026-12-26 to 2026-12-28
**Scope:** Exchange Online and Defender for Office 365, Purview (sensitivity labels, DLP, Insider Risk Management), Defender for Cloud Apps, Conditional Access policy CA012.
**Evidence:** sanitized configuration in [`config-exports/m365/`](../../config-exports/) and [`config-exports/entra/`](../../config-exports/), raw evidence in `evidence/raw/` (git-ignored). All personal data used in the tests is fictional: generated PESEL and IBAN numbers with valid checksums.

## Result
A list with the national ID and bank account numbers of ten or more people no longer leaves the company
by mail without a recorded reason, and a Highly Confidential file can be read on a private computer but
not downloaded from the browser. Both controls let normal work inside the company through.

| Area | Control | State |
| --- | --- | --- |
| Mail | Preset security policies: Strict for Finance, Standard for everyone else; impersonation protection | On |
| Mail | SPF, DKIM (2048-bit), DMARC with `p=quarantine` | On |
| Mail | Tenant-wide Exchange settings, [`set-exchange-baseline.ps1`](../../scripts/set-exchange-baseline.ps1) | 13 of 13 match the baseline, 7 before |
| People | Attack simulation training: credential harvest campaign | Running until 2026-12-29 |
| Data | Sensitivity labels with a default label; Highly Confidential encrypts | On |
| Data | DLP for Exchange, SharePoint, OneDrive and Teams | Enforced after one day of simulation |
| Data | DLP for endpoints, just-in-time protection | Enforced for `sg-lab-users` |
| Data | Insider Risk Management: analytics and a data leak policy | On, no results yet |
| SaaS | Session control on non-compliant devices (CA012 and a session policy) | On |
| SaaS | Cloud Discovery through Defender for Endpoint; unsanctioned and monitored apps | On |
| SaaS | Alert on mass download | On |

## What was tested

**DLP, cloud** (sender `t.cel`, simulation first, then enforced)

| Test | Result |
| --- | --- |
| Data of 1 person to a private address | Delivered, the sender is notified |
| Data of 12 people to a private address | Stopped |
| The same, with a business reason | Delivered |
| Data of 12 people to a colleague | Delivered without interruption |
| Simulation results before enforcement | Both mails and one OneDrive file matched, a high severity alert for the larger mail, no unexpected items |

**DLP, endpoint** (WS02)

| Test | Result |
| --- | --- |
| Print a CSV file with data of 12 people | Stopped; continues after the user gives a reason |
| Print the same file again within a minute | Not asked again; the event records the same reason |
| Print a copy of the file, or the same file after a restart | Asked again |
| Copy from a CSV or TXT file to the clipboard | Audited, as designed |
| Print a TXT file from Notepad | **Not stopped**, see open items |

**Labels and session control**

| Test | Result |
| --- | --- |
| Highly Confidential attachment opened from a private account | Not possible, the file is encrypted |
| Highly Confidential file from OneDrive, colleague on a non-compliant computer | Opens in the browser, download blocked |
| General file, same user and computer | Downloads |
| Highly Confidential file on WS02 (compliant) | Downloads |

**SaaS and mail**

| Test | Result |
| --- | --- |
| Unsanctioned app (WeTransfer) on WS02 | Blocked |
| Monitored app (Dropbox) on WS02 | Warning that the user can bypass |
| 12 files downloaded from OneDrive within 5 minutes | Alert raised |
| SPF, DKIM and DMARC at an external recipient | All three pass |
| OAuth apps with high privileges | Only Microsoft Graph Command Line Tools, consented for one administrator |

## Design decisions

**Thresholds instead of one strict rule.** One PESEL number in a mail is everyday work in HR, twelve
in one file is an export. Up to 9 matches only inform the user; from 10 the mail is stopped, but a
reason lets it through. A block without a way out teaches people to use private mailboxes.

**Labels and DLP answer different questions.** A label says what the author declared, DLP checks what
is inside. The test mails with PESEL numbers carried the default General label, and DLP caught them.

**Microsoft's default labels.** They cover the four levels the company needs, and users know them from
other organizations. Changes: no Personal label, General by default, a reason required to lower a label.

**Read, but do not take away.** Blocking private computers outright would stop work from home on day
one. The session policy decides on three facts at once: who (CA012), from what device (compliance) and
which file (label). It also blocks files it cannot scan, because
encrypted files are not always readable for the proxy; the price is that some harmless files can be
blocked too.

**Block the app on the device, not on the network.** Defender for Endpoint enforces the decision on the
laptop, so it works outside the office. A file transfer service is blocked, a storage service that
customers may use gets a warning.

**No exclusion for Azure Rights Management in Conditional Access.** The exclusion exists so that external
recipients can open encrypted files. Highly Confidential is for employees only, and they pass MFA anyway.
To revisit if the company starts to send encrypted files to customers.

**Insider risk with pseudonyms.** Analysts see pseudonyms until an investigation needs a name. In Poland
monitoring employees also needs a legal basis, an entry in the work regulations and notice to staff, so
production starts with HR and legal, not with the wizard.

**DMARC at `p=quarantine` from the first day.** Microsoft 365 is the only sender of a new subdomain.
A company with several senders starts with `p=none` and reads the reports first.

**Exchange settings changed from their defaults**

| Setting | Before | After | Reason |
| --- | --- | --- | --- |
| Automatic forwarding to external addresses | Automatic | Off | Typical step after a mailbox takeover; now an explicit decision |
| User over the sending limits | Blocked for a day | Blocked until an admin acts | Mass sending usually means a compromised account |
| "External" tag in Outlook, MailTip for external recipients | Off | On | Helps to notice a mail that pretends to be internal |
| Calendar sharing with external people | On | Off | Meeting details help to prepare fraud against Finance |
| Third-party storage in Outlook on the web | On | Off | One way out for data fewer |

## Lessons
- **The configuration export found a gap again.** Impersonation protection was set only in the Strict
  policy. A preset protects its own recipients, so mail pretending to come from Finance was checked only
  when it was sent to Finance. The list is now in both policies.
- **Check the test before the control.** The mass download alert "did not work" because the files were on
  the desktop, not in OneDrive, and there was nothing to count. One query in the audit log showed it.
- **"No data" can mean "no access".** Sentinel tables looked empty because no Azure role was active:
  Global Reader is a role in Entra ID, not in Azure. Microsoft Sentinel Contributor on `rg-mslab`,
  eligible in PIM, now replaces activating Owner to read logs.
- **A typo in the DMARC report address fails silently.** Mail flows as before, only the
  reports never arrive. Checking that they do is part of the deployment.
- **Browsers behave differently behind the session proxy.** In Firefox OneDrive showed its offline
  message and greyed out opening and downloading; the same test worked in Edge.
- **Encrypted attachments depend on where they are opened.** Word for the web did not open an encrypted
  attachment from Outlook, but opened the same file from OneDrive.

## Open items

| Item | Decision |
| --- | --- |
| Printing TXT files from Notepad is not stopped, although DLP recognizes their content when copying | Accepted for the lab, cause not established; the sensitive files of the company are mostly Office, CSV and PDF |
| USB and network share restrictions are configured, but only printing was tested | WS02 is a virtual machine outside the office network; to test on a physical device |
| Desktop applications on non-compliant devices are outside session policies | Highly Confidential files stay encrypted there; production adds a compliant device requirement for desktop and mobile clients |
| Thresholds count each data type separately, so 9 people with PESEL and IBAN stay below the limit | Accepted; production tunes thresholds on a month of data |
| Attack simulation results | After the campaign ends on 2026-12-29 |
| Insider risk analytics, first DMARC reports | Results expected from 2026-12-30 |
| Enforcing the block automatically after a mass download | Stage 6: playbook with approval instead of an automatic suspension |

## Lab versus production
- One day of simulation; production simulates for weeks to see monthly processes such as payroll exports.
- 10 downloads in 5 minutes raise the alert; production starts higher and tunes the threshold.
- User reports go to the same mailbox as the DMARC reports; production uses a dedicated one watched by
  the security team.
- Encrypted files stay available offline without a time limit; production limits offline access, so a
  former employee loses the files they already downloaded.
- Endpoint DLP covers one user on one device; production rolls it out in waves: IT, one department, the rest.
