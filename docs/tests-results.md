# Résultats des tests obligatoires

Statut au 2026-11-30 (fin de la session autonome). ✅ = réussi avec preuve, ⏳ = prêt à exécuter,
bloqué par l'accès AWS (voir `docs/QUESTIONS.md` Q1).

| # | Test | Procédure | Résultat attendu | Résultat obtenu | Preuve |
|---|---|---|---|---|---|
| 1 | Format | `terraform fmt -check -recursive` | Aucune différence | ✅ Aucune différence | `evidence/05-envs-fmt-init-validate.txt` |
| 2 | Validation | `terraform validate` (6 modules, bootstrap, 3 environnements) | Success | ✅ Success ×10 | `evidence/03-modules-validate.txt`, `04-bootstrap-validate.txt`, `05-envs-fmt-init-validate.txt` |
| 3 | Pipeline | PR → GitHub Actions (fmt, validate, plan) | Pipeline vert, plan lisible | ✅ vert (qualité) ; ⏳ plan réel après configuration des identifiants | `evidence/06-pipeline-run.txt` |
| 4 | Plan | `terraform plan` dev, test, prod | Plan sans erreur | ⏳ | `16-dev-plan.txt`, `33-test-plan.txt`, `33-prod-plan.txt` |
| 5 | Accès Web | `curl` URL de l'ALB | Page disponible (HTTP 200) | ⏳ | `19-target-health.txt`, `20-web-access.txt` |
| 6 | Répartition | 20 requêtes `curl` | ≥ 2 instances, 2 AZ | ⏳ | `21-distribution.txt` |
| 7 | Panne | `aws ec2 terminate-instances` + boucle `curl` | Service toujours disponible, instance remplacée | ⏳ | `22-*`, `23-*`, `24-*` |
| 8 | Auto Scaling | capacité souhaitée 3 puis 2 | 3 puis 2 instances | ⏳ | `25-*`, `26-*`, `27-*` |
| 9 | Sécurité DB | TCP 5432 depuis Internet ; `PubliclyAccessible` ; SG | Timeout ; `false` ; source = SG App seul | ⏳ | `28-*` à `31-*` |
| 10 | Backend | objet d'état, versioning, chiffrement | État présent, versionné, chiffré | ⏳ | `32-backend-state.txt` |
| 11 | Destruction | `terraform destroy` + audit | Ressources supprimées | ⏳ | `40-dev-destroy.txt`, `42-audit-cleanup.txt` |
| 13 | Tests Terraform hors ligne | `terraform test` (fournisseur simulé) : 6 modules + composition dev | Tous réussis | ✅ 24/24 (adressage du sujet, 1 NAT dev / 2 prod, IMDSv2, EBS et RDS chiffrés, RDS privé + secret géré, chaîne SG ALB→App→DB, pas de SSH, Block Public Access, versioning, HTTPS optionnel, refus des valeurs invalides) | `evidence/09-terraform-test.txt` |
| 12 | Contrôles qualité | `git ls-files \| grep -E "tfstate\|\.terraform/\|tfvars$"` ; recherche de clés | Vide | ✅ | `evidence/07-git-hygiene.txt` |
