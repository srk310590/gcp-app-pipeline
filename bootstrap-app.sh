#!/usr/bin/env bash
set -euo pipefail

PROJECT_ID="projects-2027"
REGION="us-central1"
CLUSTER_NAME="projects-gke-dev"
APP_GITHUB_REPO="srk310590/gcp-app-pipeline"
SA_NAME="sa-app-ci"
SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud config set project "$PROJECT_ID"
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)")

# 1. Create least-privilege CI service account for Helm deploys (if it doesn't exist)
if ! gcloud iam service-accounts describe "$SA_EMAIL" >/dev/null 2>&1; then
  gcloud iam service-accounts create "$SA_NAME" \
    --display-name="App Helm CI Service Account"
  sleep 10
fi

gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:$SA_EMAIL" \
  --role="roles/container.developer"

# 2. Add a dedicated OIDC provider in the existing pool locked to the app repo
gcloud iam workload-identity-pools providers create-oidc github-app-provider \
  --location="global" \
  --workload-identity-pool="github-pool" \
  --display-name="GitHub App Repo Provider" \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository" \
  --attribute-condition="assertion.repository=='${APP_GITHUB_REPO}'"

# 3. Allow ONLY the app repo to impersonate sa-app-ci
gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-pool/attribute.repository/${APP_GITHUB_REPO}"

echo ""
echo "=== Paste these into gcp-app-pipeline GitHub Actions Variables ==="
echo "GCP_PROJECT_ID   = $PROJECT_ID"
echo "GCP_REGION       = $REGION"
echo "GKE_CLUSTER_NAME = $CLUSTER_NAME"
echo "GCP_SA_EMAIL     = $SA_EMAIL"
echo "WIF_PROVIDER     = projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-pool/providers/github-app-provider"