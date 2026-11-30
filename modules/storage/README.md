# Module `storage`

Bucket S3 du projet (ressources applicatives et journaux).

## Points clés

- Nom : `<projet>-<env>-assets-<suffixe>` (suffixe = ID de compte pour l'unicité mondiale).
- **Versioning**, chiffrement **SSE-S3 (AES256)** — seul mode accepté par les access logs ALB.
- **Block Public Access** total + `BucketOwnerEnforced` (ACL désactivées).
- Policy : refus de tout accès non TLS ; écriture des access logs ALB limitée à `logs/alb/AWSLogs/<compte>/`.
- Cycle de vie : `logs/` → STANDARD_IA à 30 j, suppression à 90 j ; anciennes versions supprimées après N jours ; uploads multipart incomplets annulés à 7 j.

## Mode AWS Academy (`bucket_creation_method = "cli"`)

La SCP du Learner Lab refuse `s3:GetBucketObjectLockConfiguration`, que le fournisseur AWS lit après
chaque création de `aws_s3_bucket` (erreur bloquante). En mode `cli`, le bucket est créé et supprimé
par `scripts/s3-bucket.sh` (`terraform_data` + `local-exec`, idempotent, AWS CLI requise) ; toutes
les autres ressources (versioning, chiffrement, Block Public Access, cycle de vie, policy) restent
gérées par Terraform.

## Exemple

```hcl
module "storage" {
  source = "../../modules/storage"

  name_prefix   = "cloud5-dev"
  bucket_suffix = data.aws_caller_identity.current.account_id
  force_destroy = true
}
```

## Entrées

| Nom | Type | Défaut | Description |
|---|---|---|---|
| `name_prefix` | `string` | **requis** | Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev). |
| `bucket_suffix` | `string` | **requis** | Suffixe garantissant l'unicité mondiale du nom du bucket (ex. ID de compte AWS). |
| `force_destroy` | `bool` | `false` | Autorise la suppression du bucket non vide lors du destroy (true en dev/test, false en prod). |
| `log_transition_days` | `number` | `30` | Nombre de jours avant le passage des journaux (préfixe logs/) en STANDARD_IA. |
| `log_expiration_days` | `number` | `90` | Nombre de jours de conservation des journaux (préfixe logs/). |
| `noncurrent_version_expiration_days` | `number` | `30` | Nombre de jours de conservation des anciennes versions d'objets. |
| `enable_alb_log_delivery` | `bool` | `true` | Ajoute à la policy du bucket l'autorisation d'écriture des access logs de l'ALB (préfixe logs/alb/). |
| `bucket_creation_method` | `string` | `"terraform"` | « terraform » : ressource aws_s3_bucket ; « cli » : création/suppression par l'AWS CLI (AWS Academy). |
| `tags` | `map(string)` | `{}` | Tags du bucket en mode « cli ». |

## Sorties

| Nom | Description |
|---|---|
| `bucket_id` | Nom du bucket S3. |
| `bucket_arn` | ARN du bucket S3 (utilisé pour la policy IAM des instances). |
| `alb_log_prefix` | Préfixe des access logs de l'ALB dans le bucket. |

## Tests

`terraform test` (fournisseur AWS simulé, sans identifiants) : voir `tests/`.

## Exigences

| Nom | Version |
|---|---|
| terraform | >= 1.10.0 |
| hashicorp/aws | ~> 5.0 |
