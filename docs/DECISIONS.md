# Décisions techniques

| # | Décision | Raison |
|---|---|---|
| D1 | `required_version = ">= 1.10.0"` (au lieu de 1.6.0 dans le sujet) | `use_lockfile = true` (verrou natif S3, sans DynamoDB) n'existe qu'à partir de Terraform 1.10. |
| D2 | Une seule région, paramétrée par `aws_region` (y compris le backend, via `-backend-config`), **défaut `us-east-1`** | Le sujet mélange eu-west-1 et eu-west-3 ; le compte fourni (AWS Academy) n autorise que us-east-1/us-west-2. Sur un compte standard : `eu-west-1`. |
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
| D13 | CIDR distincts par environnement : dev 10.20.0.0/16 (plan du sujet), test 10.30.0.0/16, prod 10.40.0.0/16 ; /24 dérivés par `cidrsubnet` | Pas de chevauchement (peering/VPN futurs possibles) ; dev reproduit exactement le tableau du sujet. |
| D14 | Deux rôles CI : `plan` (ReadOnlyAccess + état) et `apply` (droits de déploiement, assumable seulement depuis un GitHub Environment) | Une Pull Request ne peut jamais modifier l'infrastructure ; moindre privilège. |
| D15 | Environnements GitHub `dev` (sans approbation), `test`/`prod` (reviewers) ; `prod` limité à `main` | Tableau §17 du sujet (dev « validation légère », test « après revue », prod « validation manuelle obligatoire »). Reviewers actifs depuis que le dépôt est public (PROBLEMES P9). |
| D16 | État du bootstrap conservé en local (non versionné) | Problème de l'œuf et de la poule ; il ne contient aucun secret et se réimporte. |
| D17 | Bootstrap conservé après la destruction de dev/test | Coût < 0,01 $/mois ; conserve l'historique versionné des états (preuve « backend distant »). |
| D18 | `desired_capacity` ignoré par Terraform après création (`ignore_changes`) | Permet le test manuel d'auto scaling et les décisions de la politique de scaling sans dérive signalée. |
| D19 | Test de panne par `aws ec2 terminate-instances` (et non `stop`) | Cas le plus franc : l'instance disparaît, le health check ELB la retire et l'ASG la remplace. |
| D20 | `bucket_creation_method` (`terraform` par défaut, `cli` sur AWS Academy) pour le bucket d'état et le bucket du projet | La SCP du Learner Lab rend la ressource `aws_s3_bucket` inutilisable (PROBLEMES P16) ; la sécurité du bucket reste entièrement décrite en Terraform. |
| D21 | ARN de l'administrateur du bucket d'état déduit de l'identité STS, sans appel IAM | `iam:GetRole` interdit dans AWS Academy (PROBLEMES P15). |
| D22 | Dépôt GitHub public | Requis sur le plan gratuit pour les *required reviewers* et la protection de `main`. Il permet aussi à l'encadrant d'accéder au dépôt. Aucun secret, état ni tfvars n'y est versionné (contrôle du pipeline + `evidence/50-final-checks.txt`). |
| D23 | Identifiants temporaires du lab dans les secrets GitHub uniquement pour la démonstration, supprimés ensuite | Pas d'OIDC dans AWS Academy. Ces identifiants expirent au bout de 4 h, et leur suppression laisse le pipeline en mode fmt/validate/test. Les variables non sensibles (région, bucket d'état, profil) sont conservées (`evidence/37-github-cleanup.txt`). |
