variable "name_prefix" {
  description = "Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev)."
  type        = string
}

variable "vpc_id" {
  description = "ID du VPC dans lequel créer les Security Groups."
  type        = string
}

variable "app_port" {
  description = "Port HTTP écouté par les instances applicatives (nginx)."
  type        = number
  default     = 80

  validation {
    condition     = var.app_port > 0 && var.app_port < 65536
    error_message = "app_port doit être compris entre 1 et 65535."
  }
}

variable "db_port" {
  description = "Port de la base de données (PostgreSQL = 5432)."
  type        = number
  default     = 5432

  validation {
    condition     = var.db_port > 0 && var.db_port < 65536
    error_message = "db_port doit être compris entre 1 et 65535."
  }
}

variable "enable_https" {
  description = "Ouvre le port 443 sur l'ALB (à activer seulement avec un certificat ACM)."
  type        = bool
  default     = false
}

variable "alb_ingress_cidrs" {
  description = "Plages IPv4 autorisées à joindre l'ALB (Internet par défaut)."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = alltrue([for c in var.alb_ingress_cidrs : can(cidrhost(c, 0))])
    error_message = "alb_ingress_cidrs doit contenir des CIDR valides."
  }
}

variable "s3_bucket_arn" {
  description = "ARN du bucket du projet auquel les instances ont accès (lecture/écriture limitées)."
  type        = string

  validation {
    condition     = startswith(var.s3_bucket_arn, "arn:aws:s3:::")
    error_message = "s3_bucket_arn doit être un ARN de bucket S3."
  }
}

variable "existing_instance_profile_name" {
  description = "Profil d'instance existant à utiliser au lieu d'en créer un (ex. LabInstanceProfile dans AWS Academy, où la création de rôle IAM est interdite). null = créer un rôle moindre privilège."
  type        = string
  default     = null
}
