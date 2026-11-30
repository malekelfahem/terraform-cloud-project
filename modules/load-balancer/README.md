# Module `load-balancer`

Application Load Balancer public, Target Group HTTP avec health check, listener HTTP (et HTTPS optionnel).

## Points clés

- `drop_invalid_header_fields = true` (protection contre le request smuggling).
- Health check : `GET /` attendu `200`, intervalle 15 s, 2 succès / 2 échecs.
- Si `certificate_arn` est fourni : listener 443 (politique TLS 1.3) et redirection 301 de 80 vers 443.
- Access logs optionnels vers le bucket S3 du projet (`access_logs_bucket`).

## Exemple

```hcl
module "load_balancer" {
  source = "../../modules/load-balancer"

  name_prefix        = "cloud5-dev"
  vpc_id             = module.network.vpc_id
  public_subnet_ids  = module.network.public_subnet_ids
  security_group_ids = [module.security.alb_security_group_id]
  access_logs_bucket = module.storage.bucket_id
}
```

## Entrées

| Nom | Type | Défaut | Description |
|---|---|---|---|
| `name_prefix` | `string` | **requis** | Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev). 26 caractères maximum (limite AWS de 32 pour l'ALB). |
| `vpc_id` | `string` | **requis** | ID du VPC (pour le Target Group). |
| `public_subnet_ids` | `list(string)` | **requis** | Sous-réseaux publics de l'ALB (au moins deux AZ). |
| `security_group_ids` | `list(string)` | **requis** | Security Groups attachés à l'ALB. |
| `app_port` | `number` | `80` | Port des instances cibles. |
| `health_check_path` | `string` | `"/"` | Chemin HTTP testé par le health check du Target Group. |
| `certificate_arn` | `string` | `null` | ARN d'un certificat ACM. Si défini : listener HTTPS 443 et redirection 80 -> 443. null = HTTP seul. |
| `access_logs_bucket` | `string` | `null` | Bucket S3 recevant les access logs de l'ALB (null = désactivé). |
| `access_logs_prefix` | `string` | `"logs/alb"` | Préfixe des access logs dans le bucket. |
| `deletion_protection` | `bool` | `false` | Protection contre la suppression de l'ALB (true en prod). |
| `deregistration_delay` | `number` | `30` | Délai (s) de vidage des connexions avant le retrait d'une cible. |

## Sorties

| Nom | Description |
|---|---|
| `alb_dns_name` | Nom DNS public de l'ALB. |
| `alb_url` | URL d'accès à l'application. |
| `alb_arn_suffix` | Suffixe ARN de l'ALB (métriques CloudWatch). |
| `target_group_arn` | ARN du Target Group (attaché à l'Auto Scaling Group). |
| `target_group_arn_suffix` | Suffixe ARN du Target Group (métriques CloudWatch). |

## Tests

`terraform test` (fournisseur AWS simulé, sans identifiants) : voir `tests/`.

## Exigences

| Nom | Version |
|---|---|
| terraform | >= 1.10.0 |
| hashicorp/aws | ~> 5.0 |
