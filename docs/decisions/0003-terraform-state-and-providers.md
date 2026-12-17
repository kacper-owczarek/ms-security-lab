# 0003: Terraform state and provider registration

**Status:** Accepted

## Context
Azure infrastructure is deployed by Terraform from GitHub Actions. The state file
holds resource IDs and can hold sensitive values, and the pipeline identity should
have the smallest possible scope.

## Decision
- State lives in a dedicated storage account in `rg-mslab-tfstate`, separate from the
  lab resource group, so `terraform destroy` on the lab cannot delete its own state.
- The storage account allows Entra ID authentication only: shared keys and public
  blob access are disabled; the apply identity has Storage Blob Data Contributor and the
  plan identity Storage Blob Data Reader, both on the
  `tfstate` container only. Blob versioning and 14-day soft delete for blobs and
  containers allow rolling back a corrupted or deleted state; a `CanNotDelete` lock
  protects `rg-mslab-tfstate`.
- Resource providers are registered once by `scripts/bootstrap-azure.sh` run by the
  subscription owner. The provider block sets `resource_provider_registrations = "none"`
  because the pipeline is Contributor on `rg-mslab` and has no subscription-level rights.
- The `azurerm` provider is pinned to `~> 5.0`; `.terraform.lock.hcl` is committed with
  hashes for Windows and Linux.
- Every pull request runs `fmt`, `validate` and Checkov; findings are published as SARIF.
  Skipped checks carry an inline justification.

## Consequences
Adding a new Azure service needs a manual provider registration by the owner. Plan and
apply use separate identities (ADR 0002).