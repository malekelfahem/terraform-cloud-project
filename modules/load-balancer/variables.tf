variable "name_prefix" {
  description = "Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev). 26 caractères maximum (limite AWS de 32 pour l'ALB)."
  type        = string

  validation {
    condition     = length(var.name_prefix) <= 26
    error_message = "name_prefix trop long : le nom de l'ALB/Target Group est limité à 32 caractères."
  }
}

variable "vpc_id" {
  description = "ID du VPC (pour le Target Group)."
  type        = string
}

variable "public_subnet_ids" {
  description = "Sous-réseaux publics de l'ALB (au moins deux AZ)."
  type        = list(string)

  validation {
    condition     = length(var.public_subnet_ids) >= 2
    error_message = "Un ALB exige au moins deux sous-réseaux dans deux AZ différentes."
  }
}

variable "security_group_ids" {
  description = "Security Groups attachés à l'ALB."
  type        = list(string)
}

variable "app_port" {
  description = "Port des instances cibles."
  type        = number
  default     = 80
}

variable "health_check_path" {
  description = "Chemin HTTP testé par le health check du Target Group."
  type        = string
  default     = "/"

  validation {
    condition     = startswith(var.health_check_path, "/")
    error_message = "health_check_path doit commencer par /."
  }
}

variable "certificate_arn" {
  description = "ARN d'un certificat ACM. Si défini : listener HTTPS 443 et redirection 80 -> 443. null = HTTP seul."
  type        = string
  default     = null
}

variable "access_logs_bucket" {
  description = "Bucket S3 recevant les access logs de l'ALB (null = désactivé)."
  type        = string
  default     = null
}

variable "access_logs_prefix" {
  description = "Préfixe des access logs dans le bucket."
  type        = string
  default     = "logs/alb"
}

variable "deletion_protection" {
  description = "Protection contre la suppression de l'ALB (true en prod)."
  type        = bool
  default     = false
}

variable "deregistration_delay" {
  description = "Délai (s) de vidage des connexions avant le retrait d'une cible."
  type        = number
  default     = 30

  validation {
    condition     = var.deregistration_delay >= 0 && var.deregistration_delay <= 3600
    error_message = "deregistration_delay doit être compris entre 0 et 3600."
  }
}
