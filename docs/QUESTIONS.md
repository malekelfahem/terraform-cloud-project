# Questions et blocages

> Mise à jour 2026-11-30 23:55 : **Q1, Q2, Q3 résolues** (identifiants du lab configurés par toi dans
> `~/.aws/credentials`, dépôt rendu public avec ton accord, reviewers test/prod et protection de `main`
> activés, identifiants temporaires enregistrés dans les secrets GitHub avec ton accord).
>
> Mise à jour 2026-12-01 : démonstration dev terminée. Secrets GitHub temporaires **supprimés**.
> Seule action restante de ta part : les captures console (Q4).

## Q1 — ✅ RÉSOLU : accès AWS (AWS Academy Learner Lab)

Je ne peux pas utiliser le lien Canvas (`awsacademy.instructure.com`) : il exige ta connexion
personnelle, et aucun identifiant AWS n'est présent sur la machine. Tout ce qui ne dépend pas d'AWS
est fait. Pour débloquer :

1. Ouvre le cours → **Modules → Launch AWS Academy Learner Lab → Start Lab** (attendre le voyant vert).
2. **AWS Details → AWS CLI : Show** → copie le bloc `[default] aws_access_key_id=… aws_session_token=…`.
3. Colle-le dans `~/.aws/credentials` (crée le fichier ; ne le partage pas), puis :

```bash
export PATH=$HOME/.local/bin:$PATH
mkdir -p ~/.aws && printf '[default]\nregion = us-east-1\n' > ~/.aws/config
aws sts get-caller-identity        # doit afficher un ARN .../voclabs/...
```

4. Ensuite, soit tu me relances (« continue le projet, les identifiants AWS sont configurés »), soit tu lances toi-même :

```bash
cd ~/Bureau/teraform/terraform-cloud-project
export AWS_REGION=us-east-1 INSTANCE_PROFILE_NAME=LabInstanceProfile
scripts/run-dev-demo.sh                 # ≈ 25-30 min : bootstrap + dev + tous les tests, preuves dans docs/evidence/
# → faire les captures console de docs/CAPTURES_A_FAIRE.md pendant que dev tourne
scripts/set-github-aws-secrets.sh       # identifiants temporaires -> secrets GitHub (pipeline avec vrai plan)
gh workflow run terraform.yml -f environment=dev -f action=plan    # ou rouvrir/pousser une PR
scripts/destroy-and-audit.sh            # destroy dev + audit (OBLIGATOIRE après la démo)
```

Une session du lab dure ~4 h ; si elle expire pendant `apply`, relance le lab, recopie les
identifiants et relance la même commande (l'état est dans S3, Terraform reprend où il en était).

## Q2 — ✅ RÉSOLU : validation manuelle des environnements GitHub (reviewers)

Le dépôt est **privé** sur un compte GitHub gratuit : GitHub refuse les *required reviewers*
(test/prod) et la protection de la branche `main` (HTTP 422/403). Options :

- **Rendre le dépôt public** (il ne contient aucun secret, c'est vérifié par le pipeline) :
  `gh api -X PATCH repos/malekelfahem/terraform-cloud-project -f visibility=public`
  puis `scripts/github-protect.sh` (ajoute les reviewers et protège `main`) ;
- ou activer **GitHub Education / Pro** (gratuit pour les étudiants) puis `scripts/github-protect.sh`.

En attendant : `prod` ne peut être déployé que depuis `main` (règle de l'environnement + condition du job).

## Q3 — ✅ RÉSOLU (dépôt public) : accès de l'encadrant au dépôt

Livrable « dépôt accessible à l'encadrant » : `gh api -X PATCH repos/<dépôt> -f visibility=public` (voir Q2) ou
`gh api -X PUT repos/malekelfahem/terraform-cloud-project/collaborators/<login-encadrant> -f permission=read`.

## Q4 — Captures console

Je ne peux pas faire de captures de la console AWS. La liste exacte et le moment où les prendre sont
dans `docs/CAPTURES_A_FAIRE.md`. dev a été détruit après les tests. Pour le recréer le temps des captures (≈ 15 min, ≈ 0,05 $) :
`export AWS_REGION=us-east-1 INSTANCE_PROFILE_NAME=LabInstanceProfile; scripts/run-dev-demo.sh init plan deploy web`,
puis captures, puis `scripts/destroy-and-audit.sh`.

## Q5 — Région

Le prompt imposait `eu-west-1`, mais le Learner Lab n'autorise que `us-east-1`/`us-west-2` : le défaut
est `us-east-1`. Sur un compte standard : `export AWS_REGION=eu-west-1` (et `TF_VAR_aws_region`).
