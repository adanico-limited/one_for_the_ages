#!/usr/bin/env bash
# One-off GCP setup for deploying One for the Ages from GitHub Actions (keyless, Workload Identity Federation).
# Prints every command and changes nothing unless APPLY=1:
#     bash scripts/gcp_setup.sh            # review
#     APPLY=1 bash scripts/gcp_setup.sh    # apply
# Idempotent: safe to re-run. Needs owner/IAM admin on adanico-labs (and on the DB project for step 6).
set -euo pipefail

PROJECT=adanico-labs
PROJECT_NUMBER=534034190670
REGION=us-central1
POOL=github-actions-pool
PROVIDER=github-provider
DEPLOYER="github-deployer@${PROJECT}.iam.gserviceaccount.com"
RUNTIME_SA="cloud-run-sa@${PROJECT}.iam.gserviceaccount.com"
REPO_OFTA="adanico-limited/one_for_the_ages"
REPO_PATHWAY="adanico-limited/pathway"
REPO_PATHWAY_OLD="BigD-Dev/pathway"
DB_PROJECT=tasc-project-oask

run() {
  echo "+ $*"
  if [ "${APPLY:-0}" = "1" ]; then "$@"; fi
}

echo "== 1. APIs"
run gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com \
  iamcredentials.googleapis.com sqladmin.googleapis.com --project "$PROJECT"

echo "== 2. Image registry (the deploy workflow pushes to adanico-repo)"
run gcloud artifacts repositories create adanico-repo --repository-format=docker \
  --location="$REGION" --project "$PROJECT" || true

echo "== 3. Let the GitHub provider trust both repos (it currently trusts only ${REPO_PATHWAY_OLD})"
run gcloud iam workload-identity-pools providers update-oidc "$PROVIDER" \
  --workload-identity-pool="$POOL" --location=global --project "$PROJECT" \
  --attribute-mapping="google.subject=assertion.sub,attribute.actor=assertion.actor,attribute.repository=assertion.repository" \
  --attribute-condition="attribute.repository in ['${REPO_PATHWAY}','${REPO_PATHWAY_OLD}','${REPO_OFTA}']"

echo "== 4. Allow each repo to act as the deployer service account"
for REPO in "$REPO_OFTA" "$REPO_PATHWAY"; do
  run gcloud iam service-accounts add-iam-policy-binding "$DEPLOYER" --project "$PROJECT" \
    --role=roles/iam.workloadIdentityUser \
    --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/attribute.repository/${REPO}"
done

echo "== 5. What the deployer may do (build, push, deploy, act as the runtime account)"
for ROLE in roles/run.admin roles/cloudbuild.builds.editor roles/artifactregistry.writer \
            roles/storage.admin roles/serviceusage.serviceUsageConsumer; do
  run gcloud projects add-iam-policy-binding "$PROJECT" \
    --member="serviceAccount:${DEPLOYER}" --role="$ROLE" --condition=None
done
run gcloud iam service-accounts add-iam-policy-binding "$RUNTIME_SA" --project "$PROJECT" \
  --member="serviceAccount:${DEPLOYER}" --role=roles/iam.serviceAccountUser

echo "== 6. Runtime account may connect to Cloud SQL (OFTA's data currently lives in the tasc instance)"
echo "   Prefer moving OFTA to its own database in ${PROJECT}; until then this gives the API access to the tasc project's Cloud SQL."
run gcloud projects add-iam-policy-binding "$DB_PROJECT" \
  --member="serviceAccount:${RUNTIME_SA}" --role=roles/cloudsql.client --condition=None

cat <<'EOF'

== 7. GitHub secrets to set on adanico-limited/one_for_the_ages (values come from you; none are in this repo)
   DB_CONNECTION_NAME        project:region:instance of the Cloud SQL database
   OFTA_DB_NAME  OFTA_DB_USERNAME  OFTA_DB_PASSWORD
   FIREBASE_PROJECT_ID  FIREBASE_API_KEY  FIREBASE_AUTH_DOMAIN  FIREBASE_MESSAGING_SENDER_ID  FIREBASE_APP_ID
   DOCS_USER  DOCS_PASS         protect /docs (unset = docs disabled)
   ADMIN_API_KEY                admin endpoints
   Set each with:  gh secret set NAME -R adanico-limited/one_for_the_ages
EOF
