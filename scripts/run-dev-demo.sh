#!/usr/bin/env bash
# Démonstration complète de l'environnement dev avec preuves dans docs/evidence/.
#
# Usage : scripts/run-dev-demo.sh [étape...]
#   étapes : identity bootstrap init plan deploy web distribution failover scaling dbsec backend plans
#   sans argument : toutes les étapes dans l'ordre.
#
# Variables : AWS_REGION (défaut us-east-1), INSTANCE_PROFILE_NAME (AWS Academy : LabInstanceProfile)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.local/bin:$PATH"
export AWS_REGION="${AWS_REGION:-us-east-1}" AWS_DEFAULT_REGION="${AWS_REGION:-us-east-1}"
export TF_IN_AUTOMATION=1
export TF_VAR_aws_region="$AWS_REGION"
# Mode AWS Academy (INSTANCE_PROFILE_NAME défini) : profil d'instance du lab + buckets créés par la CLI.
if [[ -n "${INSTANCE_PROFILE_NAME:-}" ]]; then
  export TF_VAR_existing_instance_profile_name="$INSTANCE_PROFILE_NAME"
  export TF_VAR_s3_bucket_creation_method=cli
fi
LOG="$ROOT/scripts/log-cmd.sh"
DEV="environments/dev"

out() { terraform -chdir="$DEV" output -raw "$1"; }

load_outputs() {
  ALB_URL="$(out alb_url)"; ASG="$(out autoscaling_group_name)"; TG="$(out target_group_arn)"
  DB_ID="$(out db_instance_identifier)"; DB_ENDPOINT="$(out db_endpoint)"
  export ALB_URL ASG TG DB_ID DB_ENDPOINT
}

state_bucket() {
  terraform -chdir=bootstrap output -raw state_bucket_name 2>/dev/null
}

wait_healthy() { # $1 = nombre de cibles saines attendues
  local want="$1" n=0
  for _ in $(seq 1 60); do
    n=$(aws elbv2 describe-target-health --target-group-arn "$TG" \
      --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" --output text)
    [[ "$n" -ge "$want" ]] && return 0
    sleep 15
  done
  echo "Délai dépassé : $n cible(s) saine(s) sur $want" >&2
  return 1
}

step_identity() {
  $LOG 10-aws-identity 'aws sts get-caller-identity --query "{Account:Account,Arn:Arn}" --output table && aws configure list | grep -E "region|access_key" | sed -E "s/[A-Z0-9]{12}([A-Z0-9]{4})/************\1/"'
}

step_bootstrap() {
  local args=(-var "aws_region=$AWS_REGION")
  [[ -n "${INSTANCE_PROFILE_NAME:-}" ]] && args+=(-var "enable_github_oidc=false" -var "bucket_creation_method=cli")
  $LOG 11-bootstrap-init "terraform -chdir=bootstrap init -input=false -no-color"
  $LOG 12-bootstrap-apply "terraform -chdir=bootstrap apply -auto-approve -input=false -no-color ${args[*]}"
  $LOG 13-bootstrap-output "terraform -chdir=bootstrap output -no-color"
}

step_init() {
  local b; b="$(state_bucket)"
  $LOG 14-dev-init "terraform -chdir=$DEV init -input=false -no-color -reconfigure -backend-config=bucket=$b -backend-config=region=$AWS_REGION"
  $LOG 15-fmt-validate "terraform fmt -check -recursive && echo 'fmt : aucune différence' && terraform -chdir=$DEV validate -no-color"
}

step_plan() {
  $LOG 16-dev-plan "terraform -chdir=$DEV plan -input=false -no-color -out=tfplan"
}

step_deploy() {
  $LOG 17-dev-apply "terraform -chdir=$DEV apply -input=false -no-color -auto-approve tfplan"
  $LOG 18-dev-output "terraform -chdir=$DEV output -no-color"
}

step_web() {
  load_outputs
  echo "Attente de 2 cibles saines dans le Target Group…"
  wait_healthy 2
  $LOG 19-target-health "aws elbv2 describe-target-health --target-group-arn $TG --query 'TargetHealthDescriptions[].{Instance:Target.Id,Port:Target.Port,State:TargetHealth.State}' --output table"
  $LOG 20-web-access "curl -sS -i --max-time 10 $ALB_URL/"
}

step_distribution() {
  load_outputs
  $LOG 21-distribution "for i in \$(seq 1 20); do curl -s --max-time 5 $ALB_URL/ | grep -oE 'i-[0-9a-f]{8,17}|(us|eu)-[a-z]+-[0-9][a-z]' | paste -sd' '; done | sort | uniq -c && echo && aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $ASG --query 'AutoScalingGroups[0].Instances[].{Instance:InstanceId,AZ:AvailabilityZone,State:LifecycleState,Health:HealthStatus}' --output table"
}

step_failover() {
  load_outputs
  local victim
  victim=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG" \
    --query "AutoScalingGroups[0].Instances[?LifecycleState=='InService'].InstanceId | [0]" --output text)
  export VICTIM="$victim"
  $LOG 22-failover-terminate "echo 'Instance arrêtée : $victim'; aws ec2 terminate-instances --instance-ids $victim --query 'TerminatingInstances[].{Id:InstanceId,From:PreviousState.Name,To:CurrentState.Name}' --output table"
  $LOG 23-failover-continuity "ok=0; ko=0; for i in \$(seq 1 40); do r=\$(curl -s -o /tmp/cloud5-page -w '%{http_code}' --max-time 5 $ALB_URL/); id=\$(grep -oE 'i-[0-9a-f]{8,17}' /tmp/cloud5-page | head -1); echo \"\$(date +%T) HTTP \$r \$id\"; if [ \"\$r\" = 200 ]; then ok=\$((ok+1)); else ko=\$((ko+1)); fi; sleep 3; done; echo; echo \"Réussites : \$ok / 40 — échecs : \$ko\""
  echo "Attente du remplacement par l'ASG…"
  sleep 60
  wait_healthy 2
  $LOG 24-failover-replaced "aws autoscaling describe-scaling-activities --auto-scaling-group-name $ASG --max-items 4 --query 'Activities[].{Debut:StartTime,Statut:StatusCode,Description:Description}' --output table && aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $ASG --query 'AutoScalingGroups[0].Instances[].{Instance:InstanceId,AZ:AvailabilityZone,State:LifecycleState,Health:HealthStatus}' --output table && aws elbv2 describe-target-health --target-group-arn $TG --query 'TargetHealthDescriptions[].{Instance:Target.Id,State:TargetHealth.State}' --output table"
}

step_scaling() {
  load_outputs
  $LOG 25-scaling-up "aws autoscaling set-desired-capacity --auto-scaling-group-name $ASG --desired-capacity 3 && echo 'Capacité souhaitée : 3' && sleep 90 && aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $ASG --query 'AutoScalingGroups[0].{Min:MinSize,Max:MaxSize,Desired:DesiredCapacity,Instances:length(Instances)}' --output table"
  wait_healthy 3
  $LOG 26-scaling-3-healthy "aws elbv2 describe-target-health --target-group-arn $TG --query 'TargetHealthDescriptions[].{Instance:Target.Id,State:TargetHealth.State}' --output table"
  $LOG 27-scaling-down "aws autoscaling set-desired-capacity --auto-scaling-group-name $ASG --desired-capacity 2 && echo 'Capacité souhaitée : 2' && sleep 120 && aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $ASG --query 'AutoScalingGroups[0].{Desired:DesiredCapacity,Instances:Instances[].[InstanceId,LifecycleState]}' --output json"
}

step_dbsec() {
  load_outputs
  local host="${DB_ENDPOINT%%:*}"
  export DB_HOST="$host"
  $LOG 28-db-from-internet "echo \"Résolution DNS de $host :\"; getent hosts $host || true; echo; echo 'Tentative de connexion TCP 5432 depuis ce poste (Internet), délai 10 s :'; if timeout 10 bash -c '</dev/tcp/$host/5432' 2>/dev/null; then echo 'CONNEXION ÉTABLIE (anomalie)'; exit 1; else echo 'ÉCHEC / TIMEOUT : base injoignable depuis Internet (attendu)'; fi"
  $LOG 29-db-config "aws rds describe-db-instances --db-instance-identifier $DB_ID --query 'DBInstances[0].{PubliclyAccessible:PubliclyAccessible,StorageEncrypted:StorageEncrypted,MultiAZ:MultiAZ,Engine:Engine,Version:EngineVersion,Class:DBInstanceClass,SubnetGroup:DBSubnetGroup.DBSubnetGroupName,Subnets:DBSubnetGroup.Subnets[].SubnetIdentifier,SecretManaged:MasterUserSecret.SecretStatus}' --output json"
  $LOG 30-db-security-group "SG=\$(terraform -chdir=$DEV output -json security_group_ids | jq -r .db); APP=\$(terraform -chdir=$DEV output -json security_group_ids | jq -r .app); echo \"SG DB = \$SG ; SG App = \$APP\"; aws ec2 describe-security-group-rules --filters Name=group-id,Values=\$SG --query 'SecurityGroupRules[].{Sortant:IsEgress,Proto:IpProtocol,De:FromPort,A:ToPort,Source:ReferencedGroupInfo.GroupId,CIDR:CidrIpv4}' --output table"
  $LOG 31-app-security-group "SG=\$(terraform -chdir=$DEV output -json security_group_ids | jq -r .app); aws ec2 describe-security-group-rules --filters Name=group-id,Values=\$SG --query 'SecurityGroupRules[].{Sortant:IsEgress,Proto:IpProtocol,De:FromPort,A:ToPort,Source:ReferencedGroupInfo.GroupId,CIDR:CidrIpv4}' --output table && echo 'Aucune règle port 22 :' && aws ec2 describe-security-group-rules --filters Name=group-id,Values=\$SG --query 'SecurityGroupRules[?FromPort==\`22\`]' --output text | wc -l"
}

step_backend() {
  local b; b="$(state_bucket)"
  $LOG 32-backend-state "aws s3api list-objects-v2 --bucket $b --query 'Contents[].{Key:Key,Taille:Size,Modifie:LastModified}' --output table && aws s3api get-bucket-versioning --bucket $b && aws s3api get-bucket-encryption --bucket $b && aws s3api get-public-access-block --bucket $b && aws s3api list-object-versions --bucket $b --prefix dev/ --query 'Versions[].{Key:Key,Version:VersionId,Courante:IsLatest}' --output table"
}

step_plans() {
  local b; b="$(state_bucket)"
  for e in test prod; do
    $LOG "33-$e-plan" "terraform -chdir=environments/$e init -input=false -no-color -reconfigure -backend-config=bucket=$b -backend-config=region=$AWS_REGION >/dev/null && terraform -chdir=environments/$e validate -no-color && terraform -chdir=environments/$e plan -input=false -no-color -lock=false"
  done
}

ALL=(identity bootstrap init plan deploy web distribution failover scaling dbsec backend plans)
STEPS=("${@:-${ALL[@]}}")
for s in "${STEPS[@]}"; do
  echo "================ étape : $s ================"
  "step_$s"
done
