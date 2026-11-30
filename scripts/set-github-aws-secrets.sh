#!/usr/bin/env bash
# Transmet au dépôt GitHub la configuration AWS du pipeline, sans jamais afficher de secret.
#
# - Compte standard (OIDC) : variables AWS_PLAN_ROLE_ARN / AWS_APPLY_ROLE_ARN (sorties du bootstrap).
# - AWS Academy : identifiants TEMPORAIRES de la session courante -> secrets chiffrés GitHub
#   (à relancer à chaque nouvelle session du lab, ils expirent après ~4 h).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.local/bin:$PATH"
REGION="${AWS_REGION:-us-east-1}"
REPO="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"

gh variable set AWS_REGION --repo "$REPO" --body "$REGION"
gh variable set TF_STATE_BUCKET --repo "$REPO" --body "$(terraform -chdir=bootstrap output -raw state_bucket_name)"

PLAN_ROLE="$(terraform -chdir=bootstrap output -raw github_plan_role_arn 2>/dev/null || true)"
if [[ -n "$PLAN_ROLE" && "$PLAN_ROLE" != "null" ]]; then
  gh variable set AWS_PLAN_ROLE_ARN --repo "$REPO" --body "$PLAN_ROLE"
  gh variable set AWS_APPLY_ROLE_ARN --repo "$REPO" --body "$(terraform -chdir=bootstrap output -raw github_apply_role_arn)"
  echo "Mode OIDC configuré (aucun secret stocké)."
else
  if [[ -n "${INSTANCE_PROFILE_NAME:-}" ]]; then
    gh variable set INSTANCE_PROFILE_NAME --repo "$REPO" --body "$INSTANCE_PROFILE_NAME"
    gh variable set S3_BUCKET_CREATION_METHOD --repo "$REPO" --body "cli"
  fi
  # Exporte les identifiants de la session courante sans les afficher.
  eval "$(aws configure export-credentials --format env)"
  printf '%s' "$AWS_ACCESS_KEY_ID" | gh secret set AWS_ACCESS_KEY_ID --repo "$REPO"
  printf '%s' "$AWS_SECRET_ACCESS_KEY" | gh secret set AWS_SECRET_ACCESS_KEY --repo "$REPO"
  printf '%s' "${AWS_SESSION_TOKEN:-}" | gh secret set AWS_SESSION_TOKEN --repo "$REPO"
  echo "Identifiants temporaires enregistrés dans les secrets GitHub (expiration avec la session du lab)."
fi
gh variable list --repo "$REPO"
