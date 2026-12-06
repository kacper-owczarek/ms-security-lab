#!/usr/bin/env bash
# One-time bootstrap: everything that needs rights above the lab resource group.
set -euo pipefail

SUBSCRIPTION_ID="<sub-id>"
LOCATION="germanywestcentral"
GH_OWNER="<owner>";        GH_OWNER_ID="<owner_id>"
GH_REPO="ms-security-lab"; GH_REPO_ID="<repo_id>"
STATE_SA="stmslabtfstate<suffix>"   # 3-24 lowercase letters/digits, globally unique

az account set --subscription "$SUBSCRIPTION_ID"

# 1. Resource providers (the pipeline cannot register them)
for ns in Microsoft.OperationalInsights Microsoft.OperationsManagement Microsoft.SecurityInsights \
          Microsoft.Network Microsoft.Compute Microsoft.KeyVault Microsoft.Storage \
          Microsoft.DevTestLab Microsoft.Insights Microsoft.Consumption; do
  az provider register --namespace "$ns" --output none
done

# 2. Resource groups: the lab and the Terraform state
az group create --name rg-mslab --location "$LOCATION" --output none
az group create --name rg-mslab-tfstate --location "$LOCATION" --output none

# 3. State storage: Entra ID auth only, no shared keys, no public blobs
az storage account create --name "$STATE_SA" --resource-group rg-mslab-tfstate \
  --location "$LOCATION" --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
  --allow-blob-public-access false --allow-shared-key-access false --output none
az storage container-rm create --storage-account "$STATE_SA" --resource-group rg-mslab-tfstate \
  --name tfstate --output none

# 4. Pipeline identity
APP_ID=$(az ad app create --display-name "gh-ms-security-lab" --query appId -o tsv)
az ad sp create --id "$APP_ID" --output none

# 5. Federated credentials in the immutable subject format (owner and repo IDs)
SUBJECT_BASE="repo:${GH_OWNER}@${GH_OWNER_ID}/${GH_REPO}@${GH_REPO_ID}"
for pair in "gh-pull-request:pull_request" "gh-environment-lab:environment:lab"; do
  name="${pair%%:*}"; ctx="${pair#*:}"
  az ad app federated-credential create --id "$APP_ID" --parameters "{
    \"name\": \"${name}\",
    \"issuer\": \"https://token.actions.githubusercontent.com\",
    \"subject\": \"${SUBJECT_BASE}:${ctx}\",
    \"audiences\": [\"api://AzureADTokenExchange\"]
  }" --output none
done

# 6. Least privilege: Contributor on the lab RG, data access to the state container only
az role assignment create --assignee "$APP_ID" --role Contributor \
  --scope "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/rg-mslab" --output none
az role assignment create --assignee "$APP_ID" --role "Storage Blob Data Contributor" \
  --scope "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/rg-mslab-tfstate/providers/Microsoft.Storage/storageAccounts/${STATE_SA}/blobServices/default/containers/tfstate" \
  --output none

echo "AZURE_CLIENT_ID=${APP_ID}"
echo "AZURE_TENANT_ID=$(az account show --query tenantId -o tsv)"
echo "AZURE_SUBSCRIPTION_ID=${SUBSCRIPTION_ID}"
echo "TFSTATE_STORAGE_ACCOUNT=${STATE_SA}"