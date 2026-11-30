# Module `database`

Instance RDS PostgreSQL privée dans un DB subnet group dédié.

## Points clés

- `publicly_accessible = false`, sous-réseaux DB sans route Internet, SG n'acceptant que le SG App.
- Chiffrement au repos (`storage_encrypted = true`) et **TLS imposé** (`rds.force_ssl = 1`).
- **Mot de passe géré par AWS** (`manage_master_user_password = true`) : généré et stocké dans Secrets Manager, jamais dans Git ni dans l'état Terraform.
- Dev/test : Single-AZ, `skip_final_snapshot = true`. Prod : Multi-AZ, snapshot final, `deletion_protection`.

## Exemple

```hcl
module "database" {
  source = "../../modules/database"

  name_prefix         = "cloud5-dev"
  subnet_ids          = module.network.db_subnet_ids
  security_group_ids  = [module.security.db_security_group_id]
  instance_class      = "db.t3.micro"
  multi_az            = false
  skip_final_snapshot = true
}
```

## Entrées

| Nom | Type | Défaut | Description |
|---|---|---|---|
| `name_prefix` | `string` | **requis** | Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev). |
| `subnet_ids` | `list(string)` | **requis** | Sous-réseaux privés DB (au moins deux AZ) du DB subnet group. |
| `security_group_ids` | `list(string)` | **requis** | Security Groups de l'instance RDS. |
| `engine_version` | `string` | `"16"` | Version majeure de PostgreSQL (la version mineure est choisie par AWS). |
| `instance_class` | `string` | `"db.t3.micro"` | Classe d'instance RDS. |
| `allocated_storage` | `number` | `20` | Stockage initial (Go). |
| `max_allocated_storage` | `number` | `0` | Plafond de l'extension automatique du stockage (Go, 0 = désactivée). |
| `db_name` | `string` | `"appdb"` | Nom de la base créée. |
| `master_username` | `string` | `"appadmin"` | Nom de l'utilisateur administrateur (le mot de passe est généré et stocké par AWS dans Secrets Manager). |
| `port` | `number` | `5432` | Port PostgreSQL. |
| `multi_az` | `bool` | `false` | Déploiement Multi-AZ (true en prod, false en dev/test pour les coûts). |
| `backup_retention_period` | `number` | `1` | Durée de rétention des sauvegardes automatiques (jours). |
| `skip_final_snapshot` | `bool` | `true` | Ne pas créer de snapshot final à la suppression (true en dev/test). |
| `deletion_protection` | `bool` | `false` | Protection contre la suppression (true en prod). |
| `apply_immediately` | `bool` | `true` | Appliquer les modifications immédiatement plutôt qu'à la fenêtre de maintenance. |

## Sorties

| Nom | Description |
|---|---|
| `db_instance_identifier` | Identifiant de l'instance RDS. |
| `db_endpoint` | Point de terminaison privé (hôte:port) de la base. |
| `db_name` | Nom de la base applicative. |
| `master_user_secret_arn` | ARN du secret Secrets Manager contenant le mot de passe administrateur (géré par AWS). |

## Tests

`terraform test` (fournisseur AWS simulé, sans identifiants) : voir `tests/`.

## Exigences

| Nom | Version |
|---|---|
| terraform | >= 1.10.0 |
| hashicorp/aws | ~> 5.0 |
