# Estimation des coûts

Tarifs publics à la demande **us-east-1** (région imposée par AWS Academy), en USD, hors taxes,
relevés pour l'estimation (à revérifier dans l'AWS Pricing Calculator : ils évoluent). eu-west-1 est
environ 5 à 10 % plus cher.

## Ressources facturées

| Ressource | Tarif unitaire | dev | test | prod |
|---|---|---|---|---|
| NAT Gateway | 0,045 $/h + 0,045 $/Go traité | 1 → 0,045 $/h | 1 → 0,045 $/h | 2 → 0,090 $/h |
| IPv4 publique (EIP NAT + 2 IP de l'ALB) | 0,005 $/h par IP | 3 → 0,015 $/h | 3 → 0,015 $/h | 4 → 0,020 $/h |
| Application Load Balancer | 0,0225 $/h + 0,008 $/LCU-h | 0,023 $/h | 0,023 $/h | 0,023 $/h |
| EC2 t3.micro | 0,0104 $/h | 2 → 0,021 $/h | 2 → 0,021 $/h | 2 → 0,021 $/h |
| EBS gp3 (8 Go/instance) | 0,08 $/Go-mois | 0,002 $/h | 0,002 $/h | 0,002 $/h |
| RDS PostgreSQL db.t3.micro | 0,018 $/h (Single-AZ), 0,036 $/h (Multi-AZ) | 0,018 $/h | 0,018 $/h | 0,036 $/h |
| Stockage RDS gp3 20 Go | 0,115 $/Go-mois (×2 en Multi-AZ) | 0,003 $/h | 0,003 $/h | 0,006 $/h |
| Secrets Manager (secret RDS) | 0,40 $/secret-mois | 0,001 $/h | 0,001 $/h | 0,001 $/h |
| S3 (projet + état), requêtes | 0,023 $/Go-mois | ≈ 0 | ≈ 0 | ≈ 0 |
| CloudWatch (alarmes du scaling) | 0,10 $/alarme-mois (2 alarmes) | ≈ 0 | ≈ 0 | ≈ 0 |
| **Total (hors trafic)** | | **≈ 0,13 $/h** | **≈ 0,13 $/h** | **≈ 0,20 $/h** |
| **Par jour (24 h)** | | **≈ 3,1 $** | **≈ 3,1 $** | **≈ 4,8 $** |
| **Par mois (730 h)** | | ≈ 93 $ | ≈ 93 $ | ≈ 145 $ |

Ressources gratuites ou quasi gratuites : VPC, sous-réseaux, tables de routage, Internet Gateway,
Security Groups, rôles IAM, Launch Template, Auto Scaling Group, Target Group, bucket d'état
(quelques Ko, < 0,01 $/mois).

## Postes les plus coûteux et mesures

1. **NAT Gateway** (≈ 35-45 % du total) : une seule NAT en dev/test ; deux seulement en prod pour la haute disponibilité.
2. **ALB** : unique par environnement ; détruit avec l'environnement.
3. **RDS** : `db.t3.micro`, Single-AZ en dev/test, pas de Performance Insights, pas de stockage auto-extensible.
4. **IPv4 publiques** : facturées depuis 2024 ; les instances n'en ont aucune (sous-réseaux privés).

## Règles appliquées

- **prod n'est jamais appliqué** dans ce projet (`plan` uniquement) ; dev est détruit dès la fin des tests.
- Une démonstration complète (apply ≈ 15 min + tests + captures ≈ 1 h + destroy ≈ 10 min) coûte **≈ 0,20 à 0,30 $**.
- Alerte budgétaire : AWS Budgets n'est pas disponible dans AWS Academy Learner Lab (le lab applique son propre plafond de crédits) ; sur un compte standard :
  `aws budgets create-budget --account-id <id> --budget '{"BudgetName":"cloud5-10usd","BudgetLimit":{"Amount":"10","Unit":"USD"},"TimeUnit":"MONTHLY","BudgetType":"COST"}' --notifications-with-subscribers '[{"Notification":{"NotificationType":"ACTUAL","ComparisonOperator":"GREATER_THAN","Threshold":80},"Subscribers":[{"SubscriptionType":"EMAIL","Address":"<email>"}]}]'`
- Audit après destruction : `scripts/audit-cleanup.sh` (aucune NAT, ALB, RDS, EIP ni instance `Project=cloud5`).

## Coût réel observé

- dev a existé du 30/11/2026 à 23:46 (début de l'apply) au 01/12/2026 à 10:43 (fin du destroy), soit ≈ 11 h.
  Le déploiement et les tests n'ont pris que ≈ 25 min : la session du lab a expiré avant la destruction (PROBLEMES P20).
- Estimation haute : 11 h × 0,13 $/h ≈ **1,4 $**, avec les prix publics us-east-1 et tous les postes facturés en continu.
- test et prod n'ont jamais été appliqués : 0 $. Le bucket d'état conservé coûte moins de 0,01 $/mois.
- Le Learner Lab n'expose pas Cost Explorer. Le crédit réellement consommé s'affiche sur la page du lab
  (« Used $x of $y »), avec quelques heures de décalage.
