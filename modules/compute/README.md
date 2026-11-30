# Module `compute`

Launch Template Amazon Linux 2023 + Auto Scaling Group multi-AZ derrière l'ALB, avec politique de scaling CPU.

## Points clés

- AMI résolue dynamiquement par le paramètre SSM public AL2023 (toujours à jour, sans ID figé).
- **IMDSv2 obligatoire** (`http_tokens = "required"`, hop limit 1), volume racine gp3 **chiffré**.
- `user_data` (`templates/user_data.sh.tftpl`) : installe nginx et publie une page avec le nom d'hôte, l'**ID d'instance** et l'AZ (lus via IMDSv2).
- ASG : health check **ELB**, `instance_refresh` progressif lors d'un changement de Launch Template, `desired_capacity` ignoré après création (tests manuels de capacité).
- Politique *target tracking* sur `ASGAverageCPUUtilization` (`cpu_target_value`, 50 % par défaut).

## Exemple

```hcl
module "compute" {
  source = "../../modules/compute"

  name_prefix           = "cloud5-dev"
  project_name          = "cloud5"
  environment           = "dev"
  instance_type         = "t3.micro"
  subnet_ids            = module.network.app_subnet_ids
  security_group_ids    = [module.security.app_security_group_id]
  instance_profile_name = module.security.instance_profile_name
  target_group_arns     = [module.load_balancer.target_group_arn]
  min_size              = 2
  max_size              = 4
  instance_tags         = local.common_tags
}
```

## Entrées

| Nom | Type | Défaut | Description |
|---|---|---|---|
| `name_prefix` | `string` | **requis** | Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev). |
| `project_name` | `string` | **requis** | Nom du projet (affiché par la page de démonstration). |
| `environment` | `string` | **requis** | Nom de l'environnement (affiché par la page de démonstration). |
| `ami_ssm_parameter` | `string` | `"/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"` | Paramètre SSM public donnant l'AMI Amazon Linux 2023 la plus récente. |
| `instance_type` | `string` | `"t3.micro"` | Type d'instance EC2. |
| `root_volume_size` | `number` | `8` | Taille (Go) du volume racine chiffré. |
| `subnet_ids` | `list(string)` | **requis** | Sous-réseaux privés applicatifs de l'Auto Scaling Group (au moins deux AZ). |
| `security_group_ids` | `list(string)` | **requis** | Security Groups des instances. |
| `instance_profile_name` | `string` | **requis** | Profil d'instance IAM attaché aux instances. |
| `target_group_arns` | `list(string)` | **requis** | Target Groups de l'ALB dans lesquels enregistrer les instances. |
| `min_size` | `number` | `2` | Nombre minimal d'instances. |
| `max_size` | `number` | `4` | Nombre maximal d'instances. |
| `desired_capacity` | `number` | `null` | Capacité souhaitée initiale (null = min_size). |
| `cpu_target_value` | `number` | `50` | Cible d'utilisation CPU moyenne (%) de la politique de scaling. |
| `health_check_grace_period` | `number` | `180` | Délai (s) laissé à une nouvelle instance avant prise en compte des health checks ELB. |
| `instance_tags` | `map(string)` | `{}` | Tags appliqués aux instances et volumes lancés par l'ASG (les default_tags du provider ne s'y propagent pas). |

## Sorties

| Nom | Description |
|---|---|
| `autoscaling_group_name` | Nom de l'Auto Scaling Group. |
| `launch_template_id` | ID du Launch Template. |
| `ami_id` | AMI Amazon Linux 2023 utilisée. |

## Tests

`terraform test` (fournisseur AWS simulé, sans identifiants) : voir `tests/`.

## Exigences

| Nom | Version |
|---|---|
| terraform | >= 1.10.0 |
| hashicorp/aws | ~> 5.0 |
