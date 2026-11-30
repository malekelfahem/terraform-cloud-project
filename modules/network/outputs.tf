output "vpc_id" {
  description = "ID du VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "Bloc CIDR du VPC."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "IDs des sous-réseaux publics (ordre des AZ)."
  value       = [for az in var.azs : aws_subnet.public[az].id]
}

output "app_subnet_ids" {
  description = "IDs des sous-réseaux privés applicatifs (ordre des AZ)."
  value       = [for az in var.azs : aws_subnet.app[az].id]
}

output "db_subnet_ids" {
  description = "IDs des sous-réseaux privés base de données (ordre des AZ)."
  value       = [for az in var.azs : aws_subnet.db[az].id]
}

output "nat_gateway_public_ips" {
  description = "Adresses IP publiques de sortie (NAT) des instances privées."
  value       = [for k in keys(local.nat_azs) : aws_eip.nat[k].public_ip]
}
