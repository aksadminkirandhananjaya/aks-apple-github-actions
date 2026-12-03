
#!/usr/bin/env bash
set -euo pipefail

# Usage:
# ./scripts/create-github-oidc-app.sh <github-owner> <repository-name> [branch] [subject]
#
# Example:
# ./scripts/create-github-oidc-app.sh \
#   aksadminkirandanjaya \
#   aks-apple-github-actions \
#   main
#
# Optional custom subject:
# ./scripts/create-github-oidc-app.sh OWNER REPO main "EXACT_GITHUB_OIDC_SUBJECT"

# --------------------------------------------------
# Step 1: Validate input
# --------------------------------------------------

if [[ $# -lt 2 || $# -gt 4 ]]; then
  echo "Usage: $0 <github-owner> <repository-name> [branch] [subject]" >&2
  exit 2
fi

GITHUB_OWNER="$1"
GITHUB_REPO="$2"
BRANCH="${3:-main}"

# Validate values used in the federated credential JSON.
if [[ ! "$GITHUB_OWNER" =~ ^[A-Za-z0-9-]+$ ]]; then
  echo "Invalid GitHub owner name." >&2
  exit 2
fi

if [[ ! "$GITHUB_REPO" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "Invalid GitHub repository name." >&2
  exit 2
fi

if [[ ! "$BRANCH" =~ ^[A-Za-z0-9._/-]+$ ]]; then
  echo "Invalid branch name." >&2
  exit 2
fi

APP_DISPLAY_NAME="gh-aks-apple-${GITHUB_OWNER}-${GITHUB_REPO}"
FIC_NAME="github-actions-${BRANCH}"

# Default GitHub OIDC subject.
# Supply the exact subject as argument 4 if your GitHub
# organization uses an immutable OIDC subject format.
GITHUB_SUBJECT="${4:-repo:${GITHUB_OWNER}/${GITHUB_REPO}:ref:refs/heads/${BRANCH}}"

if [[ ! "$GITHUB_SUBJECT" =~ ^[A-Za-z0-9._:/@-]+$ ]]; then
  echo "Invalid OIDC subject format." >&2
  exit 2
fi

# --------------------------------------------------
# Step 2: Verify Azure CLI authentication
# --------------------------------------------------

echo
echo "Checking Azure CLI authentication..."

if ! az account show >/dev/null 2>&1; then
  az login
fi

SUBSCRIPTION_ID="$(az account show --query id --output tsv)"
TENANT_ID="$(az account show --query tenantId --output tsv)"
SUBSCRIPTION_NAME="$(az account show --query name --output tsv)"

echo
echo "Active Azure context:"
echo "Subscription : ${SUBSCRIPTION_NAME}"
echo "Subscription ID: ${SUBSCRIPTION_ID}"
echo "Tenant ID      : ${TENANT_ID}"

# --------------------------------------------------
# Step 3: Find or create Microsoft Entra application
# --------------------------------------------------

echo
echo "Checking for existing Entra application..."

CLIENT_ID="$(az ad app list \
  --display-name "$APP_DISPLAY_NAME" \
  --query "[?displayName=='${APP_DISPLAY_NAME}'].appId | [0]" \
  --output tsv)"

if [[ -z "$CLIENT_ID" || "$CLIENT_ID" == "None" ]]; then

  echo "Application not found. Creating a new application..."

  CLIENT_ID="$(az ad app create \
    --display-name "$APP_DISPLAY_NAME" \
    --sign-in-audience AzureADMyOrg \
    --query appId \
    --output tsv)"

  echo "Application created."

else
  echo "Existing application found."
  echo "Reusing existing application."
fi

APP_OBJECT_ID="$(az ad app show \
  --id "$CLIENT_ID" \
  --query id \
  --output tsv)"

# --------------------------------------------------
# Step 4: Find or create service principal
# --------------------------------------------------

echo
echo "Checking service principal..."

SP_OBJECT_ID="$(az ad sp show \
  --id "$CLIENT_ID" \
  --query id \
  --output tsv 2>/dev/null || true)"

if [[ -z "$SP_OBJECT_ID" || "$SP_OBJECT_ID" == "None" ]]; then

  echo "Service principal not found. Creating..."

  az ad sp create \
    --id "$CLIENT_ID" \
    --only-show-errors >/dev/null

  SP_OBJECT_ID="$(az ad sp show \
    --id "$CLIENT_ID" \
    --query id \
    --output tsv)"

  echo "Service principal created."

else
  echo "Existing service principal found."
fi

# --------------------------------------------------
# Step 5: Create or update GitHub federated credential
# --------------------------------------------------

echo
echo "Checking GitHub federated identity credential..."

EXISTING_FIC="$(az ad app federated-credential list \
  --id "$APP_OBJECT_ID" \
  --query "[?name=='${FIC_NAME}'].name | [0]" \
  --output tsv)"

FIC_FILE="$(mktemp)"
trap 'rm -f "$FIC_FILE"' EXIT

cat > "$FIC_FILE" <<EOF
{
  "name": "${FIC_NAME}",
  "issuer": "https://token.actions.githubusercontent.com/",
  "subject": "${GITHUB_SUBJECT}",
  "description": "GitHub Actions OIDC trust for ${GITHUB_OWNER}/${GITHUB_REPO} on ${BRANCH}",
  "audiences": [
    "api://AzureADTokenExchange"
  ]
}
EOF

if [[ -n "$EXISTING_FIC" && "$EXISTING_FIC" != "None" ]]; then

  echo "Existing federated credential found."
  echo "Updating federated credential..."

  az ad app federated-credential delete \
    --id "$APP_OBJECT_ID" \
    --federated-credential-id "$FIC_NAME" \
    --only-show-errors

fi

az ad app federated-credential create \
  --id "$APP_OBJECT_ID" \
  --parameters "$FIC_FILE" \
  --only-show-errors >/dev/null

echo "Federated credential configured."

# --------------------------------------------------
# Step 6: Display configuration
# --------------------------------------------------

echo
echo "=================================================="
echo "GitHub OIDC configuration completed"
echo "=================================================="

echo
echo "Microsoft Entra application:"
echo "Application name       : ${APP_DISPLAY_NAME}"
echo "Application client ID  : ${CLIENT_ID}"
echo "Application object ID  : ${APP_OBJECT_ID}"
echo "Service principal ID   : ${SP_OBJECT_ID}"

echo
echo "Azure subscription:"
echo "Tenant ID              : ${TENANT_ID}"
echo "Subscription ID        : ${SUBSCRIPTION_ID}"

echo
echo "GitHub federated credential:"
echo "Credential name        : ${FIC_NAME}"
echo "Issuer                 : https://token.actions.githubusercontent.com/"
echo "Subject                : ${GITHUB_SUBJECT}"
echo "Audience               : api://AzureADTokenExchange"

echo
echo "=================================================="
echo "GitHub repository Actions secrets"
echo "=================================================="

echo "AZURE_CLIENT_ID=${CLIENT_ID}"
echo "AZURE_TENANT_ID=${TENANT_ID}"
echo "AZURE_SUBSCRIPTION_ID=${SUBSCRIPTION_ID}"

echo
echo "=================================================="
echo "Terraform configuration"
echo "=================================================="

echo "github_actions_principal_object_id=${SP_OBJECT_ID}"

echo
echo "No client secret was created."
echo "Azure role assignments are managed separately by Terraform."
echo