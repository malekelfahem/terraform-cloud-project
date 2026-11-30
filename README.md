# terraform-cloud-project — Plateforme Web hautement disponible sur AWS

Infrastructure **modulaire, sécurisée et reproductible** décrite en Terraform, validée et déployée
par un pipeline **GitHub Actions**. Projet « Terraform et CI/CD » (parcours Cloud et Réseaux).

```
Développeur → GitHub (PR) → GitHub Actions (fmt · validate · plan → apply manuel) → Terraform → AWS
                                                                     ├─ Réseau        (modules/network)
                                                                     ├─ Load Balancer (modules/load-balancer)
                                                                     ├─ Auto Scaling  (modules/compute)
                                                                     ├─ Base de données (modules/database)
                                                                     ├─ Stockage      (modules/storage)
                                                                     └─ Sécurité/IAM  (modules/security)
```

## Sommaire

1. [Architecture](#1-architecture)
2. [Structure du dépôt](#2-structure-du-dépôt)
3. [Prérequis](#3-prérequis)
4. [Authentification sans secret en clair](#4-authentification-sans-secret-en-clair)
5. [Déploiement pas à pas (init, plan, apply, destroy)](#5-déploiement-pas-à-pas)
6. [Modules](#6-modules)
7. [Variables et outputs principaux](#7-variables-et-outputs-principaux)
8. [Pipeline CI/CD](#8-pipeline-cicd)
9. [Tests](#9-tests)
10. [Coûts et limites connues](#10-coûts-et-limites-connues)
11. [Dépannage](#11-dépannage)

## 1. Architecture

- **VPC** `10.20.0.0/16` sur **2 zones de disponibilité** : 2 sous-réseaux publics (ALB, NAT),
  2 privés applicatifs (EC2), 2 privés base de données (RDS, sans route Internet).
- **Internet Gateway** ; **NAT Gateway** pour la sortie contrôlée des instances privées (1 en dev/test, 1 par AZ en prod).
- **Application Load Balancer** public (HTTP 80, HTTPS 443 optionnel) → **Target Group** avec health check.
- **Launch Template** Amazon Linux 2023 (IMDSv2 obligatoire, disque chiffré, nginx) + **Auto Scaling Group**
  multi-AZ (`min 2`, `max 4`, scaling sur le CPU).
- **RDS PostgreSQL** `db.t3.micro` privé, chiffré, mot de passe géré par **Secrets Manager**.
- **S3** du projet : ressources applicatives et access logs de l'ALB (versioning, chiffrement, aucun accès public, cycle de vie).
- **IAM** moindre privilège ; administration par **SSM Session Manager** (aucun SSH).
- **Backend** Terraform S3 chiffré, versionné, verrouillé (`use_lockfile`), un état par environnement.

Schéma détaillé (Mermaid) et flux : [docs/architecture.md](docs/architecture.md) ·
Choix de sécurité : [docs/security.md](docs/security.md).

## 2. Structure du dépôt

```
terraform-cloud-project/
├── .github/workflows/terraform.yml   # Pipeline CI/CD
├── bootstrap/                        # Backend S3 + OIDC GitHub (à appliquer une fois)
├── modules/                          # Modules réutilisables (main, variables, outputs, versions, README)
│   ├── network/  security/  load-balancer/  compute/  database/  storage/
├── environments/                     # Une racine Terraform et un état par environnement
│   ├── dev/  test/  prod/            # backend.tf main.tf variables.tf outputs.tf versions.tf terraform.tfvars.example
├── scripts/                          # Preuves, démonstration, destruction, audit
├── docs/                             # Architecture, sécurité, coûts, tests, preuves
├── .gitignore  README.md  LICENSE
```

## 3. Prérequis

### Logiciels

| Outil | Version | Installation (Ubuntu) |
|---|---|---|
| Terraform | **≥ 1.10** (testé 1.17.2) | dépôt apt HashiCorp, ou binaire dans `~/.local/bin` |
| AWS CLI | v2 | `curl -o awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip && unzip awscliv2.zip && ./aws/install -i ~/.local/aws-cli -b ~/.local/bin` |
| Git, GitHub CLI (`gh`), `jq`, `curl` | récents | `sudo apt install git gh jq curl` |

### Cloud

- Un compte AWS : **compte standard** (région du sujet `eu-west-1`) **ou AWS Academy Learner Lab**
  (régions `us-east-1`/`us-west-2` uniquement, pas de création de rôle IAM ni d'OIDC → voir ci-dessous).
- Droits : EC2/VPC, ELB, Auto Scaling, RDS, S3, Secrets Manager, SSM (lecture), IAM (rôles `cloud5-*`, compte standard).
- Quotas : 2 EIP (prod), 4 vCPU on-demand standard, 1 instance RDS.
- Un dépôt GitHub (Actions activé).

## 4. Authentification sans secret en clair

**Aucun identifiant n'est jamais écrit dans le dépôt ni dans `terraform.tfvars`.**

| Contexte | Méthode |
|---|---|
| Poste local, compte standard | `aws configure sso` / profil IAM Identity Center, ou `aws login` → identifiants temporaires dans `~/.aws` |
| Poste local, AWS Academy | Page du Learner Lab → *Start Lab* → *AWS Details* → *AWS CLI : Show* → coller le bloc dans `~/.aws/credentials` (identifiants **temporaires**, ~4 h) |
| GitHub Actions, compte standard | **OIDC** : rôles `cloud5-github-plan` / `cloud5-github-apply` créés par `bootstrap/` ; variables de dépôt `AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN` |
| GitHub Actions, AWS Academy | Identifiants temporaires du lab dans les **secrets chiffrés** `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` (`scripts/set-github-aws-secrets.sh`, à relancer à chaque session) |
| Mot de passe RDS | Généré et stocké par AWS (`manage_master_user_password`) — lecture : `aws secretsmanager get-secret-value --secret-id $(terraform output -raw db_master_secret_arn)` |

Vérification : `aws sts get-caller-identity`.

## 5. Déploiement pas à pas

> Les exemples utilisent `us-east-1` (AWS Academy). Sur un compte standard, remplacer par `eu-west-1`
> (`export AWS_REGION=eu-west-1 TF_VAR_aws_region=eu-west-1`).

### 5.1 Bootstrap (une seule fois)

```bash
export AWS_REGION=us-east-1
cd bootstrap
terraform init
terraform apply -var="aws_region=$AWS_REGION"              # compte standard (crée aussi l'OIDC)
terraform apply -var="aws_region=$AWS_REGION" -var="enable_github_oidc=false" -var="bucket_creation_method=cli"   # AWS Academy
terraform output
cd ..
```

### 5.2 Environnement (exemple : dev)

```bash
export TF_VAR_aws_region=$AWS_REGION
export TF_VAR_existing_instance_profile_name=LabInstanceProfile   # AWS Academy uniquement
export TF_VAR_s3_bucket_creation_method=cli                       # AWS Academy uniquement (SCP Object Lock)
BUCKET=$(terraform -chdir=bootstrap output -raw state_bucket_name)

cd environments/dev
cp terraform.tfvars.example terraform.tfvars      # facultatif : surcharges locales (ignoré par Git)
terraform init -backend-config="bucket=$BUCKET" -backend-config="region=$AWS_REGION"
terraform fmt -check -recursive ../..
terraform validate
terraform plan -out=tfplan
terraform apply tfplan                            # ≈ 10-15 min (RDS)
terraform output alb_url                          # ouvrir l'URL : page « Terraform Cloud Project »
```

### 5.3 Destruction (dès la fin de la démonstration)

```bash
terraform -chdir=environments/dev destroy
scripts/audit-cleanup.sh        # vérifie qu'il ne reste ni NAT, ni ALB, ni RDS, ni EIP, ni instance
```

### 5.4 Tout automatisé (avec preuves dans `docs/evidence/`)

```bash
export AWS_REGION=us-east-1 INSTANCE_PROFILE_NAME=LabInstanceProfile   # 2e variable : AWS Academy
scripts/run-dev-demo.sh            # bootstrap, init, plan, apply, tests web/répartition/panne/scaling/DB/backend
scripts/destroy-and-audit.sh       # destroy dev (et test) + audit
```

`scripts/log-cmd.sh <NN-nom> "<commande>"` exécute une commande, l'affiche et l'enregistre dans
`docs/evidence/<NN-nom>.txt` (valeurs sensibles masquées).

**prod** : `init`, `validate` et `plan` uniquement dans ce projet. Son apply passe exclusivement par
le pipeline (approbation manuelle, branche `main`).

## 6. Modules

| Module | Rôle | Détails |
|---|---|---|
| [`network`](modules/network/README.md) | VPC, 6 sous-réseaux (`for_each` par AZ), IGW, NAT (1 ou par AZ), routage | Sous-réseaux DB sans route Internet |
| [`security`](modules/security/README.md) | SG ALB → App → DB, rôle/profil d'instance | Règles par référence de SG, pas de SSH, IAM SSM + S3 limité |
| [`load-balancer`](modules/load-balancer/README.md) | ALB, Target Group, health check, listeners | HTTPS + redirection si `certificate_arn` |
| [`compute`](modules/compute/README.md) | Launch Template, `user_data`, ASG, scaling CPU | IMDSv2, EBS chiffré, instance refresh |
| [`database`](modules/database/README.md) | RDS PostgreSQL, subnet group, parameter group | Privé, chiffré, TLS imposé, secret géré par AWS |
| [`storage`](modules/storage/README.md) | Bucket S3 | Versioning, SSE, Block Public Access, cycle de vie, logs ALB |

Chaque module contient `main.tf`, `variables.tf` (typées, décrites, validées), `outputs.tf`,
`versions.tf` et un `README.md` (entrées, sorties, exemple).

## 7. Variables et outputs principaux

| Variable | dev | test | prod | Description |
|---|---|---|---|---|
| `aws_region` | us-east-1 | us-east-1 | us-east-1 | Région (eu-west-1 sur compte standard) |
| `environment` | dev | test | prod | Nom de l'environnement (validé) |
| `project_name` | cloud5 | cloud5 | cloud5 | Préfixe `<projet>-<env>-<ressource>` |
| `owner` | malekelfahem | ← | ← | Tag `Owner` |
| `vpc_cidr` | 10.20.0.0/16 | 10.30.0.0/16 | 10.40.0.0/16 | Bloc principal (/24 dérivés) |
| `instance_type` | t3.micro | t3.micro | t3.micro | Type EC2 |
| `min_size` / `max_size` | 2 / 4 | 2 / 4 | 2 / 4 | Bornes de l'ASG |
| `db_instance_class` | db.t3.micro | db.t3.micro | db.t3.micro | Classe RDS |
| `single_nat_gateway` | true | true | **false** | NAT unique ou par AZ |
| `db_multi_az` | false | false | **true** | RDS Multi-AZ |
| `db_deletion_protection` / `alb_deletion_protection` | false | false | **true** | Protection contre la suppression |
| `existing_instance_profile_name` | null | null | null | `LabInstanceProfile` sur AWS Academy |
| `s3_bucket_creation_method` | terraform | terraform | terraform | `cli` sur AWS Academy (SCP Object Lock) |
| `certificate_arn` | null | null | null | Certificat ACM pour HTTPS |

Tags communs (`locals.common_tags` + `default_tags`) : `Project`, `Environment`, `Owner`, `ManagedBy = "Terraform"`.

| Output | Description |
|---|---|
| `alb_url` / `alb_dns_name` | URL publique de l'application |
| `vpc_id`, `app_subnet_ids`, `db_subnet_ids`, `availability_zones` | Réseau |
| `autoscaling_group_name`, `target_group_arn` | Compute / équilibrage (tests) |
| `security_group_ids` | SG ALB / App / DB |
| `db_endpoint`, `db_instance_identifier`, `db_master_secret_arn` | Base (endpoint privé, ARN du secret — jamais sa valeur) |
| `assets_bucket`, `nat_public_ips` | Stockage, IP de sortie |

## 8. Pipeline CI/CD

Fichier : [.github/workflows/terraform.yml](.github/workflows/terraform.yml).

| Déclencheur | Jobs |
|---|---|
| **Pull Request** vers `main` | `quality` → `plan` (matrice dev, test, prod) ; plan publié en **commentaire de PR**, dans le résumé du run et en **artefact** (`plan.txt` + `tfplan`) |
| Push sur `main` | `quality` → `plan` des trois environnements |
| **Manuel** (`workflow_dispatch` : environnement + `plan`/`apply`) | `quality` → `plan` (environnement choisi) → `apply` du plan exact dans le GitHub Environment |

Le job qualité exécute aussi les 24 tests `terraform test` (fournisseur simulé).

Étapes : checkout → setup-terraform → authentification AWS (OIDC ou secrets temporaires) →
`terraform fmt -check -recursive` → `init -input=false` → `validate` → `plan -input=false -out=tfplan`
→ `show -no-color tfplan > plan.txt` → publication. Contrôle supplémentaire : aucun `tfstate`,
`.terraform/`, `tfvars` ni clé AWS dans le dépôt.

**Contrôle des déploiements**

- `apply` uniquement par déclenchement manuel, jamais sur PR/push.
- GitHub Environments `dev` (sans approbation), `test` et `prod` (**reviewers obligatoires**).
- `prod` : condition du job `github.ref == 'refs/heads/main'` + garde-fou + règle de branche de l'environnement (seule `main` peut déployer).
- Avec OIDC, le rôle d'apply n'est assumable que depuis ces environnements ; le rôle de plan est en lecture seule.
- Sans identifiants AWS (ou s'ils ont expiré), le pipeline reste vert pour la qualité et signale par un avertissement que le plan n'a pas été exécuté.

Configuration du dépôt : `scripts/set-github-aws-secrets.sh` (variables `TF_STATE_BUCKET`,
`AWS_REGION`, `INSTANCE_PROFILE_NAME`, rôles OIDC ou secrets temporaires).

## 9. Tests

| Test | Procédure | Preuve |
|---|---|---|
| Tests unitaires hors ligne | `terraform -chdir=modules/<m> test` et `terraform -chdir=environments/dev test` (fournisseur AWS simulé, 24 tests) | `09-*` |
| Format | `terraform fmt -check -recursive` | `docs/evidence/05-*`, `15-*` |
| Validation | `terraform validate` | `03-*`, `05-*` |
| Plan | `terraform plan` (dev, test, prod) | `16-*`, `33-*` |
| Accès Web | `curl` de l'URL de l'ALB | `20-*` |
| Répartition | 20 requêtes, instances/AZ distinctes | `21-*` |
| Panne | `aws ec2 terminate-instances` + boucle `curl` + remplacement ASG | `22-*` à `24-*` |
| Auto Scaling | capacité 3 puis 2 | `25-*` à `27-*` |
| Sécurité DB | connexion TCP 5432 depuis Internet → timeout ; `PubliclyAccessible=false` ; règles SG | `28-*` à `31-*` |
| Backend | objet d'état, versioning, chiffrement | `32-*` |
| Destruction | `terraform destroy` + audit | `40-*` à `42-*` |

Résultats : [docs/tests-results.md](docs/tests-results.md).

## 10. Coûts et limites connues

Estimation détaillée : [docs/costs.md](docs/costs.md). dev ≈ **0,13 $/h (≈ 3 $/jour)**, prod ≈ 0,20 $/h.
Postes principaux : NAT Gateway, ALB, RDS. **Détruire dev/test dès la démonstration terminée.**

Limites :

- **HTTP seulement** : pas de domaine ni de certificat ACM ; le module supporte HTTPS (`certificate_arn`).
- **AWS Academy** : région us-east-1/us-west-2, `LabInstanceProfile` au lieu du rôle moindre privilège, buckets créés par l'AWS CLI (SCP Object Lock),
  pas d'OIDC (identifiants temporaires à renouveler toutes les ~4 h dans GitHub), pas d'AWS Budgets.
- **GitHub gratuit + dépôt privé** : les *required reviewers* des environnements et la protection de
  branche nécessitent un dépôt public ou GitHub Pro/Team/Education.
- dev/test : NAT unique et RDS Single-AZ (point de panne unique accepté pour le coût).
- État du `bootstrap/` local (non sensible, réimportable).
- Pas de WAF, ni de CloudFront, ni de surveillance applicative avancée (hors périmètre).

## 11. Dépannage

| Symptôme | Cause probable | Solution |
|---|---|---|
| `NoCredentials` / `ExpiredToken` | Session AWS absente ou expirée (Learner Lab : 4 h) | Redémarrer le lab, recopier les identifiants ; GitHub : relancer `scripts/set-github-aws-secrets.sh` |
| `Error acquiring the state lock` | Exécution concurrente ou interrompue | Attendre ; sinon `terraform force-unlock <ID>` après vérification |
| `Backend initialization required` | `init` sans `-backend-config` | Relancer `terraform init -backend-config=bucket=… -backend-config=region=…` |
| `reading S3 Bucket … object lock configuration: AccessDenied` | SCP AWS Academy | `bucket_creation_method = "cli"` (bootstrap) / `s3_bucket_creation_method = "cli"` (environnements) |
| `iam:GetRole` refusé | AWS Academy | Corrigé : l'ARN de l'appelant est déduit sans appel IAM |
| `AccessDenied` sur `iam:CreateRole` | AWS Academy | `existing_instance_profile_name = "LabInstanceProfile"` ; bootstrap avec `enable_github_oidc=false` |
| `UnauthorizedOperation` / région refusée | Région non autorisée par le lab | `aws_region = "us-east-1"` |
| Target Group `unhealthy` | `user_data` encore en cours, nginx absent, NAT indisponible | Attendre 2-3 min ; SSM Session Manager → `sudo cat /var/log/cloud-init-output.log` |
| `502 Bad Gateway` | Aucune cible saine | Idem ; vérifier `aws elbv2 describe-target-health` |
| `Access Denied for bucket` (ALB access logs) | Policy du bucket absente | Vérifier le module `storage` (`enable_alb_log_delivery`) |
| `DBInstanceAlreadyExists` / `BucketAlreadyExists` | Ressource restée d'un essai précédent | `scripts/audit-cleanup.sh`, puis supprimer ou importer |
| Destroy bloqué sur le bucket | Objets versionnés | `force_destroy_buckets = true` (dev/test) |
| Destroy prod refusé | `deletion_protection` (voulu) | Désactiver la variable, `apply`, puis `destroy` |
| Pipeline : « plan non exécuté » | Secrets/variables GitHub absents ou expirés | `scripts/set-github-aws-secrets.sh` puis relancer le run |

Historique des problèmes rencontrés : [docs/PROBLEMES.md](docs/PROBLEMES.md) ·
Décisions : [docs/DECISIONS.md](docs/DECISIONS.md).

## Licence

[MIT](LICENSE)
