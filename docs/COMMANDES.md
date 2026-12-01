# Les 10 commandes principales du projet

```bash
# 1. Vérifier l'identité AWS utilisée (aucun secret affiché)
aws sts get-caller-identity

# 2. Créer le backend distant (une fois) — AWS Academy : ajouter -var="enable_github_oidc=false" -var="bucket_creation_method=cli"
terraform -chdir=bootstrap init && terraform -chdir=bootstrap apply -var="aws_region=us-east-1"

# 3. Initialiser un environnement sur le backend S3 (état séparé dev/test/prod)
terraform -chdir=environments/dev init -backend-config="bucket=$(terraform -chdir=bootstrap output -raw state_bucket_name)" -backend-config="region=us-east-1"

# 4. Contrôle de format de tout le dépôt
terraform fmt -check -recursive

# 5. Validation
terraform -chdir=environments/dev validate

# 6. Plan enregistré + version lisible
terraform -chdir=environments/dev plan -input=false -out=tfplan && terraform -chdir=environments/dev show -no-color tfplan > plan.txt

# 7. Application du plan validé
terraform -chdir=environments/dev apply tfplan

# 8. URL de l'application et test de répartition
for i in $(seq 1 20); do curl -s "$(terraform -chdir=environments/dev output -raw alb_url)" | grep -o 'i-[0-9a-f]*'; done | sort | uniq -c

# 9. Pipeline manuel (plan ou apply) depuis GitHub
gh workflow run terraform.yml -f environment=dev -f action=plan

# 10. Destruction et audit des coûts
terraform -chdir=environments/dev destroy && scripts/audit-cleanup.sh
```

AWS Academy : exporter d'abord `AWS_REGION=us-east-1 INSTANCE_PROFILE_NAME=LabInstanceProfile`. Les scripts en déduisent
`TF_VAR_existing_instance_profile_name` et `TF_VAR_s3_bucket_creation_method=cli`.

Raccourcis : `scripts/run-dev-demo.sh` (démonstration complète avec preuves) et
`scripts/destroy-and-audit.sh` (destruction + audit).
