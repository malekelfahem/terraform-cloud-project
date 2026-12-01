# Captures à faire (console AWS et GitHub)

Les captures **terminal** sont déjà fournies sous forme de journaux dans `docs/evidence/` (on peut
les afficher avec `cat` et les capturer, ou les insérer tels quels dans le rapport).

## Quand ?

dev a été détruit après les tests pour éviter les coûts. Pour les captures **console** (C1 à C11 et C12),
il faut le recréer pendant une session du lab, soit ≈ 15 min d'attente et ≈ 0,05 $ :

```bash
cd ~/Bureau/teraform/terraform-cloud-project
export AWS_REGION=us-east-1 INSTANCE_PROFILE_NAME=LabInstanceProfile
scripts/run-dev-demo.sh init plan deploy web     # recrée dev (le backend existe déjà)
# … captures C1 à C12 …
scripts/destroy-and-audit.sh                      # OBLIGATOIRE ensuite
```

Les captures **GitHub** (C14 à C16) ne demandent ni AWS ni dev :
- C14-C15 : PR #8 (https://github.com/malekelfahem/terraform-cloud-project/pull/8), onglet *Checks* et commentaires « Terraform plan ».
- C16 : *Settings → Environments*. Pour l'écran « Review deployments / Waiting », lancer
  `gh workflow run terraform.yml -f environment=test -f action=apply`, faire la capture **sans approuver**,
  puis annuler avec `gh run cancel <id>`. Sans identifiants AWS, rien ne peut être déployé.

Les captures **terminal** (C13, C17) se font à partir des journaux `docs/evidence/`.

Console : se connecter via le Learner Lab (bouton **AWS** quand le voyant est vert), région **us-east-1**.

## Liste

| # | Écran | Où | Ce qui doit être visible |
|---|---|---|---|
| C1 | **VPC** | VPC → Your VPCs → `cloud5-dev-vpc` | CIDR 10.20.0.0/16, tags Project/Environment/Owner/ManagedBy |
| C2 | **Sous-réseaux** | VPC → Subnets, filtre `cloud5-dev` | 6 sous-réseaux : public/app/db × 2 AZ avec leurs CIDR (10.20.1/2/11/12/21/22.0/24) |
| C3 | **Routage + NAT** | VPC → Route tables / NAT gateways | Table app → NAT, table publique → IGW, table DB sans route Internet ; NAT *Available* |
| C4 | **Load Balancer** | EC2 → Load Balancers → `cloud5-dev-alb` | *Active*, internet-facing, 2 AZ, DNS name, listener HTTP:80 |
| C5 | **Target Group sain** | EC2 → Target Groups → `cloud5-dev-tg` → Targets | 2 cibles **healthy** dans 2 AZ différentes |
| C6 | **Auto Scaling Group** | EC2 → Auto Scaling Groups → `cloud5-dev-asg` | Desired 2 / Min 2 / Max 4, 2 AZ ; onglet *Instance management* (2 InService) ; onglet *Activity* (remplacement après le test de panne) |
| C7 | **Instances** | EC2 → Instances, filtre `cloud5-dev-app` | 2 instances *running*, pas d'IP publique, AZ différentes, IMDSv2 *required* |
| C8 | **RDS** | RDS → Databases → `cloud5-dev-db` → Connectivity & security | *Publicly accessible : No*, VPC/subnet group `cloud5-dev-db-subnets` (sous-réseaux DB privés), SG `cloud5-dev-db-sg`, *Encryption : Enabled* |
| C9 | **Security Group DB** | EC2 → Security Groups → `cloud5-dev-db-sg` → Inbound | 5432 uniquement depuis `cloud5-dev-app-sg` |
| C10 | **Backend distant** | S3 → `cloud5-tfstate-<compte>-us-east-1` | Objet `dev/terraform.tfstate`, onglet Properties : *Bucket Versioning Enabled*, *Default encryption SSE-KMS* ; onglet Permissions : *Block all public access On* + bucket policy |
| C11 | **Bucket du projet** | S3 → `cloud5-dev-assets-<compte>` | Versioning, chiffrement, Block Public Access, règles de cycle de vie, dossier `logs/alb/` |
| C12 | **Page Web** | Navigateur → URL `alb_url` (`terraform -chdir=environments/dev output -raw alb_url`) | « Terraform Cloud Project », Host, Instance ID, AZ — **2 captures** après actualisation montrant 2 instances/AZ différentes |
| C13 | **Test de panne** | Terminal `cat docs/evidence/23-failover-continuity.txt` + console ASG *Activity* | Service toujours en HTTP 200, puis nouvelle instance lancée |
| C14 | **GitHub Actions vert** | GitHub → Actions → run *Terraform* d'une PR | Jobs Qualité + Plan (dev/test/prod) verts, résumé avec « Plan: N to add » |
| C15 | **Plan dans la PR** | GitHub → Pull request → commentaire « Terraform plan — dev » | Plan lisible |
| C16 | **Environnements GitHub** | Settings → Environments | dev, test, prod (règles de protection / branche main) |
| C17 | **Destruction** | Terminal `cat docs/evidence/40-dev-destroy.txt` et `42-audit-cleanup.txt` | « Destroy complete! » et « aucune ressource facturable restante » |
