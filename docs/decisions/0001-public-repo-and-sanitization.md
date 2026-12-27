# 0001: Public repository and sanitization

**Status:** Accepted

## Context
The lab is a portfolio for security engineering roles, so the repository is public.
It describes a real Microsoft 365 tenant and an on-prem AD lab, which produce
identifiers and evidence that should not be published.

## Decision
- Code, configuration exports, KQL rules and write-ups are public.
- Tenant ID, subscription ID, object IDs, the custom domain and public IP ranges are
  replaced with placeholders such as `<tenant-id>` and `<domain>`. Account names stay
  readable without the domain (`kacper.admin@<domain>`), so the documents make sense.
- Raw screenshots and exports go to `evidence/raw/`, which is git-ignored; only
  reviewed, sanitized copies reach `config-exports/` and the reports in `docs/`.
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
