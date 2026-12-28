# Microsoft Security Lab

Hands-on lab of a mid-sized hybrid company secured with the Microsoft security stack:
Active Directory synced to Entra ID, Conditional Access and PIM, Intune, Defender XDR
(Endpoint, Identity, Office 365, Cloud Apps), Purview, Defender for Cloud and Microsoft Sentinel,
with Azure infrastructure built by Terraform from GitHub Actions.

## Simulated organization
The lab stands in for one fictional company: a Polish SaaS scale-up (an HR and payroll platform)
with about 200 employees, an important entity under NIS2 with obligations due by April 2027, run by
a three-person IT and security team without a 24/7 SOC. Test users stand for Finance, Customer
Support and Engineering, so every control has an owner and a reason.
Profile, people, devices, data, access tiers and the Azure layout: [docs/organization.md](docs/organization.md).

## Scope
- **In scope:** identity (AD, Entra ID, Cloud Sync, Conditional Access, PIM), endpoints (Intune,
  Windows LAPS, Endpoint Privilege Management, Defender for Endpoint, ASR), mail (Defender for
  Office 365), data (Purview labels and DLP), SaaS (Defender for Cloud Apps), Azure (Defender for
  Cloud, Azure Arc, hub-spoke network, Bastion, Azure Firewall), detection and response (Defender XDR,
  Sentinel, KQL, Logic Apps), infrastructure as code (Terraform, OIDC, Checkov).
- **Out of scope:** production data, other people's tenants, the simulated company's production platform,
  malware beyond Atomic Red Team tests (run only on the lab workstations WS01 and WS02).

## Architecture
Dashed boxes are planned.

```mermaid
flowchart LR
  subgraph LAB["On-premises: Hyper-V lab"]
    subgraph OFFICE["Office network 10.10.10.0/24"]
      DC01["DC01 (Tier 0): AD DS, DNS, DHCP<br/>Cloud Sync agent, MDI sensor"]
      WS01["WS01: office PC<br/>domain-joined, GPO, LAPS in AD"]
    end
    subgraph REMOTE["Outside the office: internet only"]
      WS02["WS02: developer laptop<br/>Entra-joined, Intune"]
      PAW01["PAW01: managed admin device<br/>Entra-joined, Intune"]
    end
  end
  subgraph M365["Microsoft 365 E5 tenant"]
    ENTRA["Entra ID<br/>CA, PIM, ID Protection"]
    INTUNE["Intune<br/>compliance, baseline, LAPS, EPM"]
    XDR["Defender XDR<br/>MDE, MDI, MDO, MDA"]
    PURVIEW["Purview<br/>labels, DLP, insider risk"]
  end
  subgraph AZ["Azure subscription"]
    MGMT["rg-mslab: Log Analytics + Sentinel<br/>Key Vault, SOAR playbooks (planned)"]
    NET["rg-mslab-net: hub with Azure Firewall (on demand)<br/>spoke with Bastion Developer, NAT gateway"]:::planned
    APP["rg-mslab-app: internal support tool VM<br/>no public IP"]:::planned
    T0["rg-mslab-tier0: Azure Arc for DC01<br/>monitor mode, no pipeline access"]:::planned
    MDC["Defender for Cloud<br/>CSPM, Servers P2, NIS2"]:::planned
  end
  GH["GitHub Actions: Terraform, Checkov<br/>plan: Reader, apply: Contributor + approval"]
  DC01 -- "Cloud Sync" --> ENTRA
  DC01 -- "MDI" --> XDR
  DC01 -.->|"Arc"| T0
  WS01 & WS02 & PAW01 -- "MDE" --> XDR
  WS02 & PAW01 -- "managed by" --> INTUNE
  PAW01 -- "admin sign-ins only" --> ENTRA
  NET --- APP
  T0 -.->|"Defender for Servers"| MDC
  APP -.->|"Defender for Servers"| MDC
  MDC -.->|"alerts"| XDR
  PURVIEW -- "DLP alerts" --> XDR
  ENTRA -- "sign-in and audit logs" --> MGMT
  XDR -- "incidents, selected tables" --> MGMT
  M365 -- "Microsoft 365 audit" --> MGMT
  GH -- "OIDC, no secrets" --> AZ
  classDef planned stroke-dasharray: 5 5
```

## Status
| Stage | Content | Status |
| --- | --- | --- |
| 0 | Repo, on-prem AD lab, Terraform pipeline, tenant plan, AD assessment | Done |
| 1 | Tenant and Sentinel | Done |
| 2 | Identity: Cloud Sync, Conditional Access, PIM, MDI, assessment before and after | Done |
| 3 | Endpoints: Intune, Windows LAPS, Endpoint Privilege Management, Defender for Endpoint, ASR, managed admin device | Done |
| 4 | Mail, data and SaaS: Defender for Office 365, Purview, Defender for Cloud Apps | Done |
| 5 | Azure and servers: Defender for Cloud, Azure Arc, hub-spoke network, Bastion, Azure Firewall | Planned |
| 6 | Simulations, detections and SOAR | Planned |
| 7 | Write-ups and publication | Planned |

The order follows cost after the trial: features that only Microsoft 365 E5 or a free trial
period provides come first, cheap ones later ([ADR 0005](docs/decisions/0005-trial-scope-and-cost-model.md)).

## Results
- [Active Directory assessment – PingCastle (risk score 50 → 10)](docs/assessments/pingcastle.md)
- [Stage 2 identity hardening report (Maester 24% → 51% on the same tests, Entra ID 29% → 64%)](docs/assessments/stage2-identity-report.md) and [control map with licensing and NIS2](docs/assessments/stage2-control-map.md)
- [Stage 3 endpoint hardening report](docs/assessments/stage3-endpoint-report.md)
- [Stage 4 mail, data and SaaS report](docs/assessments/stage4-mail-data-saas-report.md)
- [Tenant baseline before hardening](docs/assessments/tenant-baseline.md)
- [Tenant design: accounts, groups, Conditional Access, endpoints, data, detections](docs/tenant-plan.md)
- [Deployed Entra ID, Intune, mail and Purview configuration, sanitized export](config-exports/)
- [Microsoft Sentinel data sources and cost controls](docs/sentinel-costs.md)
- [Break-glass runbook](docs/runbooks/break-glass.md)

## Design decisions
See [docs/decisions](docs/decisions/).

## Sanitization
Tenant IDs, domain names and IP addresses outside the lab range are replaced with placeholders.
Raw evidence stays in `evidence/raw/`, which is git-ignored.

## Supply chain
- GitHub account protected with hardware-backed passkeys (two FIDO2 security keys).
- Git over SSH with `ed25519-sk` keys that never leave the security key; every push needs PIN and touch.
- My commits are signed with the same hardware key; merge commits are signed by GitHub. All show as Verified.
- Branch ruleset on `main`: pull requests only, signed commits required, no force pushes or deletions,
  `validate` (Terraform fmt and validate, Checkov) and `plan` required on every pull request.
- Azure deployments use OIDC federation with two identities: `plan` is read-only, `apply` runs only
  from `main` after manual approval in the `lab` environment ([ADR 0002](docs/decisions/0002-oidc-workload-identity-federation.md)).
- Actions are pinned to commit SHAs; Dependabot proposes updates.
- Secret scanning with push protection, Dependabot alerts and updates, private vulnerability reporting
  ([security policy](SECURITY.md)).
