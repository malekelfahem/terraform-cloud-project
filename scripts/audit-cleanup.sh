#!/usr/bin/env bash
# Vérifie qu'aucune ressource facturable du projet ne subsiste (après terraform destroy).
# Usage : scripts/audit-cleanup.sh            (code retour 1 si une ressource est trouvée)
set -uo pipefail
export AWS_REGION="${AWS_REGION:-us-east-1}" AWS_DEFAULT_REGION="${AWS_REGION:-us-east-1}"
PROJECT="${PROJECT:-cloud5}"
found=0

check() { # $1 = libellé, $2 = commande (doit afficher une ligne par ressource)
  local res
  res="$(bash -c "$2" 2>&1 | grep -v '^None$' | sed '/^\s*$/d')"
  if [[ -z "$res" ]]; then
    printf '%-38s OK (aucune)\n' "$1"
  else
    printf '%-38s RESTANT :\n%s\n' "$1" "$res"
    found=1
  fi
}

echo "Audit des ressources Project=$PROJECT — région $AWS_REGION — $(date '+%F %T')"
check "NAT Gateways (actives)" "aws ec2 describe-nat-gateways --filter Name=tag:Project,Values=$PROJECT Name=state,Values=pending,available,deleting --query 'NatGateways[].NatGatewayId' --output text"
check "Elastic IPs" "aws ec2 describe-addresses --filters Name=tag:Project,Values=$PROJECT --query 'Addresses[].PublicIp' --output text"
check "Load Balancers ($PROJECT-*)" "aws elbv2 describe-load-balancers --query \"LoadBalancers[?starts_with(LoadBalancerName, '$PROJECT-')].LoadBalancerName\" --output text"
check "Instances EC2 (non terminées)" "aws ec2 describe-instances --filters Name=tag:Project,Values=$PROJECT Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text"
check "Auto Scaling Groups" "aws autoscaling describe-auto-scaling-groups --query \"AutoScalingGroups[?starts_with(AutoScalingGroupName, '$PROJECT-')].AutoScalingGroupName\" --output text"
check "Instances RDS" "aws rds describe-db-instances --query \"DBInstances[?starts_with(DBInstanceIdentifier, '$PROJECT-')].DBInstanceIdentifier\" --output text"
check "Snapshots RDS manuels" "aws rds describe-db-snapshots --snapshot-type manual --query \"DBSnapshots[?starts_with(DBSnapshotIdentifier, '$PROJECT-')].DBSnapshotIdentifier\" --output text"
check "Volumes EBS" "aws ec2 describe-volumes --filters Name=tag:Project,Values=$PROJECT --query 'Volumes[].VolumeId' --output text"
check "VPC" "aws ec2 describe-vpcs --filters Name=tag:Project,Values=$PROJECT --query 'Vpcs[].VpcId' --output text"
check "Secrets RDS (hors suppression)" "aws secretsmanager list-secrets --query \"SecretList[?starts_with(Name, 'rds!') && Tags[?Key=='Project' && Value=='$PROJECT']].Name\" --output text"
check "Buckets applicatifs ($PROJECT-*-assets-*)" "aws s3api list-buckets --query \"Buckets[?contains(Name, '$PROJECT-') && contains(Name, '-assets-')].Name\" --output text"

echo
echo "Conservé volontairement (quasi gratuit) :"
aws s3api list-buckets --query "Buckets[?starts_with(Name, '$PROJECT-tfstate-')].Name" --output text | sed 's/^/  bucket d état : /'

echo
if [[ $found -eq 0 ]]; then echo "RÉSULTAT : aucune ressource facturable restante."; else echo "RÉSULTAT : des ressources subsistent (voir ci-dessus)."; fi
exit $found
