#!/usr/bin/env bash
# One-time bootstrap: everything that needs rights above the lab resource group.
# Run as the subscription owner (Cloud Shell, Bash). Safe to re-run.
#
# Real identifiers come from the environment, so this tracked file never has to be edited:
#   export SUBSCRIPTION_ID=<sub-id> GH_OWNER=<owner> GH_OWNER_ID=<owner_id> GH_REPO_ID=<repo_id>
#   export STATE_SA=stmslabtfstate<suffix>   # 3-24 lowercase letters/digits, globally unique
#   export NAME_SUFFIX=<suffix>              # the same value as the NAME_SUFFIX secret on GitHub
#   ./scripts/bootstrap-azure.sh
set -euo pipefail

: "${SUBSCRIPTION_ID:?export SUBSCRIPTION_ID first}"
: "${GH_OWNER:?export GH_OWNER first}"
: "${GH_OWNER_ID:?export GH_OWNER_ID first}"
: "${GH_REPO_ID:?export GH_REPO_ID first}"
: "${STATE_SA:?export STATE_SA first}"
: "${NAME_SUFFIX:?export NAME_SUFFIX first}"
# The GitHub API answers "null" when it is rate limited; such a value must not reach a federated credential
[[ "$GH_OWNER_ID" =~ ^[0-9]+$ && "$GH_REPO_ID" =~ ^[0-9]+$ ]] || { echo "GH_OWNER_ID and GH_REPO_ID must be numbers" >&2; exit 1; }
GH_REPO="ms-security-lab"
LOCATION="swedencentral"   # Standard_B2ats_v2 is NotAvailableForSubscription in other EU regions on this offer

az account set --subscription "$SUBSCRIPTION_ID"
SUB_SCOPE="/subscriptions/${SUBSCRIPTION_ID}"
LAB_RG_SCOPE="${SUB_SCOPE}/resourceGroups/rg-mslab"
NET_RG_SCOPE="${SUB_SCOPE}/resourceGroups/rg-mslab-net"
APP_RG_SCOPE="${SUB_SCOPE}/resourceGroups/rg-mslab-app"
KEY_VAULT_SCOPE="${LAB_RG_SCOPE}/providers/Microsoft.KeyVault/vaults/kv-mslab-${NAME_SUFFIX}"
STATE_SA_SCOPE="${SUB_SCOPE}/resourceGroups/rg-mslab-tfstate/providers/Microsoft.Storage/storageAccounts/${STATE_SA}"
STATE_CONTAINER_SCOPE="${STATE_SA_SCOPE}/blobServices/default/containers/tfstate"
SUBJECT_BASE="repo:${GH_OWNER}@${GH_OWNER_ID}/${GH_REPO}@${GH_REPO_ID}"

# 1. Resource providers (the pipeline cannot register them)
for ns in Microsoft.OperationalInsights Microsoft.OperationsManagement Microsoft.SecurityInsights \
          Microsoft.Network Microsoft.Compute Microsoft.KeyVault Microsoft.Storage \
          Microsoft.DevTestLab Microsoft.Insights Microsoft.Consumption \
          Microsoft.ManagedIdentity Microsoft.Security \
          Microsoft.HybridCompute Microsoft.GuestConfiguration Microsoft.HybridConnectivity; do
  az provider register --namespace "$ns" --output none
done
az provider register --namespace Microsoft.ManagedIdentity --wait --output none # needed in step 6

# 2. Resource groups by owner and lifecycle (ADR 0006), and the Terraform state.
#    rg-mslab-tier0 holds the Arc resource of the domain controller: no role is assigned here on
#    purpose, access is only through PIM.
for rg in rg-mslab rg-mslab-net rg-mslab-app rg-mslab-tier0 rg-mslab-tfstate; do
  az group create --name "$rg" --location "$LOCATION" --output none
done

# 3. State storage: Entra ID auth only, no shared keys, no public blobs,
#    versioning and soft delete so a bad apply or a deleted blob can be rolled back
if ! az storage account show --name "$STATE_SA" --resource-group rg-mslab-tfstate --output none 2>/dev/null; then
  az storage account create --name "$STATE_SA" --resource-group rg-mslab-tfstate \
    --location "$LOCATION" --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
    --allow-blob-public-access false --allow-shared-key-access false --output none
fi
az storage account blob-service-properties update --account-name "$STATE_SA" \
  --resource-group rg-mslab-tfstate --enable-versioning true \
  --enable-delete-retention true --delete-retention-days 14 \
  --enable-container-delete-retention true --container-delete-retention-days 14 --output none
az storage container-rm create --storage-account "$STATE_SA" --resource-group rg-mslab-tfstate \
  --name tfstate --output none
az lock create --name lock-tfstate --lock-type CanNotDelete --resource-group rg-mslab-tfstate \
  --notes "Terraform state; remove only after terraform destroy" --output none

# 4. Two pipeline identities: plan (read-only) and apply (changes, behind approval)
#    ensure_app NAME -> prints appId; creates the app and its service principal only if missing
ensure_app() {
  local name="$1" app_id
  app_id=$(az ad app list --display-name "$name" --query "[0].appId" -o tsv)
  if [[ -z "$app_id" ]]; then
    app_id=$(az ad app create --display-name "$name" --sign-in-audience AzureADMyOrg --query appId -o tsv)
  fi
  az ad sp show --id "$app_id" --output none 2>/dev/null || az ad sp create --id "$app_id" --output none
  echo "$app_id"
}

# ensure_fic APP_ID NAME CONTEXT: federated credential in the immutable subject format
ensure_fic() {
  local app_id="$1" name="$2" ctx="$3"
  if [[ -z "$(az ad app federated-credential list --id "$app_id" --query "[?name=='${name}'].name" -o tsv)" ]]; then
    az ad app federated-credential create --id "$app_id" --parameters "{
      \"name\": \"${name}\",
      \"issuer\": \"https://token.actions.githubusercontent.com\",
      \"subject\": \"${SUBJECT_BASE}:${ctx}\",
      \"audiences\": [\"api://AzureADTokenExchange\"]
    }" --output none
  fi
}

# assign APP_ID ROLE SCOPE: object ID and principal type avoid a Graph lookup race on new service principals
assign() {
  local sp_oid
  sp_oid=$(az ad sp show --id "$1" --query id -o tsv)
  az role assignment create --assignee-object-id "$sp_oid" --assignee-principal-type ServicePrincipal \
    --role "$2" --scope "$3" --output none
}

PLAN_APP_ID=$(ensure_app "gh-ms-security-lab-plan")
APPLY_APP_ID=$(ensure_app "gh-ms-security-lab-apply")

ensure_fic "$PLAN_APP_ID"  "gh-pull-request"    "pull_request"
ensure_fic "$APPLY_APP_ID" "gh-environment-lab" "environment:lab"

# 5. Least privilege
#    plan:  read the pipeline's RGs and read state (plan runs with -lock=false, so no write on the blob)
#    apply: change the pipeline's RGs and write state; cannot assign roles (Contributor)
for scope in "$LAB_RG_SCOPE" "$NET_RG_SCOPE" "$APP_RG_SCOPE"; do
  assign "$PLAN_APP_ID"  "Reader"      "$scope"
  assign "$APPLY_APP_ID" "Contributor" "$scope"
done
assign "$PLAN_APP_ID"  "Storage Blob Data Reader"      "$STATE_CONTAINER_SCOPE"
assign "$APPLY_APP_ID" "Storage Blob Data Contributor" "$STATE_CONTAINER_SCOPE"

# 6. Identity of the application VM: reads secrets from the vault, nothing else.
#    Created here, so the pipeline never needs the right to assign roles; Terraform only attaches it.
az identity create --name id-app-01 --resource-group rg-mslab-app --location "$LOCATION" --output none
if az keyvault show --name "kv-mslab-${NAME_SUFFIX}" --resource-group rg-mslab --output none 2>/dev/null; then
  az role assignment create --role "Key Vault Secrets User" --scope "$KEY_VAULT_SCOPE" \
    --assignee-principal-type ServicePrincipal \
    --assignee-object-id "$(az identity show --name id-app-01 --resource-group rg-mslab-app --query principalId -o tsv)" \
    --output none
else
  echo "WARNING: kv-mslab-${NAME_SUFFIX} not found. Check NAME_SUFFIX, or re-run after the first terraform apply." >&2
fi

# 7. Values for GitHub: Settings -> Secrets and variables -> Actions -> Secrets
#    (identifiers, not credentials; stored as secrets so public logs mask them, ADR 0001)
echo "AZURE_CLIENT_ID_PLAN=${PLAN_APP_ID}"
echo "AZURE_CLIENT_ID_APPLY=${APPLY_APP_ID}"
echo "AZURE_TENANT_ID=$(az account show --query tenantId -o tsv)"
echo "AZURE_SUBSCRIPTION_ID=${SUBSCRIPTION_ID}"
echo "TFSTATE_STORAGE_ACCOUNT=${STATE_SA}"
