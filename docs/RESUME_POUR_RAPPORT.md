# Résumé pour le rapport

Projet : « Terraform et CI/CD — Conception et déploiement automatisé d'une plateforme Cloud complète ».
Dépôt : https://github.com/malekelfahem/terraform-cloud-project (privé) · Cloud : AWS (AWS Academy
Learner Lab, us-east-1) · CI/CD : GitHub Actions · Travail individuel, Git en branches `feature/*` + PR.

> État au 2026-11-30 : code, pipeline et documentation **terminés et validés** ; le déploiement réel
> (phase 5) et la destruction (phase 8) attendent l'accès AWS (`docs/QUESTIONS.md`, Q1). Les scripts
> qui les exécutent et produisent les preuves sont prêts (`scripts/run-dev-demo.sh`,
> `scripts/destroy-and-audit.sh`). Mettre à jour ce fichier et `tests-results.md` après leur exécution.

## Phase 0 — Prérequis

- Terraform 1.17.2 et AWS CLI 2.42.7 installés sans droits root dans `~/.local/bin` (sudo
  interactif indisponible) ; `gh` 2.46, `jq` 1.8.1, `git` 2.53 présents. Preuve : `evidence/01-versions.txt`.
- Identité AWS : non disponible (compte AWS Academy derrière la connexion Canvas) → blocage Q1.
- Alerte budget : impossible dans le Learner Lab (AWS Budgets non autorisé ; plafond de crédits du lab) ; commande fournie pour un compte standard (`docs/costs.md`).

## Phase 1 — Dépôt

- Arborescence exigée par le sujet, `.gitignore` strict (états, `.terraform/`, `*.tfvars` sauf
  `.example`, `tfplan`, `plan.txt`, `backend.hcl`), licence MIT, README.
- Dépôt GitHub privé créé avec `gh repo create` ; travail en branches `feature/modules`,
  `feature/bootstrap`, `feature/environments`, `feature/cicd`, `feature/docs`, `feature/tests-hardening`, `chore/final-checks`, fusionnées par Pull Requests
  (#1 à #7), commits atomiques en Conventional Commits.
- Script de preuves `scripts/log-cmd.sh` (sortie affichée + enregistrée, secrets masqués).

## Phase 2 — Bootstrap (backend + identité du pipeline)

- `bootstrap/` : bucket `cloud5-tfstate-<compte>-<région>` (versioning, SSE-KMS + Bucket Key, Block
  Public Access, ACL désactivées, TLS obligatoire, **policy refusant tout principal non autorisé**,
  `prevent_destroy`, expiration des anciennes versions).
- Fournisseur OIDC GitHub + rôle **plan** (lecture seule + état) et rôle **apply** (assumable seulement
  depuis un GitHub Environment, droits limités à la région, aux ressources `cloud5-*`, `PassRole` vers EC2).
- `enable_github_oidc = false` pour AWS Academy (création IAM interdite). Validé : `evidence/04-bootstrap-validate.txt`.

## Phase 3 — Modules

| Module | Contenu |
|---|---|
| network | VPC, 6 sous-réseaux par `for_each` sur les AZ, IGW, NAT (1 ou 1/AZ), tables de routage (DB sans Internet) |
| security | SG ALB → App → DB par référence de SG, règles unitaires, pas de SSH ; rôle d'instance SSM + S3 limité (ou profil existant) |
| load-balancer | ALB public, `drop_invalid_header_fields`, Target Group + health check, listener 80 (443 + redirection si certificat), access logs S3 |
| compute | Launch Template AL2023 (SSM), IMDSv2 obligatoire, EBS gp3 chiffré, `user_data` nginx (hostname, **instance-id**, AZ via IMDSv2), ASG multi-AZ health check ELB, instance refresh, target tracking CPU 50 % |
| database | RDS PostgreSQL 16 db.t3.micro, subnet group privé, `publicly_accessible = false`, chiffré, `rds.force_ssl`, **mot de passe géré par Secrets Manager** |
| storage | S3 versionné, SSE, Block Public Access, cycle de vie (logs → IA 30 j, expiration 90 j), policy TLS + logs ALB |

Chaque module : `main.tf`, `variables.tf` (typées, décrites, validées), `outputs.tf`, `versions.tf`,
`README.md`. `terraform validate` OK ×6 : `evidence/03-modules-validate.txt`.
- **24 tests `terraform test`** avec fournisseur AWS simulé (unitaires par module + intégration dev) : `evidence/09-terraform-test.txt`.
- Revue avant apply : descriptions SG en ASCII (refusées sinon par l'API EC2), policy du bucket d'état non verrouillante (`evidence/08-revalidate-after-review.txt`).

## Phase 4 — Environnements

- `environments/{dev,test,prod}` : mêmes modules, différences par variables (dev minimal ; test proche
  de prod ; prod : 2 NAT, RDS Multi-AZ, 7 j de sauvegarde, snapshot final, protections de suppression).
- Backend S3 partiel (`key = <env>/terraform.tfstate`, `encrypt`, `use_lockfile`) ; bucket/région à l'init.
- `fmt -check` sans différence, `init` et `validate` OK pour les trois : `evidence/05-envs-fmt-init-validate.txt`.
- `plan` réel : en attente des identifiants (étape `plans` du script de démonstration).

## Phase 5 — Déploiement dev et tests

Prêt, en attente d'AWS : `scripts/run-dev-demo.sh` enchaîne bootstrap, init, plan, apply, outputs,
accès web, répartition (20 requêtes), panne (terminate + 40 requêtes + remplacement), auto scaling
(3 puis 2), sécurité DB (timeout depuis Internet, `PubliclyAccessible=false`, règles SG), backend
(objet d'état, versions, chiffrement), plans test/prod — avec une preuve par étape (`evidence/10-*` à `33-*`).

## Phase 6 — CI/CD

- `.github/workflows/terraform.yml` : PR / push `main` / manuel (environnement + plan|apply).
- Job qualité (`fmt -check -recursive`, `validate` des 10 racines, `terraform test`, détection de secrets et d'états) ;
  job plan en matrice dev/test/prod (`init -input=false`, `validate`, `plan -out=tfplan`, `show -no-color > plan.txt`, artefact + commentaire de PR + résumé, ID de compte masqué) ;
  job apply manuel dans un GitHub Environment, **prod uniquement depuis `main`**.
- Authentification : OIDC (compte standard) ou identifiants temporaires du lab dans les secrets GitHub.
- PRs #4 à #6 : pipeline **vert** (dernier run 46523247804, tests inclus) ; plan effectif dès que les secrets AWS sont configurés. Preuve : `evidence/06-pipeline-run.txt`.

## Phase 7 — Documentation

README (11 sections exigées par le sujet), `architecture.md` (Mermaid), `security.md`, `costs.md`,
`tests-results.md`, `PROBLEMES.md`, `DECISIONS.md`, `CAPTURES_A_FAIRE.md`, `COMMANDES.md`.

## Phase 8 — Destruction et audit

Prêt : `scripts/destroy-and-audit.sh` (destroy dev/test, état vide, audit NAT/EIP/ALB/instances/ASG/RDS/
snapshots/volumes/VPC/secrets/buckets `Project=cloud5`). Le bootstrap est conservé (< 0,01 $/mois).

## Décisions marquantes (détail : `DECISIONS.md`)

Terraform ≥ 1.10 pour `use_lockfile` ; région us-east-1 (contrainte AWS Academy) ; backend partiel ;
valeurs d'environnement en `default` (tfvars ignorés) ; DB sans route Internet ; HTTP seul (pas de
certificat) ; double mode d'authentification CI ; rôles CI plan/apply séparés ; CIDR distincts par environnement.

## Problèmes et solutions (détail : `PROBLEMES.md`)

Installation sans sudo ; absence d'identifiants AWS ; restrictions AWS Academy ; lenteur des `init`
(cache de plugins) ; AMI sensible (`insecure_value`) ; ordre ALB/policy S3 (dépendance explicite) ;
tags non propagés aux ASG ; descriptions SG non ASCII ; risque de verrouillage du bucket d'état ; tests hors ligne (mocks) ; tfvars ignorés vs pipeline ; reviewers GitHub indisponibles en privé gratuit ;
actions Node 20 dépréciées ; pipeline robuste sans identifiants.

## Preuves

| Fichier | Contenu |
|---|---|
| `evidence/01-versions.txt` | Versions des outils |
| `evidence/03-modules-validate.txt` | `validate` des 6 modules |
| `evidence/04-bootstrap-validate.txt` | `validate` du bootstrap |
| `evidence/05-envs-fmt-init-validate.txt` | `fmt -check`, `init`, `validate` dev/test/prod |
| `evidence/06-pipeline-run.txt` | Run GitHub Actions vert |
| `evidence/07-git-hygiene.txt` | Aucun état, tfvars ni clé dans Git |
| `evidence/08-revalidate-after-review.txt` | fmt/validate après corrections de revue |
| `evidence/09-terraform-test.txt` | 24 tests Terraform hors ligne réussis |
| `evidence/50-final-checks.txt` | Vérification finale : fmt, validate ×10, aucun fichier interdit ni clé |
| `evidence/10-*` → `33-*` | Déploiement et tests (après accès AWS) |
| `evidence/40-*` → `42-*` | Destruction et audit (après accès AWS) |
