mock_provider "aws" {}

variables {
  name_prefix         = "cloud5-dev"
  vpc_cidr            = "10.20.0.0/16"
  azs                 = ["us-east-1a", "us-east-1b"]
  public_subnet_cidrs = ["10.20.1.0/24", "10.20.2.0/24"]
  app_subnet_cidrs    = ["10.20.11.0/24", "10.20.12.0/24"]
  db_subnet_cidrs     = ["10.20.21.0/24", "10.20.22.0/24"]
}

run "nat_unique_dev" {
  command = apply

  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.app) == 2 && length(aws_subnet.db) == 2
    error_message = "6 sous-réseaux attendus (2 par niveau)."
  }

  assert {
    condition     = aws_subnet.app["us-east-1b"].cidr_block == "10.20.12.0/24" && aws_subnet.db["us-east-1a"].cidr_block == "10.20.21.0/24"
    error_message = "CIDR non conformes."
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1 && length(aws_eip.nat) == 1
    error_message = "Une seule NAT attendue avec single_nat_gateway = true."
  }

  assert {
    condition     = alltrue([for s in concat(values(aws_subnet.public), values(aws_subnet.app), values(aws_subnet.db)) : !s.map_public_ip_on_launch])
    error_message = "Aucun sous-réseau ne doit attribuer d'IP publique automatiquement."
  }

  assert {
    condition     = aws_vpc.this.tags["Name"] == "cloud5-dev-vpc" && aws_subnet.app["us-east-1a"].tags["Name"] == "cloud5-dev-app-a"
    error_message = "Convention de nommage non respectée."
  }

  assert {
    condition     = length(aws_route_table.app) == 2 && aws_route.public_internet.destination_cidr_block == "0.0.0.0/0"
    error_message = "Routage public/app incorrect."
  }
}

run "nat_par_az_prod" {
  command = apply

  variables {
    single_nat_gateway = false
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 2
    error_message = "Une NAT par AZ attendue en prod."
  }
}

run "refus_une_seule_az" {
  command = plan

  variables {
    azs = ["us-east-1a"]
  }

  expect_failures = [var.azs]
}
