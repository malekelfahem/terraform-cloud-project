# Choix de sécurité

Chaque mesure est reliée à l'exigence du sujet (§8 « Règles de sécurité minimales », §16 backend, §19.3 secrets).

## 1. Réseau

| Choix | Justification |
|---|---|
| Instances dans des sous-réseaux **privés** (sans IP publique, `map_public_ip_on_launch = false`) | Seul l'ALB est exposé ; les serveurs ne sont pas joignables directement depuis Internet. |
| Base dans des sous-réseaux DB **sans route Internet** | La base n'initie aucune connexion ; même une compromission ne permet pas d'exfiltrer directement vers Internet. |
| NAT Gateway pour la sortie des instances | « Stratégie de sortie contrôlée » : mises à jour et SSM sans exposition entrante. |
| Security Groups en chaîne **ALB → App → DB** par référence de SG (et non par CIDR) | Exigence §8 : l'App n'accepte le web que du SG ALB, la DB n'accepte que le SG App. Une nouvelle instance hérite automatiquement des droits par son SG. |
| Egress restreint : ALB → App seulement, App → 80/443 + DB, DB → rien | Limite les mouvements latéraux et l'exfiltration. |
| **Aucun port SSH** ouvert | Accès administratif « limité et justifié » : AWS Systems Manager Session Manager (authentification IAM, sessions journalisées, pas de clé à gérer). |
| `drop_invalid_header_fields = true` sur l'ALB | Protection contre le *HTTP request smuggling*. |
| HTTPS : listener 443 (TLS 1.3) + redirection 301 si `certificate_arn` est fourni | Pas de domaine ni de certificat ACM disponible pour la démonstration : HTTP seul, **limite documentée** (README §Limites). |

## 2. Calcul

| Choix | Justification |
|---|---|
| **IMDSv2 obligatoire** (`http_tokens = required`, hop limit 1) | Empêche le vol des identifiants du rôle d'instance par SSRF (attaque type Capital One). |
| Volume racine **chiffré** (gp3, `encrypted = true`) | Chiffrement des données au repos. |
| AMI Amazon Linux 2023 via paramètre SSM public | Toujours l'AMI la plus récente (correctifs), aucun ID figé. |
| Rôle d'instance **moindre privilège** : `AmazonSSMManagedInstanceCore` + `s3:ListBucket` sur le bucket du projet + `s3:GetObject/PutObject` sur `app/*` uniquement | Exigence « rôles IAM limités aux opérations nécessaires ». |
| AWS Academy : `LabInstanceProfile` (variable `existing_instance_profile_name`) | Le lab interdit `iam:CreateRole` ; écart documenté, le rôle moindre privilège est utilisé sur un compte standard. |

## 3. Base de données

| Choix | Justification |
|---|---|
| `publicly_accessible = false` + DB subnet group privé | « Base RDS non accessible directement depuis Internet » (§9). Vérifié par test (timeout depuis Internet). |
| `storage_encrypted = true` | Chiffrement des données sensibles au repos (§8). |
| `rds.force_ssl = 1` | Chiffrement en transit obligatoire. |
| **`manage_master_user_password = true`** | Le mot de passe est généré par RDS et stocké dans **AWS Secrets Manager** : il n'apparaît ni dans Git, ni dans `terraform.tfvars`, ni dans l'état Terraform. |
| Prod : `deletion_protection`, snapshot final, sauvegardes 7 j, Multi-AZ | Protection contre la perte de données et la suppression accidentelle. |

## 4. Stockage S3 (bucket du projet)

| Choix | Justification |
|---|---|
| **Block Public Access** (4 options) + `BucketOwnerEnforced` (ACL désactivées) | §8 « Les buckets S3 doivent bloquer l'accès public ». |
| Chiffrement SSE-S3 (AES256) | Seul mode accepté par la livraison des access logs ALB. |
| Versioning | Récupération après suppression/écrasement. |
| Policy : refus de toute requête non TLS (`aws:SecureTransport = false`) | Chiffrement en transit. |
| Écriture des logs ALB limitée au compte ELB régional et au préfixe `logs/alb/AWSLogs/<compte>/` | Moindre privilège pour le service. |
| Cycle de vie (IA à 30 j, expiration 90 j, versions anciennes 30 j) | Maîtrise des coûts et de la rétention. |

## 5. État Terraform (backend)

| Choix | Justification |
|---|---|
| Backend **S3 distant** créé par une configuration `bootstrap/` séparée | §16 : l'état n'est pas conservé sur un poste. |
| **SSE-KMS** (`aws/s3`) + `encrypt = true` | L'état peut contenir des données sensibles (ARN, endpoints). |
| **Versioning** | Retour à un état antérieur en cas de corruption. |
| **`use_lockfile = true`** | Verrouillage natif S3 : pas de modifications concurrentes (Terraform ≥ 1.10, sans DynamoDB). |
| Clés séparées `dev/`, `test/`, `prod/` | Séparation des états ; une erreur en dev n'affecte pas prod. |
| Policy du bucket : **refus de tout principal** hors compte racine, administrateur ayant lancé le bootstrap, rôles du pipeline | §16.1 « Accès réservé au pipeline et aux administrateurs autorisés ». |
| Block Public Access, TLS obligatoire, `prevent_destroy` | Défense en profondeur. |

## 6. Secrets et pipeline

| Choix | Justification |
|---|---|
| **Aucun secret dans Git** : `.gitignore` (`*.tfstate`, `.terraform/`, `*.tfvars` sauf `.example`, `tfplan`, `plan.txt`), contrôle automatique dans le pipeline (`git ls-files` + recherche de clés AKIA/ASIA) | §8 et §23. |
| **OIDC GitHub → rôle IAM** (bootstrap) : jetons courts, aucune clé dans GitHub | §19.3 « identité fédérée du pipeline lorsque disponible ». |
| Rôle **plan** (lecture seule + état) distinct du rôle **apply** ; apply assumable uniquement depuis un *GitHub Environment* (`sub = repo:…:environment:<env>`) | Une PR ne peut jamais modifier l'infrastructure. |
| Rôle apply limité : services du projet, région unique (`aws:RequestedRegion`), buckets `cloud5-*-assets-*`, rôles `cloud5-*-instance-role`, `iam:PassRole` vers EC2 seulement | Moindre privilège pour le pipeline. |
| AWS Academy : identifiants **temporaires** (expiration ~4 h) dans les secrets chiffrés GitHub | §19.3 « à défaut, coffre sécurisé de la plateforme CI/CD » ; aucune clé longue durée. |
| `mask-aws-account-id`, ID de compte remplacé par `************` dans le plan publié, valeurs `sensitive` masquées par Terraform | « Masquer les valeurs sensibles dans les journaux ». |
| Apply : manuel, approbation pour test/prod, **prod uniquement depuis `main`** (condition du job + garde-fou + règle de branche de l'environnement) | §17.1 « Un déploiement prod ne doit jamais être déclenché automatiquement depuis une branche non protégée ». |

## 7. Gouvernance

- Tags obligatoires `Project`, `Environment`, `Owner`, `ManagedBy = Terraform` via `default_tags` (et explicitement sur l'ASG, les instances et les volumes, où les `default_tags` ne se propagent pas).
- Nommage `<projet>-<environnement>-<ressource>` (ex. `cloud5-dev-alb`).
- Validations Terraform sur les valeurs critiques (CIDR, tailles, classes d'instance limitées, environnements autorisés).
