# Module `network`

Réseau du projet : VPC multi-AZ, sous-réseaux public / applicatif / base de données, Internet Gateway, NAT Gateway(s) et tables de routage.

## Points clés

- Une table de routage publique (0.0.0.0/0 → Internet Gateway).
- Une table par AZ applicative (0.0.0.0/0 → NAT Gateway de l'AZ, ou NAT unique si `single_nat_gateway = true`).
- Une table DB **sans route Internet** : la base n'a aucun besoin de sortie.
- `single_nat_gateway = true` (dev/test) divise le coût NAT par deux ; `false` (prod) supprime le point de panne unique.

## Exemple

```hcl
module "network" {
  source = "../../modules/network"

  name_prefix         = "cloud5-dev"
  vpc_cidr            = "10.20.0.0/16"
  azs                 = ["us-east-1a", "us-east-1b"]
  public_subnet_cidrs = ["10.20.1.0/24", "10.20.2.0/24"]
  app_subnet_cidrs    = ["10.20.11.0/24", "10.20.12.0/24"]
  db_subnet_cidrs     = ["10.20.21.0/24", "10.20.22.0/24"]
  single_nat_gateway  = true
}
```

## Entrées

| Nom | Type | Défaut | Description |
|---|---|---|---|
| `name_prefix` | `string` | **requis** | Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev). |
| `vpc_cidr` | `string` | **requis** | Bloc CIDR du VPC (ex. 10.20.0.0/16). |
| `azs` | `list(string)` | **requis** | Zones de disponibilité utilisées (au moins 2 pour la haute disponibilité). |
| `public_subnet_cidrs` | `list(string)` | **requis** | CIDR des sous-réseaux publics (ALB, NAT), un par AZ, dans l'ordre de azs. |
| `app_subnet_cidrs` | `list(string)` | **requis** | CIDR des sous-réseaux privés applicatifs, un par AZ. |
| `db_subnet_cidrs` | `list(string)` | **requis** | CIDR des sous-réseaux privés base de données, un par AZ. |
| `single_nat_gateway` | `bool` | `true` | true : une seule NAT Gateway partagée (dev/test, économique). false : une NAT Gateway par AZ (prod, haute disponibilité). |

## Sorties

| Nom | Description |
|---|---|
| `vpc_id` | ID du VPC. |
| `vpc_cidr` | Bloc CIDR du VPC. |
| `public_subnet_ids` | IDs des sous-réseaux publics (ordre des AZ). |
| `app_subnet_ids` | IDs des sous-réseaux privés applicatifs (ordre des AZ). |
| `db_subnet_ids` | IDs des sous-réseaux privés base de données (ordre des AZ). |
| `nat_gateway_public_ips` | Adresses IP publiques de sortie (NAT) des instances privées. |

## Tests

`terraform test` (fournisseur AWS simulé, sans identifiants) : voir `tests/`.

## Exigences

| Nom | Version |
|---|---|
| terraform | >= 1.10.0 |
| hashicorp/aws | ~> 5.0 |
