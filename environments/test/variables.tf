# Variables de l'environnement « test ». Les valeurs par défaut ci-dessous SONT la configuration
# de l'environnement (versionnée, sans secret) ; terraform.tfvars (ignoré par Git) peut les surcharger.

variable "aws_region" {
  description = "Région de déploiement (AWS Academy : us-east-1 ou us-west-2 ; compte standard : eu-west-1)."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region doit être un nom de région AWS (ex. eu-west-1)."
  }
}

variable "environment" {
  description = "Nom de l'environnement."
  type        = string
  default     = "test"

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment doit valoir dev, test ou prod."
  }
}

variable "project_name" {
  description = "Préfixe de nommage <projet>-<environnement>-<ressource>."
  type        = string
  default     = "cloud5"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,11}$", var.project_name))
    error_message = "project_name : 2 à 12 caractères, minuscules et chiffres, commençant par une lettre."
  }
}

variable "owner" {
  description = "Propriétaire des ressources (tag Owner)."
  type        = string
  default     = "malekelfahem"

  validation {
    condition     = length(var.owner) > 0
    error_message = "owner ne peut pas être vide."
  }
}

variable "vpc_cidr" {
  description = "Bloc réseau principal du VPC (/16 attendu : les sous-réseaux /24 en sont dérivés)."
  type        = string
  default     = "10.30.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && endswith(var.vpc_cidr, "/16")
    error_message = "vpc_cidr doit être un CIDR IPv4 valide en /16."
  }
}

variable "az_count" {
  description = "Nombre de zones de disponibilité utilisées."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count doit valoir 2 ou 3 (haute disponibilité)."
  }
}

variable "single_nat_gateway" {
  description = "Une seule NAT Gateway (économique) ou une par AZ (haute disponibilité)."
  type        = bool
  default     = true
}

variable "instance_type" {
  description = "Type d'instance EC2 des serveurs web."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = can(regex("^t[23]a?\\.(nano|micro|small|medium)$", var.instance_type))
    error_message = "instance_type limité aux familles t2/t3/t3a (nano à medium)."
  }
}

variable "min_size" {
  description = "Nombre minimal d'instances (au moins 2 pour la haute disponibilité)."
  type        = number
  default     = 2

  validation {
    condition     = var.min_size >= 2
    error_message = "min_size doit être >= 2 (une instance par AZ au minimum)."
  }
}

variable "max_size" {
  description = "Nombre maximal d'instances."
  type        = number
  default     = 4

  validation {
    condition     = var.max_size >= var.min_size && var.max_size <= 10
    error_message = "max_size doit être >= min_size et <= 10."
  }
}

variable "desired_capacity" {
  description = "Capacité souhaitée à la création (null = min_size)."
  type        = number
  default     = null
}

variable "db_instance_class" {
  description = "Classe de l'instance RDS."
  type        = string
  default     = "db.t3.micro"

  validation {
    condition     = startswith(var.db_instance_class, "db.")
    error_message = "db_instance_class doit commencer par « db. »."
  }
}

variable "db_multi_az" {
  description = "RDS Multi-AZ."
  type        = bool
  default     = false
}

variable "db_backup_retention_days" {
  description = "Rétention des sauvegardes automatiques RDS (jours)."
  type        = number
  default     = 3
}

variable "db_skip_final_snapshot" {
  description = "Ne pas créer de snapshot final à la destruction de la base."
  type        = bool
  default     = true
}

variable "db_deletion_protection" {
  description = "Protection de la base contre la suppression."
  type        = bool
  default     = false
}

variable "alb_deletion_protection" {
  description = "Protection de l'ALB contre la suppression."
  type        = bool
  default     = false
}

variable "force_destroy_buckets" {
  description = "Autoriser la destruction du bucket du projet même s'il contient des objets."
  type        = bool
  default     = true
}

variable "certificate_arn" {
  description = "ARN d'un certificat ACM pour HTTPS (null = HTTP seul, aucun domaine disponible)."
  type        = string
  default     = null
}

variable "existing_instance_profile_name" {
  description = "Profil d'instance existant (AWS Academy : « LabInstanceProfile »). null = rôle moindre privilège créé par Terraform."
  type        = string
  default     = null
}

variable "s3_bucket_creation_method" {
  description = "Création du bucket du projet : « terraform » (compte standard) ou « cli » (AWS Academy : la SCP bloque la lecture Object Lock de aws_s3_bucket)."
  type        = string
  default     = "terraform"

  validation {
    condition     = contains(["terraform", "cli"], var.s3_bucket_creation_method)
    error_message = "s3_bucket_creation_method doit valoir terraform ou cli."
  }
}
