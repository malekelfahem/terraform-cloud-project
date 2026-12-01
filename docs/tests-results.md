# Résultats des tests obligatoires

Exécutés le 30 novembre et le 1er décembre 2026 sur un compte AWS Academy Learner Lab (us-east-1), environnement **dev**.
Chaque preuve est une sortie brute de terminal horodatée, générée par `scripts/log-cmd.sh` dans `docs/evidence/`.

| # | Test | Procédure | Résultat attendu | Résultat obtenu | Preuve |
|---|---|---|---|---|---|
| 1 | Format | `terraform fmt -check -recursive` | Aucune différence | ✅ Aucune différence | `05-envs-fmt-init-validate.txt`, `15-fmt-validate.txt` |
| 2 | Validation | `terraform validate` (6 modules, bootstrap, 3 environnements) | Success | ✅ Success ×10 | `03-modules-validate.txt`, `04-bootstrap-validate.txt`, `05-envs-fmt-init-validate.txt` |
| 3 | Pipeline | PR → GitHub Actions : qualité, puis plan dev/test/prod | Pipeline vert, plan lisible | ✅ 4 jobs verts (PR #8, run 46534088882). Résumés publiés en commentaire de PR : dev *No changes*, test 49 à ajouter, prod 51 à ajouter | `06-pipeline-run.txt`, `35-pipeline-real-plan.txt` |
| 3b | Validation manuelle | `workflow_dispatch` apply sur `test` | Bloqué en attente d'un relecteur | ✅ Run 46534540626 *waiting* (relecteur requis : malekelfahem), puis annulé sans approbation | `36-apply-approval-gate.txt`, `37-github-cleanup.txt` |
| 4 | Plan | `terraform plan` dev, test, prod | Plan sans erreur | ✅ dev 49 à ajouter ; test 49 ; prod 51 (2 NAT, RDS Multi-AZ). Après apply : dev *No changes*, donc aucune dérive | `16-dev-plan.txt`, `33-test-plan.txt`, `33-prod-plan.txt`, `34-dev-plan-no-drift.txt` |
| 5 | Déploiement | `terraform apply` dev | Infrastructure créée | ✅ `Apply complete! Resources: 49 added` | `17-dev-apply.txt`, `18-dev-output.txt` |
| 6 | Accès Web | `curl -i` sur l'URL de l'ALB | HTTP 200 | ✅ `HTTP/1.1 200 OK`, la page affiche l'ID d'instance et l'AZ ; 2 cibles *healthy* | `19-target-health.txt`, `20-web-access.txt` |
| 7 | Répartition | 20 requêtes `curl` | ≥ 2 instances dans 2 AZ | ✅ 11 réponses de i-07c0… (us-east-1b), 9 de i-09a6… (us-east-1a) | `21-distribution.txt` |
| 8 | Panne | `aws ec2 terminate-instances` sur une instance, boucle `curl` de 2 min | Service disponible, instance remplacée | ✅ 38/40 réponses 200. Les 2 erreurs (1×502, 1×timeout) tombent pendant les ~10 s nécessaires à l'ALB pour détecter la panne (voir P18). L'ASG a lancé i-0dbc… dans la même AZ, *healthy* | `22-failover-terminate.txt`, `23-failover-continuity.txt`, `24-failover-replaced.txt` |
| 9 | Auto Scaling | capacité souhaitée 3, puis 2 | 3 puis 2 instances | ✅ 3 cibles *healthy*, puis 2 *InService*. Pendant tout le scaling : **110/110** réponses 200, servies par 3 instances distinctes | `25-scaling-up.txt`, `26-scaling-3-healthy.txt`, `27-scaling-down.txt`, `27b-scaling-continuity.txt` |
| 10 | Sécurité DB | TCP 5432 depuis Internet ; configuration RDS ; règles SG | Timeout ; non publique ; source = SG App seul | ✅ Le DNS résout vers une IP privée (10.20.21.133) et la connexion TCP échoue par timeout. `PubliclyAccessible=false`, `StorageEncrypted=true`, secret géré par AWS *active*. SG DB : entrée 5432 depuis le SG App uniquement. Aucune règle port 22 | `28-db-from-internet.txt`, `29-db-config.txt`, `30-db-security-group.txt`, `31-app-security-group.txt` |
| 11 | Backend | objet d'état, versioning, chiffrement, verrou | État présent, versionné, chiffré | ✅ `dev/terraform.tfstate` présent avec 6 versions. SSE-KMS (`aws:kms`), SSE-C bloqué, Block Public Access ×4. Verrou natif S3 (`use_lockfile`) | `32-backend-state.txt` |
| 12 | Destruction | `terraform destroy` + audit | Aucune ressource facturable restante | ✅ `Destroy complete! Resources: 49 destroyed.` en ≈ 2 min, le 01/12 à 10:43. État dev vide (0 ressource). L'audit ne trouve aucune NAT, EIP, ALB, instance, ASG, RDS, snapshot, volume, VPC, secret ni bucket applicatif ; seul le bucket d'état est conservé | `40-dev-destroy.txt`, `41-dev-state-empty.txt`, `42-audit-cleanup.txt` |
| 13 | Tests Terraform hors ligne | `terraform test` avec fournisseur simulé : 6 modules + composition dev | Tous réussis | ✅ 26/26. Couvre : adressage du sujet, 1 NAT en dev et 2 en prod, IMDSv2, EBS et RDS chiffrés, RDS privé avec secret géré, chaîne SG ALB→App→DB, pas de SSH, Block Public Access, versioning, HTTPS optionnel, mode de création S3 « cli », refus des valeurs invalides | `09-terraform-test.txt` |
| 14 | Contrôles qualité | `git ls-files \| grep -E "tfstate\|\.terraform/\|tfvars$"` ; recherche de clés | Vide | ✅ Rien de versionné, aucune clé | `07-git-hygiene.txt`, `50-final-checks.txt` |

## Écarts et limites

- **Learner Lab** : la création de rôles IAM et de fournisseurs OIDC est interdite. Les instances utilisent donc `LabInstanceProfile`, et le pipeline s'authentifie avec des identifiants temporaires stockés comme secrets GitHub, supprimés en fin de projet. Le code OIDC (`bootstrap/github-oidc.tf`) est prêt pour un compte standard (D4, D11).
- **SCP Academy** : `s3:GetBucketObjectLockConfiguration` est refusé, ce qui fait échouer `aws_s3_bucket`. Les buckets sont donc créés par l'AWS CLI (`bucket_creation_method = "cli"`). Toute la configuration de sécurité reste gérée par Terraform (P16, D20).
- **Panne** : 2 requêtes sur 40 échouent pendant la fenêtre de détection des health checks. C'est le comportement attendu avec `interval = 15 s` et `unhealthy_threshold = 2` (P18).
