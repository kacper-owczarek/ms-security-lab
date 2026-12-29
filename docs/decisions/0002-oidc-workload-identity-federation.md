# 0002: OIDC workload identity federation for the pipeline

**Status:** Accepted (revised: separate plan and apply identities)

## Context
GitHub Actions deploys Azure resources with Terraform. The repository is public,
so any long-lived credential stored for the pipeline is a standing risk: it can leak
through logs, forks or a compromised workflow, and it has to be rotated by hand.
A single identity for `plan` and `apply` would also let anyone who can open a pull
request in the repository obtain a token that can change infrastructure.

## Decision
- Two Entra ID app registrations with no client secret and no certificate. GitHub
  Actions exchanges its short-lived OIDC token for an Entra ID token.
  - `gh-ms-security-lab-plan`: federated credential for `pull_request`; Reader on
    `rg-mslab`, `rg-mslab-net` and `rg-mslab-app`, and Storage Blob Data Reader on the `tfstate` container.
  - `gh-ms-security-lab-apply`: federated credential for `environment:lab` only;
    Contributor on the same resource groups and Storage Blob Data Contributor on the `tfstate` container.
    The `lab` environment requires manual approval and deploys only from `main`.
- `plan` on pull requests runs with `-lock=false` because taking the state lock needs
  write access to the blob. A PR plan is advisory; the `apply` job re-plans on `main`
  under the lock and applies exactly that plan.
- Subjects use the immutable format with owner and repository IDs
  (`repo:<owner>@<owner_id>/<repo>@<repo_id>:...`), so a renamed or recreated account
  or repository with the same name cannot match.
- The `plan` job runs only for pull requests from this repository opened by a person:
  forked and Dependabot pull requests receive no OIDC token, so the job is skipped
  for them instead of failing.
- Contributor cannot assign roles. Role assignments are made by the bootstrap, as for the
  VM identity (ADR 0006), so the pipeline never needs that right.

## Consequences
No secret to rotate or leak, and a compromised pull request can read but not change
infrastructure or state.

- **Dependabot updates of the provider are not planned on the PR.** The `lab` approval comes
  before the `apply` job starts, so their plan appears only after the approval, in the job that
  applies it. Read the provider changelog before merging them.
- **The first state blob must be created by the apply identity.** On the first `init` the azurerm
  backend writes an empty state under a lock, which the read-only plan identity cannot do (403
  `AuthorizationPermissionMismatch`). The first deployment was therefore approved without a PR
  plan; from then on PR plans read the existing state.
- **Reader may miss actions a refresh needs** (for example `sharedKeys/action` on Log Analytics).
  If `plan` fails with 403, the fix is a custom role with that single action, not Contributor.
- **Reader also reads log data.** Its `*/read` action includes queries, so the plan identity can
  read the Sentinel workspace in `rg-mslab`, sign-in logs included. Only pull requests from this
  repository get a token; a custom role without the query actions would remove the access.
