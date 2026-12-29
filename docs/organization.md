# Simulated organization

The lab models one fictional company, so every control has an owner, a reason and a place in a
single design. Lab objects (accounts, machines, Azure resources) are real; the company profile is
invented. Items marked *planned* are not built yet.

## Profile
- A Polish SaaS scale-up: an HR and payroll platform for small and medium businesses. About 200
  employees in engineering, customer support, sales, finance and administration, working hybrid
  with an office in Warsaw.
- The company started in a small office with an Active Directory server (office network, printers,
  a finance application) and is moving to cloud-native IT: new laptops are Entra-joined and managed
  by Intune, infrastructure is code in GitHub. WS01 and WS02 stand for the two worlds.
- NIS2: a medium-sized cloud computing service provider (SaaS is one of the service models named in
  recital 33 of the directive), so an important entity in digital infrastructure (Annex I). A real
  company would confirm the classification with counsel. Poland's amended National Cybersecurity
  System Act (KSC) has applied since 3 April 2026: registration was due by 3 October 2026 and the
  obligations must be in place by 3 April 2027. The lab is, in effect, the implementation project
  with that deadline.
- Customer data: national ID numbers (PESEL), bank accounts (IBAN) and salaries of the customers'
  employees, processed on the customers' behalf under GDPR. A leaked export from the platform is
  risk number one.
- IT and security: three people and no 24/7 SOC. The design favours automated response and low
  alert noise over manual triage.
- Out of scope: the production SaaS platform (separate subscriptions run by the platform team),
  application security and the SDLC, physical security.

## People and accounts
| Account | Role in the company | What it demonstrates |
| --- | --- | --- |
| `j.kowalski` | Finance: invoices and bank transfers | Priority account in Defender for Office 365, DLP for IBAN and card numbers, BEC phishing simulation |
| `a.nowak` | Customer support: works with customers' payroll data | Highly Confidential label with encryption on data exports, DLP for PESEL numbers, passkey sign-in for a standard user |
| `t.cel` | Software developer, works remotely on WS02 | Intune compliance, Endpoint Privilege Management for developer tools, discovery of shadow IT and AI tools |
| `kacper.admin` | IT and security, cloud administrator | Just-in-time roles in PIM, phishing-resistant MFA, admin work from the managed device PAW01 only |
| `adm-kacper` | Active Directory administrator (Tier 0) | Signs in to DC01 only, never synchronized |
| `bg-01`, `bg-02` | Emergency access | Excluded from Conditional Access; alert on every sign-in planned for stage 6 |

Department groups: `sg-dept-finance`, `sg-dept-support` and `sg-dept-engineering`, dynamic groups on
the `department` attribute synchronized from AD: the scope for labels, DLP and phishing simulations.
Workload identities: the pipeline's `plan` and `apply` apps, the Cloud Sync gMSA,
`svc-domainjoin`, a honeytoken account and, in stage 6, managed identities of SOAR playbooks.

## Devices and servers
| Asset | Role | Management and protection |
| --- | --- | --- |
| DC01 | Domain controller from the first office: DNS, DHCP, Cloud Sync agent (Tier 0) | Defender for Identity sensor; planned: Azure Arc in monitor mode, Defender for Servers P2 (Defender for Endpoint), MDI sensor v3 |
| WS01 | Office PC in Finance, still domain-joined | Group Policy, Windows LAPS in AD, Defender for Endpoint; antivirus, ASR and firewall policies through Defender security settings management |
| WS02 | Developer laptop, remote work, outside the office network | Entra join, Intune compliance, BitLocker, Windows LAPS in Entra ID, security baseline, Defender for Endpoint, ASR, Endpoint Privilege Management |
| PAW01 | Managed admin device | Entra join, Intune compliance, security baseline, no Endpoint Privilege Management; admins reach admin portals only from it (CA007, optionally CA011) |
| `vm-app-01` | Internal support tool in Azure that produces customer data exports (planned) | Linux, no public IP, Bastion, Defender for Servers P2, logs through Azure Monitor Agent |

## Data and applications
- Microsoft 365: mail, Teams, department SharePoint sites (Finance and Support among them), OneDrive.
- Classification: Public, General, Confidential and Highly Confidential; Highly Confidential
  encrypts customer data exports and finance documents.
- DLP: built-in sensitive information types for PESEL, IBAN and payment card numbers in
  Exchange, SharePoint, OneDrive, Teams and on WS02.
- SaaS: Microsoft 365 and GitHub are sanctioned; other cloud apps, AI tools included, are found
  through discovery in Defender for Cloud Apps, and OAuth apps sit under app governance.
- Infrastructure code: this repository, deployed by GitHub Actions with OIDC.

## Azure
The lab subscription holds the company's IT and security workloads; the production platform runs
elsewhere. It is a small landing zone ([ADR 0006](decisions/0006-azure-landing-zone-and-tier0-arc.md)).

| Resource group | Content | Pipeline access |
| --- | --- | --- |
| `rg-mslab` | Log Analytics and Sentinel, Key Vault, data collection rules, SOAR playbooks | `apply`: Contributor |
| `rg-mslab-net` | Hub (Azure Firewall on demand, planned), spoke, NAT gateway, Bastion Developer, private endpoints | `apply`: Contributor |
| `rg-mslab-app` | Internal support tool VM and its managed identity | `apply`: Contributor |
| `rg-mslab-tier0` | Azure Arc resource of DC01 (planned) | None; Owner through PIM only |
| `rg-mslab-tfstate` | Terraform state | State container only |

## Access model
- **Tier 0:** DC01 and its Arc resource, the Cloud Sync agent, the Global Administrator, Privileged
  Role Administrator and Hybrid Identity Administrator roles, break-glass accounts. Anyone who can
  install extensions on the Arc resource can run code as SYSTEM on the domain controller, so the
  agent runs in monitor mode, the resource has its own resource group and Owner is granted through PIM only.
- **Tier 1:** the Azure subscription and its VMs, Security, Intune and Exchange Administrator roles,
  Microsoft Sentinel Contributor on `rg-mslab`, the pipeline's `apply` identity.
- **Tier 2:** WS01, WS02, user accounts and their data.
- Admins work from the managed device PAW01. Full privileged access workstations
  are common in large and regulated organizations; a company of this size usually relies on separate
  admin accounts, PIM, phishing-resistant MFA and admin access from a managed device, with a jump
  host or Cloud PC for Tier 0 work. The host PC is never joined to the lab tenant.

## Security operations
- Defender XDR and Sentinel in one portal. Detections follow this company's risks: a leaked export
  of customer data, business email compromise in Finance, takeover of an admin or developer account
  (repository and cloud access), ransomware on workstations.
- Response: automated investigation and attack disruption in Defender XDR; Sentinel automation rules
  and Logic Apps playbooks, with human approval for destructive actions.
- NIS2 reporting: an early warning within 24 hours and an incident notification within 72 hours,
  through the S46 system to the competent CSIRT. Incidents carry the facts both need.
- Posture: Maester and the Zero Trust Assessment for identity, Microsoft Secure Score, Exposure
  Management, Defender for Cloud with the Microsoft cloud security benchmark and the NIS2 standard.

## End-to-end scenario (stage 6, planned)
1. A phishing simulation targets Finance.
2. A sign-in with the captured password meets Conditional Access and sign-in risk policies.
3. An attempt to download a customer data export (Highly Confidential) on a non-compliant laptop is
   blocked by a Defender for Cloud Apps session policy.
4. An email with PESEL numbers is stopped by DLP.
5. The alerts form one incident; a playbook revokes the user's sessions after approval.
6. The incident holds what an NIS2 early warning in S46 needs.

## Lab versus production
- One domain controller and one Cloud Sync agent; production runs at least two of each.
- PAW01 is a VM on the same laptop as the rest of the lab; production uses a managed laptop or dedicated hardware.
- WS02 and PAW01 share a virtual switch outside the office network, so they work when DC01 is off. Only
  the host firewall (inbound blocked) separates them; production keeps admin devices on their own network.
- No VPN or private connection between on-premises and Azure; agents connect outbound over the internet.
- One subscription without management groups, and no production platform; policies would normally
  be assigned at management group scope.
- Evaluation and trial licences, three test users instead of 200 people.
