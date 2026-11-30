variable "name_prefix" {
  description = "Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev)."
  type        = string
}

variable "vpc_cidr" {
  description = "Bloc CIDR du VPC (ex. 10.20.0.0/16)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) <= 24
    error_message = "vpc_cidr doit être un CIDR IPv4 valide de taille /24 ou plus grande."
  }
}

variable "azs" {
  description = "Zones de disponibilité utilisées (au moins 2 pour la haute disponibilité)."
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 2
    error_message = "Au moins deux zones de disponibilité sont requises."
  }
}

variable "public_subnet_cidrs" {
  description = "CIDR des sous-réseaux publics (ALB, NAT), un par AZ, dans l'ordre de azs."
  type        = list(string)

  validation {
    condition     = alltrue([for c in var.public_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Chaque élément de public_subnet_cidrs doit être un CIDR valide."
  }
}

variable "app_subnet_cidrs" {
  description = "CIDR des sous-réseaux privés applicatifs, un par AZ."
  type        = list(string)

  validation {
    condition     = alltrue([for c in var.app_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Chaque élément de app_subnet_cidrs doit être un CIDR valide."
  }
}

variable "db_subnet_cidrs" {
  description = "CIDR des sous-réseaux privés base de données, un par AZ."
  type        = list(string)

  validation {
    condition     = alltrue([for c in var.db_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Chaque élément de db_subnet_cidrs doit être un CIDR valide."
  }
}

variable "single_nat_gateway" {
  description = "true : une seule NAT Gateway partagée (dev/test, économique). false : une NAT Gateway par AZ (prod, haute disponibilité)."
  type        = bool
  default     = true
}
