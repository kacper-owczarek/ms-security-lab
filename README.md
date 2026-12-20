# Microsoft Security Lab

Hands-on lab of a small hybrid company secured with the Microsoft security stack:
Active Directory synced to Entra ID, Conditional Access and PIM, Intune, Defender XDR
and Microsoft Sentinel, with Azure infrastructure built by Terraform from GitHub Actions.

## Scope
- **In scope:** identity (AD, Entra ID, Cloud Sync, CA, PIM), endpoints (Intune, MDE, LAPS),
  email (MDO), detection (Sentinel, KQL), infrastructure as code (Terraform, OIDC, Checkov).
- **Out of scope:** production data, other people's tenants, malware beyond Atomic Red Team tests.

## Architecture

```mermaid
flowchart LR
  subgraph LAB["Hyper-V lab (10.10.10.0/24)"]
    DC01["DC01: AD DS, DNS, DHCP<br/>Cloud Sync agent, MDI sensor"]
    WS01["WS01: Windows 11, domain-joined"]
    WS02["WS02: Windows 11, Entra-joined"]
  end
  subgraph M365["Microsoft 365 E5 tenant"]
    ENTRA["Entra ID: CA, PIM, ID Protection"]
    INTUNE["Intune"]
    XDR["Defender XDR: MDE, MDI, MDO"]
  end
  subgraph AZ["Azure subscription"]
    SENT["Log Analytics + Sentinel"]
    INFRA["VNet, NSG, Key Vault<br/>test VM (optional)"]
  end
  GH["GitHub Actions: Terraform, Checkov<br/>plan: Reader, apply: Contributor + approval"]
  DC01 -- "Cloud Sync" --> ENTRA
  DC01 -- "MDI" --> XDR
  WS01 -- "MDE" --> XDR
  WS02 -- "Entra join" --> INTUNE
  WS02 -- "MDE" --> XDR
  ENTRA -- "sign-in and audit logs" --> SENT
  XDR -- "incidents, selected tables" --> SENT
  M365 -- "Microsoft 365 audit" --> SENT
  GH -- "OIDC, no secrets" --> AZ
```

## Status
| Stage | Content | Status |
| --- | --- | --- |
| 0 | Repo, on-prem AD lab, Terraform pipeline, tenant plan, AD assessment | Done |
| 1 | Tenant and Sentinel | In progress |
| 2 | Identity: Cloud Sync, CA, PIM, MDI | In progress |
| 3 | Endpoints and email: Intune, MDE, LAPS, MDO | Planned |
| 4 | Attack simulations and detections | Planned |
| 5 | Write-ups and publication | Planned |

## Results
- [Active Directory assessment – PingCastle (risk score 50 → 10)](docs/assessments/pingcastle.md)
- [Stage 2 identity hardening report (Maester 24% → 51% on the same tests, Entra ID 29% → 64%)](docs/assessments/stage2-identity-report.md) and [control map with licensing and NIS2](docs/assessments/stage2-control-map.md)
- [Tenant baseline before hardening](docs/assessments/tenant-baseline.md)
- [Tenant design: accounts, groups, Conditional Access, detections](docs/tenant-plan.md)
- [Deployed Entra ID configuration, sanitized export](config-exports/)
- [Microsoft Sentinel data sources and cost controls](docs/sentinel-costs.md)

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
  `validate` (Terraform fmt and validate, Checkov) required on every pull request.
- Azure deployments use OIDC federation with two identities: `plan` is read-only, `apply` runs only
  from `main` after manual approval in the `lab` environment ([ADR 0002](docs/decisions/0002-oidc-workload-identity-federation.md)).
- Actions are pinned to commit SHAs; Dependabot proposes updates.
- Secret scanning with push protection, Dependabot alerts and updates, private vulnerability reporting
  ([security policy](SECURITY.md)).