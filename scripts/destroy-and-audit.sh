#!/usr/bin/env bash
# Détruit dev (et test s'il a un état non vide) puis audite le compte.
# prod n'est jamais détruit par ce script (il n'est jamais appliqué).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.local/bin:$PATH"
export AWS_REGION="${AWS_REGION:-us-east-1}" AWS_DEFAULT_REGION="${AWS_REGION:-us-east-1}"
export TF_VAR_aws_region="$AWS_REGION"
if [[ -n "${INSTANCE_PROFILE_NAME:-}" ]]; then
  export TF_VAR_existing_instance_profile_name="$INSTANCE_PROFILE_NAME" TF_VAR_s3_bucket_creation_method=cli
fi
LOG="$ROOT/scripts/log-cmd.sh"
B="$(terraform -chdir=bootstrap output -raw state_bucket_name)"

for e in dev test; do
  terraform -chdir="environments/$e" init -input=false -reconfigure \
    -backend-config="bucket=$B" -backend-config="region=$AWS_REGION" >/dev/null
  if [[ -z "$(terraform -chdir="environments/$e" state list 2>/dev/null)" ]]; then
    echo "$e : aucun état, rien à détruire."
    continue
  fi
  $LOG "40-$e-destroy" "terraform -chdir=environments/$e destroy -auto-approve -input=false -no-color"
  $LOG "41-$e-state-empty" "echo \"Ressources restantes dans l'état $e : \$(terraform -chdir=environments/$e state list | wc -l)\""
done

$LOG 42-audit-cleanup "scripts/audit-cleanup.sh"
