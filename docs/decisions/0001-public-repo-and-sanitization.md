# 0001: Public repository and sanitization

**Status:** Accepted

## Context
The lab is a portfolio for security engineering roles, so the repository is public.
It describes a real Microsoft 365 tenant and an on-prem AD lab, which produce
identifiers and evidence that should not be published.

## Decision
- Code, configuration exports, KQL rules and write-ups are public.
- Tenant ID, subscription ID, object IDs, user principal names and the custom domain
  are replaced with placeholders such as `<tenant-id>` and `<domain>`.
- Raw screenshots and exports go to `evidence/raw/`, which is git-ignored; only
  reviewed, sanitized copies are committed to `evidence/`.
- Workflow logs of a public repository are public. Terraform `plan` and `apply` output
  is written to files on the runner; the job summary lists only resource addresses and
  actions. On failure the last lines of the log are printed for debugging.
- Azure identifiers used by the pipeline (tenant, subscription, client IDs, state
  storage account, name suffix) are not credentials, but they are stored as GitHub
  secrets, not variables, so they are masked in public logs. A single non-sensitive
  variable, `AZURE_DEPLOY_ENABLED`, switches the Azure jobs on, because job-level
  conditions cannot read secrets.
- No secrets in the repository: Azure access uses OIDC federation, sensitive
  Terraform variables are marked `sensitive`, and push protection blocks known secret patterns.

## Consequences
Every commit with evidence needs a manual sanitization check. Some screenshots lose
detail, which is an accepted trade-off for publishing the work safely.
