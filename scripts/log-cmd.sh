#!/usr/bin/env bash
# Usage : scripts/log-cmd.sh <NN-nom> <commande...>
# Exécute la commande, affiche sa sortie et l'enregistre dans docs/evidence/<NN-nom>.txt
# (1re ligne « $ <commande> »). Les valeurs sensibles sont masquées et les couleurs ANSI retirées.
set -uo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage : $0 <NN-nom> <commande...>" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAME="$1"; shift
OUT="$ROOT/docs/evidence/${NAME}.txt"
mkdir -p "$(dirname "$OUT")"

mask() {
  sed -u -E \
    -e 's/\x1b\[[0-9;]*[A-Za-z]//g' \
    -e 's/(AKIA|ASIA)[A-Z0-9]{16}/\1****************/g' \
    -e 's/("?(SecretAccessKey|SessionToken|secret_access_key|session_token|aws_secret_access_key|aws_session_token|password|Password)"?[[:space:]]*[:=][[:space:]]*"?)[^",[:space:]]{8,}/\1****/g' \
    -e 's/(X-aws-ec2-metadata-token:[[:space:]]*)[^[:space:]"]+/\1****/g'
}

CMD="$*"
{
  echo "\$ $CMD"
  echo "# $(date '+%Y-%m-%d %H:%M:%S %Z') — $(hostname)"
} | tee "$OUT"

bash -o pipefail -c "$CMD" 2>&1 | mask | tee -a "$OUT"
RC=${PIPESTATUS[0]}
echo "# exit code: $RC" | tee -a "$OUT"
exit "$RC"
