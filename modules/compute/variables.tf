variable "name_prefix" {
  description = "Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev)."
  type        = string
}

variable "project_name" {
  description = "Nom du projet (affiché par la page de démonstration)."
  type        = string
}

variable "environment" {
  description = "Nom de l'environnement (affiché par la page de démonstration)."
  type        = string
}

variable "ami_ssm_parameter" {
  description = "Paramètre SSM public donnant l'AMI Amazon Linux 2023 la plus récente."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

variable "instance_type" {
  description = "Type d'instance EC2."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = can(regex("^(t3|t3a|t2)\\.(nano|micro|small|medium)$", var.instance_type))
    error_message = "instance_type limité aux familles burstables t2/t3/t3a (nano à medium) pour maîtriser les coûts."
  }
}

variable "root_volume_size" {
  description = "Taille (Go) du volume racine chiffré."
  type        = number
  default     = 8

  validation {
    condition     = var.root_volume_size >= 8 && var.root_volume_size <= 100
    error_message = "root_volume_size doit être compris entre 8 et 100 Go."
  }
}

variable "subnet_ids" {
  description = "Sous-réseaux privés applicatifs de l'Auto Scaling Group (au moins deux AZ)."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Au moins deux sous-réseaux (deux AZ) sont requis."
  }
}

variable "security_group_ids" {
  description = "Security Groups des instances."
  type        = list(string)
}

variable "instance_profile_name" {
  description = "Profil d'instance IAM attaché aux instances."
  type        = string
}

variable "target_group_arns" {
  description = "Target Groups de l'ALB dans lesquels enregistrer les instances."
  type        = list(string)
}

variable "min_size" {
  description = "Nombre minimal d'instances."
  type        = number
  default     = 2

  validation {
    condition     = var.min_size >= 1
    error_message = "min_size doit être >= 1."
  }
}

variable "max_size" {
  description = "Nombre maximal d'instances."
  type        = number
  default     = 4

  validation {
    condition     = var.max_size >= 1 && var.max_size <= 10
    error_message = "max_size doit être compris entre 1 et 10."
  }
}

variable "desired_capacity" {
  description = "Capacité souhaitée initiale (null = min_size)."
  type        = number
  default     = null
}

variable "cpu_target_value" {
  description = "Cible d'utilisation CPU moyenne (%) de la politique de scaling."
  type        = number
  default     = 50

  validation {
    condition     = var.cpu_target_value > 10 && var.cpu_target_value < 95
    error_message = "cpu_target_value doit être compris entre 10 et 95."
  }
}

variable "health_check_grace_period" {
  description = "Délai (s) laissé à une nouvelle instance avant prise en compte des health checks ELB."
  type        = number
  default     = 180
}

variable "instance_tags" {
  description = "Tags appliqués aux instances et volumes lancés par l'ASG (les default_tags du provider ne s'y propagent pas)."
  type        = map(string)
  default     = {}
}
