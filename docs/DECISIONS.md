# Décisions techniques

| # | Décision | Raison |
|---|---|---|
| D1 | `required_version = ">= 1.10.0"` (au lieu de 1.6.0 dans le sujet) | `use_lockfile = true` (verrou natif S3, sans DynamoDB) n'existe qu'à partir de Terraform 1.10. |
| D2 | Une seule région, paramétrée par `aws_region` (y compris le backend, via `-backend-config`) | Le sujet mélange eu-west-1 et eu-west-3 ; on uniformise. |
| D3 | Terraform et AWS CLI installés dans `~/.local/bin` (sans sudo) | `sudo` demande un mot de passe interactif, indisponible pendant le travail autonome. |
| D4 | Compte AWS = **AWS Academy Learner Lab** : région `us-east-1`, pas de création de rôle IAM ni de fournisseur OIDC, pas d'AWS Budgets, identifiants temporaires (~4 h). | Restrictions connues du Learner Lab. Le code fonctionne dans les deux cas : `existing_instance_profile_name = "LabInstanceProfile"` (Learner Lab) ou rôle « moindre privilège » créé par Terraform (compte standard) ; OIDC activable par `enable_github_oidc`. |
| D5 | Backend en configuration partielle (`backend.tf` + `-backend-config=bucket=… -backend-config=region=…`) | Le nom du bucket contient l'ID de compte (non connu à l'avance, différent selon le compte) ; aucune valeur propre au compte n'est figée dans Git. |
| D6 | Valeurs propres à chaque environnement placées en `default` dans `environments/<env>/variables.tf` ; `terraform.tfvars.example` pour les surcharges locales | `*.tfvars` est ignoré par Git (exigence) ; le pipeline doit pouvoir faire un `plan` sans fichier local. |
| D7 | `dnf` au lieu de `yum` dans le `user_data` ; pas de `dnf update -y` | Amazon Linux 2023 ; AMI déjà à jour via le paramètre SSM « latest », démarrage plus rapide (health check). |
| D8 | Sous-réseaux DB sans route vers Internet (table de routage isolée) | La base n'a aucun besoin de sortie ; réduit la surface d'attaque. |
| D9 | HTTPS non activé par défaut (`certificate_arn = null`) | Pas de nom de domaine ni de certificat ACM disponible ; le module accepte un ARN de certificat (listener 443 + redirection 80→443). |
| D10 | ALB access logs envoyés dans le bucket S3 du projet (`logs/alb/`), chiffrement SSE-S3 (AES256) | Donne un usage concret « journaux » au bucket ; les logs ALB n'acceptent pas SSE-KMS. |
| D11 | Pipeline : OIDC si la variable de dépôt `AWS_PLAN_ROLE_ARN` est définie, sinon secrets GitHub (`AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY`/`AWS_SESSION_TOKEN`) | Le Learner Lab interdit la création du fournisseur OIDC ; le sujet autorise « à défaut, le coffre sécurisé de la plateforme CI/CD ». Identifiants temporaires (4 h) → pas de clé longue durée. |
| D12 | Dépôt dans le sous-dossier `terraform-cloud-project/` | Correspond à l'arborescence exigée par le sujet. |
