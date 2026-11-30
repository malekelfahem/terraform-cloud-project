#!/usr/bin/env bash
# Crée ou supprime un bucket S3 avec l'AWS CLI, pour les comptes où la ressource Terraform
# aws_s3_bucket est inutilisable : AWS Academy Learner Lab, dont la SCP refuse
# s3:GetBucketObjectLockConfiguration, lu systématiquement par le fournisseur AWS après création.
#
# Usage : s3-bucket.sh create <bucket> <region>          (tags : variable d'env TAGS, JSON TagSet)
#         s3-bucket.sh delete <bucket> <region> <force>  (force=true : vide toutes les versions)
set -euo pipefail
action="$1"; bucket="$2"; region="$3"

exists() { aws s3api head-bucket --bucket "$bucket" --region "$region" >/dev/null 2>&1; }

case "$action" in
  create)
    if exists; then
      echo "Bucket $bucket déjà présent : réutilisé."
    elif [[ "$region" == "us-east-1" ]]; then
      aws s3api create-bucket --bucket "$bucket" --region "$region" >/dev/null
    else
      aws s3api create-bucket --bucket "$bucket" --region "$region" \
        --create-bucket-configuration "LocationConstraint=$region" >/dev/null
    fi
    aws s3api wait bucket-exists --bucket "$bucket" --region "$region"
    if [[ -n "${TAGS:-}" ]]; then
      aws s3api put-bucket-tagging --bucket "$bucket" --region "$region" --tagging "$TAGS"
    fi
    echo "Bucket $bucket prêt."
    ;;
  delete)
    force="${4:-false}"
    if ! exists; then echo "Bucket $bucket absent."; exit 0; fi
    if [[ "$force" == "true" ]]; then
      while :; do
        objs="$(aws s3api list-object-versions --bucket "$bucket" --region "$region" --max-items 500 \
          --query '[Versions,DeleteMarkers][].{Key:Key,VersionId:VersionId}' --output json)"
        n="$(jq 'if type == "array" then length else 0 end' <<<"$objs")"
        [[ "$n" -eq 0 ]] && break
        aws s3api delete-objects --bucket "$bucket" --region "$region" \
          --delete "$(jq -c '{Objects: ., Quiet: true}' <<<"$objs")" >/dev/null
        echo "$n version(s) supprimée(s)."
      done
    fi
    aws s3api delete-bucket --bucket "$bucket" --region "$region"
    echo "Bucket $bucket supprimé."
    ;;
  *)
    echo "Action inconnue : $action" >&2; exit 2 ;;
esac
