# Architecture

## Vue d'ensemble

```mermaid
flowchart TB
    dev([Développeur]) -->|Pull Request| gh[(GitHub<br/>terraform-cloud-project)]
    gh -->|déclenche| gha[GitHub Actions<br/>fmt · validate · plan · apply manuel]
    gha -->|OIDC ou identifiants temporaires| aws{{AWS}}
    gha <-->|état + verrou| state[(S3 cloud5-tfstate-…<br/>versionné · SSE-KMS · privé)]

    user([Internaute]) -->|HTTP 80| alb

    subgraph VPC["VPC cloud5-&lt;env&gt;-vpc — 10.20.0.0/16"]
        igw[Internet Gateway]

        subgraph AZA["Zone de disponibilité A"]
            pubA["Public A 10.20.1.0/24<br/>ALB · NAT Gateway"]
            appA["Privé App A 10.20.11.0/24<br/>EC2 nginx (ASG)"]
            dbA["Privé DB A 10.20.21.0/24<br/>RDS PostgreSQL (primaire)"]
        end

        subgraph AZB["Zone de disponibilité B"]
            pubB["Public B 10.20.2.0/24<br/>ALB · (NAT en prod)"]
            appB["Privé App B 10.20.12.0/24<br/>EC2 nginx (ASG)"]
            dbB["Privé DB B 10.20.22.0/24<br/>(standby Multi-AZ en prod)"]
        end

        alb[Application Load Balancer<br/>SG ALB : 80/443 depuis Internet]
    end

    igw --- pubA & pubB
    alb --> pubA & pubB
    alb -->|"SG App : port 80 depuis SG ALB uniquement"| appA & appB
    appA & appB -->|"SG DB : 5432 depuis SG App uniquement"| dbA
    appA & appB -->|sortie 80/443 via NAT| pubA
    appA & appB -.->|access logs ALB, objets app/*| s3[(S3 cloud5-&lt;env&gt;-assets-…<br/>versionné · chiffré · non public)]
    alb -.->|logs/alb/| s3
    ssm[SSM Session Manager] -.->|administration sans SSH| appA & appB
```

## Flux

| Flux | Chemin | Contrôle |
|---|---|---|
| Utilisateur → application | Internet → IGW → ALB (sous-réseaux publics) → instances (sous-réseaux App privés) | SG ALB (80/443 depuis `0.0.0.0/0`), SG App (80 **depuis le SG ALB seulement**) |
| Application → base | Instances → RDS (sous-réseaux DB privés) | SG DB (5432 **depuis le SG App seulement**), TLS imposé (`rds.force_ssl`) |
| Sortie des instances | Instances → NAT Gateway (public) → IGW | Paquets `dnf`, agent SSM, S3 ; ports 80/443 uniquement |
| Base de données | Aucune sortie | Table de routage DB sans route `0.0.0.0/0`, SG sans règle egress |
| Administration | Console/CLI → SSM Session Manager → instance | Aucun port SSH, aucune clé ; tracé dans CloudTrail |
| Déploiement | Dev → PR → GitHub Actions → Terraform → API AWS | fmt/validate/plan obligatoires ; apply manuel, environnements protégés |

## Composants par module

| Module | Ressources principales |
|---|---|
| `network` | `aws_vpc`, 6 `aws_subnet` (`for_each` par AZ), `aws_internet_gateway`, `aws_eip` + `aws_nat_gateway` (1 ou 1 par AZ), 4 tables de routage |
| `security` | 3 `aws_security_group` + règles unitaires, `aws_iam_role` / `aws_iam_instance_profile` (ou profil existant) |
| `load-balancer` | `aws_lb`, `aws_lb_target_group` (health check `/`), `aws_lb_listener` 80 (+ 443 optionnel) |
| `compute` | `aws_launch_template` (AL2023, IMDSv2, EBS chiffré, `user_data`), `aws_autoscaling_group`, `aws_autoscaling_policy` (CPU 50 %) |
| `database` | `aws_db_subnet_group`, `aws_db_parameter_group`, `aws_db_instance` (PostgreSQL 16) |
| `storage` | `aws_s3_bucket` + versioning, chiffrement, Block Public Access, cycle de vie, policy |

## Environnements

| | dev | test | prod |
|---|---|---|---|
| VPC | 10.20.0.0/16 | 10.30.0.0/16 | 10.40.0.0/16 |
| NAT Gateway | 1 (partagée) | 1 (partagée) | 2 (une par AZ) |
| Instances (min/max) | 2 / 4 t3.micro | 2 / 4 t3.micro | 2 / 4 t3.micro |
| RDS | db.t3.micro Single-AZ, 1 j de sauvegarde | db.t3.micro Single-AZ, 3 j | db.t3.micro **Multi-AZ**, 7 j |
| Destruction | libre (`skip_final_snapshot`, `force_destroy`) | libre | snapshot final, `deletion_protection` (RDS et ALB) |
| État | `dev/terraform.tfstate` | `test/terraform.tfstate` | `prod/terraform.tfstate` |
| Déploiement | manuel, sans approbation | manuel + approbation | manuel + approbation, depuis `main` uniquement |

Les CIDR distincts par environnement permettent un éventuel peering futur sans chevauchement ;
dev reprend exactement le plan d'adressage du sujet (les /24 sont dérivés par `cidrsubnet`).

## Haute disponibilité

- ALB et ASG répartis sur **deux AZ** ; l'ASG rééquilibre les instances entre AZ.
- Health check ELB : une instance défaillante est retirée du Target Group puis **remplacée** par l'ASG.
- Prod : une NAT par AZ (pas de point de panne unique de sortie) et RDS Multi-AZ (bascule automatique).
- Dev/test : NAT unique et RDS Single-AZ — compromis de coût assumé et documenté.
