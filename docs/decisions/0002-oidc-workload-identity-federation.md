# 0002: OIDC workload identity federation for the pipeline

**Status:** Accepted

## Context
GitHub Actions deploys Azure resources with Terraform. The repository is public,
so any long-lived credential stored for the pipeline is a standing risk: it can leak
through logs, forks or a compromised workflow, and it has to be rotated by hand.

## Decision
- The pipeline identity is an Entra ID app registration with no client secret and no
  certificate. GitHub Actions exchanges its short-lived OIDC token for an Entra ID token.
- Two federated credentials, each limited to one context:
  - `pull_request`: used by the `plan` job;
  - `environment:lab`: used by the `apply` job, which requires manual approval and
    runs only from `main`.
- Subjects use the immutable format with owner and repository IDs
  (`repo:<owner>@<owner_id>/<repo>@<repo_id>:...`), so a renamed or recreated account
  or repository with the same name cannot match.
- Forked pull requests do not receive `id-token: write`, so they cannot request tokens.
- The identity is Contributor on `rg-mslab` and Storage Blob Data Contributor on the
  state container only.

## Consequences
No secret to rotate or leak. In this lab `plan` and `apply` share one identity; in
production they would use separate identities, Reader for `plan` and Contributor for
`apply`, so a compromised pull request could not change infrastructure.