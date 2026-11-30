# Bootstrap — backend distant et identité du pipeline

Petite configuration **séparée**, exécutée **une seule fois** avant les environnements (le bucket
d'état doit exister avant le `terraform init` de `dev`/`test`/`prod`).

## Ce qui est créé

| Ressource | Rôle | Sécurité |
|---|---|---|
| Bucket S3 `cloud5-tfstate-<compte>-<région>` | État Terraform de dev/test/prod (`<env>/terraform.tfstate`) | Versioning, SSE-KMS (`aws/s3`) + Bucket Key, Block Public Access total, ACL désactivées, TLS obligatoire, **accès refusé à tout principal hors liste** (compte racine, identité qui a lancé le bootstrap, rôles du pipeline, `admin_principal_arns`), `prevent_destroy` |
| Fournisseur OIDC `token.actions.githubusercontent.com` | Fédération GitHub Actions → AWS, sans clé d'accès | Audience `sts.amazonaws.com` |
| Rôle `cloud5-github-plan` | `terraform plan` dans les Pull Requests | `ReadOnlyAccess` + lecture/écriture de l'état et du verrou uniquement ; assumable seulement par `repo:<propriétaire>/terraform-cloud-project:*` |
| Rôle `cloud5-github-apply` | `terraform apply` | Assumable **uniquement** depuis les GitHub Environments `dev`/`test`/`prod` (approbation manuelle) ; droits limités aux services du projet, à la région, aux buckets `cloud5-*-assets-*` et aux rôles `cloud5-*-instance-role` |

Le verrouillage utilise `use_lockfile = true` (fichier `terraform.tfstate.tflock` dans le bucket, Terraform ≥ 1.10) : pas de table DynamoDB.

## Utilisation

```bash
cd bootstrap
cp terraform.tfvars.example terraform.tfvars   # adapter (fichier ignoré par Git)
terraform init
terraform plan -out=tfplan
terraform apply tfplan
terraform output
```

Puis, pour chaque environnement :

```bash
terraform -chdir=environments/dev init \
  -backend-config="bucket=$(terraform -chdir=bootstrap output -raw state_bucket_name)" \
  -backend-config="region=$(terraform -chdir=bootstrap output -raw aws_region)"
```

## AWS Academy Learner Lab

Le Learner Lab interdit `iam:CreateRole` et `iam:CreateOpenIDConnectProvider` : mettre
`enable_github_oidc = false` et `bucket_creation_method = "cli"` (la SCP du lab refuse la lecture
Object Lock que la ressource `aws_s3_bucket` effectue toujours : le bucket est créé par l'AWS CLI,
sa configuration de sécurité reste en Terraform). Seul le bucket d'état est créé ; le pipeline s'authentifie alors avec
les identifiants **temporaires** du lab stockés dans les secrets GitHub (voir README principal).

## État du bootstrap

L'état de cette configuration reste **local** (`bootstrap/terraform.tfstate`, ignoré par Git) : il
ne contient aucun secret. En cas de perte : `terraform import aws_s3_bucket.state <nom-du-bucket>`
(et les ressources associées).

## Suppression

Le bucket est protégé par `prevent_destroy`. Le supprimer volontairement : retirer ce bloc, vider
toutes les versions d'objets, puis `terraform destroy`. Coût quand il est conservé : quelques
centimes par mois.
