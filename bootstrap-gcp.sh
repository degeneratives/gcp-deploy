#!/usr/bin/env bash
# One-time setup: let GitHub Actions in one GitHub organization deploy to one Google Cloud project, with no stored keys.
# Run in Cloud Shell as a project owner:  ./bootstrap-gcp.sh PROJECT_ID GITHUB_ORG
# Creates:
#   - a Workload Identity pool "github" that trusts GitHub's OIDC tokens only from GITHUB_ORG repos on refs/heads/main
#   - a service account gh-deployer with Owner on the project (needed so a first deploy can create databases, secrets, IAM)
#   - Google sign-in (IAP) access to every app in the project for your own Google Workspace domain
# Safe to re-run.
set -euo pipefail
PROJECT="${1:?Usage: ./bootstrap-gcp.sh PROJECT_ID GITHUB_ORG}"
ORG="${2:?Usage: ./bootstrap-gcp.sh PROJECT_ID GITHUB_ORG}"
SA="gh-deployer@${PROJECT}.iam.gserviceaccount.com"
gc() { gcloud --project "$PROJECT" --quiet "$@"; }
NUM=$(gc projects describe "$PROJECT" --format='value(projectNumber)')

echo "== APIs"
gc services enable iam.googleapis.com iamcredentials.googleapis.com sts.googleapis.com cloudresourcemanager.googleapis.com serviceusage.googleapis.com iap.googleapis.com

echo "== Trust GitHub Actions from $ORG (main branch only)"
gc iam workload-identity-pools describe github --location=global >/dev/null 2>&1 || \
  gc iam workload-identity-pools create github --location=global --display-name="GitHub Actions"
COND="assertion.repository_owner == '${ORG}' && assertion.ref == 'refs/heads/main'"
MAP="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.repository_owner=assertion.repository_owner,attribute.ref=assertion.ref"
if gc iam workload-identity-pools providers describe github --location=global --workload-identity-pool=github >/dev/null 2>&1; then
  gc iam workload-identity-pools providers update-oidc github --location=global --workload-identity-pool=github --attribute-mapping="$MAP" --attribute-condition="$COND"
else
  gc iam workload-identity-pools providers create-oidc github --location=global --workload-identity-pool=github \
    --issuer-uri=https://token.actions.githubusercontent.com --attribute-mapping="$MAP" --attribute-condition="$COND"
fi

echo "== Deployer service account"
gc iam service-accounts describe "$SA" >/dev/null 2>&1 || gc iam service-accounts create gh-deployer --display-name="GitHub Actions deployer"
gc projects add-iam-policy-binding "$PROJECT" --member="serviceAccount:$SA" --role=roles/owner --condition=None >/dev/null
gc iam service-accounts add-iam-policy-binding "$SA" --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/${NUM}/locations/global/workloadIdentityPools/github/attribute.repository_owner/${ORG}" >/dev/null

echo "== Google sign-in access to apps in this project"
ACCOUNT=$(gcloud config get-value account 2>/dev/null); DOMAIN="${ACCOUNT#*@}"
case "$DOMAIN" in gmail.com|googlemail.com|"") MEMBER="user:$ACCOUNT" ;; *) MEMBER="domain:$DOMAIN" ;; esac
gc projects add-iam-policy-binding "$PROJECT" --member="$MEMBER" --role=roles/iap.httpsResourceAccessor --condition=None >/dev/null
echo "Allowed through Google sign-in on every app: $MEMBER"

echo
echo "Done. Workflows in $ORG use:"
echo "  project:          $PROJECT"
echo "  wif_provider:     projects/${NUM}/locations/global/workloadIdentityPools/github/providers/github"
echo "  service_account:  $SA"
