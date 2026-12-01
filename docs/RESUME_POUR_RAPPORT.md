# Résumé pour le rapport

Projet : « Terraform et CI/CD — Conception et déploiement automatisé d'une plateforme Cloud complète ».
Dépôt : https://github.com/malekelfahem/terraform-cloud-project (public) · Cloud : AWS (AWS Academy
Learner Lab, compte 316951987069, us-east-1) · CI/CD : GitHub Actions · Travail individuel, Git en
branches `feature/*`, `fix/*`, `docs/*` fusionnées par Pull Request.

> **État final (1er décembre 2026)** : toutes les phases 0 à 9 sont terminées.
> - dev a été déployé (49 ressources) et a passé tous les tests obligatoires.
> - Plans réels dev, test et prod dans le pipeline. prod n'a jamais été appliqué.
> - dev a été détruit puis audité.
> - Il reste à prendre les captures console (`CAPTURES_A_FAIRE.md`).

## Phase 0 — Prérequis

- Terraform 1.17.2 et AWS CLI 2.42.7 installés sans droits root dans `~/.local/bin`. `gh` 2.46, `jq` 1.8.1 et `git` 2.53 étaient déjà présents (`evidence/01-versions.txt`).
- Identité AWS : rôle `voclabs` du Learner Lab, compte 316951987069, us-east-1 (`evidence/10-aws-identity.txt`). Identifiants temporaires (4 h), écrits dans `~/.aws/credentials` par l'étudiant.
- Alerte budget à 10 $ : impossible dans le Learner Lab, qui n'autorise pas AWS Budgets et impose son propre plafond de crédits. La commande pour un compte standard est dans `costs.md`.

## Phase 1 — Dépôt

- Arborescence exigée par le sujet, `.gitignore` strict (états, `.terraform/`, `*.tfvars` sauf `.example`, `tfplan`, `plan.txt`), licence MIT, README.
- Travail en branches fusionnées par **PR #1 à #9**, avec des commits en Conventional Commits.
  `main` est protégée : 4 checks obligatoires (qualité, plan dev, plan test, plan prod).
- Les preuves sont produites par `scripts/log-cmd.sh`, qui affiche et enregistre la sortie en masquant les clés.

## Phase 2 — Bootstrap (backend + identité du pipeline)

- Bucket `cloud5-tfstate-316951987069-us-east-1` : versioning, SSE-KMS + Bucket Key, Block Public Access, ACL désactivées, TLS obligatoire, **policy qui refuse tout principal non autorisé**, `prevent_destroy`, expiration des anciennes versions (`evidence/11-*` à `13-*`).
- Code OIDC GitHub prêt pour un compte standard : rôle **plan** en lecture seule et rôle **apply** limité à un GitHub Environment. Il est désactivé dans AWS Academy, où la création IAM est interdite.
- Adaptations AWS Academy :
  - l'ARN de l'administrateur est déduit de l'identité STS, car `iam:GetRole` est interdit (P15) ;
  - le bucket est créé par l'AWS CLI (`bucket_creation_method = "cli"`), car une SCP interdit la lecture Object Lock utilisée par `aws_s3_bucket` (P16) ;
  - toute la sécurité du bucket reste écrite en Terraform.

## Phase 3 — Modules

| Module | Contenu |
|---|---|
| network | VPC, 6 sous-réseaux par `for_each` sur les AZ, IGW, NAT (1 ou 1 par AZ), tables de routage (DB sans Internet) |
| security | SG ALB → App → DB par référence de SG, règles unitaires, pas de SSH ; rôle d'instance SSM + S3 limité, ou profil existant (`LabInstanceProfile`) |
| load-balancer | ALB public, `drop_invalid_header_fields`, Target Group + health check, listener 80 (443 + redirection si certificat), access logs S3 |
| compute | Launch Template AL2023, IMDSv2 obligatoire, EBS gp3 chiffré, `user_data` nginx (hostname, instance-id, AZ), ASG multi-AZ avec health check ELB, instance refresh, target tracking CPU 50 % |
| database | RDS PostgreSQL 16 db.t3.micro, subnet group privé, `publicly_accessible = false`, chiffré, `rds.force_ssl`, **mot de passe géré par Secrets Manager** |
| storage | S3 versionné, SSE, Block Public Access, cycle de vie, policy TLS + logs ALB ; création par Terraform ou par la CLI |

- Chaque module contient `main.tf`, `variables.tf` (variables typées, décrites et validées), `outputs.tf`, `versions.tf` et `README.md`.
- **26 tests `terraform test`** avec un fournisseur AWS simulé, exécutés sans aucun identifiant (`evidence/09-terraform-test.txt`).

## Phase 4 — Environnements

- `environments/{dev,test,prod}` utilisent les mêmes modules et ne diffèrent que par les variables :
  - dev : minimal, 1 NAT, RDS Single-AZ ;
  - test : proche de prod ;
  - prod : 2 NAT, RDS Multi-AZ, 7 jours de sauvegarde, snapshot final, protections de suppression.
- Backend S3 partiel (`key = <env>/terraform.tfstate`, `encrypt`, `use_lockfile`), un état par environnement.
- Plans réels : dev 49 ressources à ajouter, test 49, prod 51 (`evidence/16-dev-plan.txt`, `33-test-plan.txt`, `33-prod-plan.txt`).

## Phase 5 — Déploiement dev et tests obligatoires

Détail : `tests-results.md`.

| Test | Résultat |
|---|---|
| Apply | `Apply complete! Resources: 49 added` (≈ 10 min) |
| Accès Web | HTTP 200 via l'ALB ; la page affiche l'instance et l'AZ |
| Répartition | 20 requêtes : 11 vers us-east-1b, 9 vers us-east-1a |
| Panne | instance terminée, 38/40 réponses 200 (2 erreurs pendant la détection, P18), remplacement automatique *healthy* |
| Auto Scaling | 3 puis 2 instances, **110/110** réponses 200 pendant le scaling |
| Sécurité DB | IP privée, timeout TCP 5432 depuis Internet, `PubliclyAccessible=false`, chiffrée, secret géré, 5432 accepté seulement depuis le SG App, aucun port 22 |
| Backend | état versionné (6 versions), SSE-KMS, Block Public Access |
| Dérive | après correction de `rds.force_ssl` (P17), le plan dev indique *No changes* |

## Phase 6 — CI/CD

- `.github/workflows/terraform.yml` se déclenche sur PR, sur push vers `main` et manuellement (environnement + plan ou apply).
- Job qualité : `fmt -check -recursive`, `validate` des 10 racines, `terraform test`, détection de secrets et d'états.
- Job plan en matrice dev/test/prod : `plan -out=tfplan`, `show -no-color > plan.txt`, artefact, commentaire de PR et résumé.
- Job apply manuel dans un GitHub Environment ; **prod n'est autorisé que depuis `main`**.
- **Run réel (PR #8, run 46534088882)** : 4 jobs verts, plans dev *No changes*, test 49, prod 51, publiés dans la PR (`evidence/35-pipeline-real-plan.txt`).
- **Validation manuelle** : un apply manuel sur test reste en attente d'un relecteur (`evidence/36-apply-approval-gate.txt`), puis il est annulé sans approbation.
- Les identifiants temporaires sont supprimés de GitHub à la fin (`evidence/37-github-cleanup.txt`).

## Phase 7 — Documentation

- README en 11 sections, plus `architecture.md` (Mermaid), `security.md`, `costs.md` et `tests-results.md`.
- `PROBLEMES.md` (P1 à P20), `DECISIONS.md` (D1 à D23), `QUESTIONS.md`, `CAPTURES_A_FAIRE.md` et `COMMANDES.md`.

## Phase 8 — Destruction et audit

- `scripts/destroy-and-audit.sh` détruit dev (`evidence/40-dev-destroy.txt`), vérifie que l'état est vide (`41-dev-state-empty.txt`), puis audite le compte (`42-audit-cleanup.txt`) : NAT, EIP, ALB, EC2, ASG, RDS, snapshots, volumes, VPC, secrets `rds!` et buckets `Project=cloud5`.
- test et prod n'ont jamais été appliqués et n'ont donc aucun état.
- Seul le bucket d'état est conservé (< 0,01 $/mois, D17) : il garde l'historique versionné des états.
- Résultat : `Destroy complete! Resources: 49 destroyed.` le 01/12/2026 à 10:43, et l'audit conclut « aucune ressource facturable restante ».
- La session du lab avait expiré avant la destruction (P20) ; celle-ci a donc été faite à la session suivante.

## Décisions marquantes (détail : `DECISIONS.md`)

- Terraform ≥ 1.10 pour `use_lockfile`.
- Région us-east-1, imposée par AWS Academy.
- Backend partiel.
- DB sans route Internet.
- HTTP seul, faute de certificat.
- Double mode d'authentification CI : OIDC, ou secrets temporaires.
- Mode de création S3 « cli » pour AWS Academy.
- Dépôt public, pour les reviewers et la protection de `main`.
- `prod` en plan seulement.

## Problèmes et solutions (détail : `PROBLEMES.md`)

- Installation sans sudo.
- Restrictions AWS Academy : IAM, SCP S3, OIDC, Budgets.
- Lenteur des `init`.
- AMI sensible.
- Ordre ALB/policy S3.
- Descriptions SG non ASCII.
- Tests hors ligne (mocks).
- Reviewers indisponibles en dépôt privé gratuit.
- Actions Node 20 dépréciées.
- Dérive `rds.force_ssl`.
- Erreurs transitoires pendant la panne.
- Expiration de la session avant la destruction.

## Preuves (`docs/evidence/`)

| Fichiers | Contenu |
|---|---|
| `01` → `09` | Versions, structure du dépôt, `validate`, `fmt`, pipeline qualité, hygiène Git, 26 tests hors ligne |
| `10` → `13` | Identité AWS, bootstrap (init, apply, outputs) |
| `14` → `18` | dev : init, fmt/validate, plan, apply, outputs |
| `19` → `21` | Cibles saines, accès web, répartition |
| `22` → `24` | Test de panne (arrêt, continuité, remplacement) |
| `25` → `27b` | Auto Scaling 3 puis 2, continuité pendant le scaling |
| `28` → `31` | Sécurité de la base et des Security Groups |
| `32` | Backend : état versionné et chiffré |
| `33` → `34` | Plans test et prod, plan dev sans dérive |
| `35` → `37` | Pipeline avec plan réel, validation manuelle, nettoyage GitHub |
| `39` → `42` | Nouvelle session, destroy dev, état vide, audit |
| `50` → `51` | Vérification finale (fmt, validate, fichiers interdits, clés), historique Git et Pull Requests |
