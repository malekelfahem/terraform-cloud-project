# Réseau : VPC sur N AZ, sous-réseaux public / app / db, IGW, NAT, tables de routage.

locals {
  # Clé = nom de l'AZ, valeur = index (ordre des listes de CIDR).
  az_index = { for i, az in var.azs : az => i }

  # NAT : une seule (1re AZ) ou une par AZ.
  nat_azs = var.single_nat_gateway ? { (var.azs[0]) = 0 } : local.az_index

  az_suffix = { for az in var.azs : az => substr(az, -1, 1) }
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.name_prefix}-vpc"
  }

  lifecycle {
    precondition {
      condition = (
        length(var.public_subnet_cidrs) == length(var.azs) &&
        length(var.app_subnet_cidrs) == length(var.azs) &&
        length(var.db_subnet_cidrs) == length(var.azs)
      )
      error_message = "Il faut exactement un CIDR public, app et db par zone de disponibilité."
    }
  }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-igw"
  }
}

# ----------------------------------------------------------------- Sous-réseaux

resource "aws_subnet" "public" {
  for_each = local.az_index

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = var.public_subnet_cidrs[each.value]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-public-${local.az_suffix[each.key]}"
    Tier = "public"
  }
}

resource "aws_subnet" "app" {
  for_each = local.az_index

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = var.app_subnet_cidrs[each.value]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-app-${local.az_suffix[each.key]}"
    Tier = "private-app"
  }
}

resource "aws_subnet" "db" {
  for_each = local.az_index

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = var.db_subnet_cidrs[each.value]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-db-${local.az_suffix[each.key]}"
    Tier = "private-db"
  }
}

# ----------------------------------------------------------------- NAT

resource "aws_eip" "nat" {
  for_each = local.nat_azs

  domain = "vpc"

  tags = {
    Name = "${var.name_prefix}-nat-eip-${local.az_suffix[each.key]}"
  }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_nat_gateway" "this" {
  for_each = local.nat_azs

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id

  tags = {
    Name = "${var.name_prefix}-nat-${local.az_suffix[each.key]}"
  }

  depends_on = [aws_internet_gateway.this]
}

# ----------------------------------------------------------------- Routage

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-public-rt"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# Une table par AZ applicative : sortie via la NAT de la même AZ (ou la NAT unique).
resource "aws_route_table" "app" {
  for_each = local.az_index

  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-app-rt-${local.az_suffix[each.key]}"
  }
}

resource "aws_route" "app_nat" {
  for_each = local.az_index

  route_table_id         = aws_route_table.app[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = var.single_nat_gateway ? aws_nat_gateway.this[var.azs[0]].id : aws_nat_gateway.this[each.key].id
}

resource "aws_route_table_association" "app" {
  for_each = aws_subnet.app

  subnet_id      = each.value.id
  route_table_id = aws_route_table.app[each.key].id
}

# Sous-réseaux DB : aucune route vers Internet (trafic local au VPC uniquement).
resource "aws_route_table" "db" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-db-rt"
  }
}

resource "aws_route_table_association" "db" {
  for_each = aws_subnet.db

  subnet_id      = each.value.id
  route_table_id = aws_route_table.db.id
}
