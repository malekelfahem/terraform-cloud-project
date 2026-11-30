#!/usr/bin/env bash
# Active les protections GitHub (nécessite un dépôt public ou un plan GitHub Pro/Team/Education) :
# reviewers obligatoires sur les environnements test/prod, prod limité à main, protection de main.
set -euo pipefail
REPO="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
ME="$(gh api user -q .id)"

gh api -X PUT "repos/$REPO/environments/dev" -q '"dev : " + .name'
echo "{\"reviewers\":[{\"type\":\"User\",\"id\":$ME}],\"prevent_self_review\":false,\"deployment_branch_policy\":null}" \
  | gh api -X PUT "repos/$REPO/environments/test" --input - -q '"test : règles=" + (.protection_rules|length|tostring)'
echo "{\"reviewers\":[{\"type\":\"User\",\"id\":$ME}],\"prevent_self_review\":false,\"deployment_branch_policy\":{\"protected_branches\":true,\"custom_branch_policies\":false}}" \
  | gh api -X PUT "repos/$REPO/environments/prod" --input - -q '"prod : règles=" + (.protection_rules|length|tostring)'

cat <<'JSON' | gh api -X PUT "repos/$REPO/branches/main/protection" --input - -q '"main protégée : " + .url'
{
  "required_status_checks": { "strict": true, "contexts": ["Qualité : fmt, validate, test, secrets", "Plan (dev)", "Plan (test)", "Plan (prod)"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
JSON
