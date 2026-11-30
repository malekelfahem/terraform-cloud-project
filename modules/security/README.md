# Module `security`

Security Groups en chaîne (ALB → App → DB) et identité IAM des instances (moindre privilège).

## Points clés

- **SG ALB** : 80 (et 443 si `enable_https`) depuis `alb_ingress_cidrs` ; sortie uniquement vers le SG App.
- **SG App** : port applicatif **uniquement depuis le SG ALB** ; aucun SSH ; sortie 80/443 (paquets, SSM, S3) et port DB vers le SG DB.
- **SG DB** : port PostgreSQL **uniquement depuis le SG App** ; aucune sortie.
- **IAM** : rôle EC2 avec `AmazonSSMManagedInstanceCore` (administration par Session Manager, sans SSH) et politique inline limitée au bucket du projet (`ListBucket` + `Get/PutObject` sur `app/*`).
- `existing_instance_profile_name` permet d'utiliser un profil existant (ex. `LabInstanceProfile` d'AWS Academy, où `iam:CreateRole` est interdit).

## Exemple

```hcl
module "security" {
  source = "../../modules/security"

  name_prefix   = "cloud5-dev"
  vpc_id        = module.network.vpc_id
  s3_bucket_arn = module.storage.bucket_arn
  # existing_instance_profile_name = "LabInstanceProfile" # AWS Academy uniquement
}
```

## Entrées

| Nom | Type | Défaut | Description |
|---|---|---|---|
| `name_prefix` | `string` | **requis** | Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev). |
| `vpc_id` | `string` | **requis** | ID du VPC dans lequel créer les Security Groups. |
| `app_port` | `number` | `80` | Port HTTP écouté par les instances applicatives (nginx). |
| `db_port` | `number` | `5432` | Port de la base de données (PostgreSQL = 5432). |
| `enable_https` | `bool` | `false` | Ouvre le port 443 sur l'ALB (à activer seulement avec un certificat ACM). |
| `alb_ingress_cidrs` | `list(string)` | `["0.0.0.0/0"]` | Plages IPv4 autorisées à joindre l'ALB (Internet par défaut). |
| `s3_bucket_arn` | `string` | **requis** | ARN du bucket du projet auquel les instances ont accès (lecture/écriture limitées). |
| `existing_instance_profile_name` | `string` | `null` | Profil d'instance existant à utiliser au lieu d'en créer un (ex. LabInstanceProfile dans AWS Academy, où la création de rôle IAM est interdite). null = créer un rôle moindre privilège. |

## Sorties

| Nom | Description |
|---|---|
| `alb_security_group_id` | ID du Security Group de l'ALB. |
| `app_security_group_id` | ID du Security Group des instances applicatives. |
| `db_security_group_id` | ID du Security Group de la base de données. |
| `instance_profile_name` | Nom du profil d'instance à attacher au Launch Template. |
| `instance_role_name` | Nom du rôle IAM créé (null si un profil existant est utilisé). |

## Tests

`terraform test` (fournisseur AWS simulé, sans identifiants) : voir `tests/`.

## Exigences

| Nom | Version |
|---|---|
| terraform | >= 1.10.0 |
| hashicorp/aws | ~> 5.0 |
