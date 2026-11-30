variable "name_prefix" {
  description = "Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev)."
  type        = string
}

variable "subnet_ids" {
  description = "Sous-réseaux privés DB (au moins deux AZ) du DB subnet group."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Un DB subnet group exige au moins deux sous-réseaux dans deux AZ."
  }
}

variable "security_group_ids" {
  description = "Security Groups de l'instance RDS."
  type        = list(string)
}

variable "engine_version" {
  description = "Version majeure de PostgreSQL (la version mineure est choisie par AWS)."
  type        = string
  default     = "16"

  validation {
    condition     = can(regex("^[0-9]{2}(\\.[0-9]+)?$", var.engine_version))
    error_message = "engine_version doit ressembler à « 16 » ou « 16.4 »."
  }
}

variable "instance_class" {
  description = "Classe d'instance RDS."
  type        = string
  default     = "db.t3.micro"

  validation {
    condition     = can(regex("^db\\.(t3|t4g)\\.(micro|small|medium)$", var.instance_class))
    error_message = "instance_class limitée à db.t3/db.t4g (micro à medium) pour maîtriser les coûts."
  }
}

variable "allocated_storage" {
  description = "Stockage initial (Go)."
  type        = number
  default     = 20

  validation {
    condition     = var.allocated_storage >= 20 && var.allocated_storage <= 200
    error_message = "allocated_storage doit être compris entre 20 et 200 Go."
  }
}

variable "max_allocated_storage" {
  description = "Plafond de l'extension automatique du stockage (Go, 0 = désactivée)."
  type        = number
  default     = 0

  validation {
    condition     = var.max_allocated_storage == 0 || var.max_allocated_storage >= 20
    error_message = "max_allocated_storage doit valoir 0 (désactivé) ou être >= 20."
  }
}

variable "db_name" {
  description = "Nom de la base créée."
  type        = string
  default     = "appdb"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,62}$", var.db_name))
    error_message = "db_name : commence par une lettre, minuscules/chiffres/underscore."
  }
}

variable "master_username" {
  description = "Nom de l'utilisateur administrateur (le mot de passe est généré et stocké par AWS dans Secrets Manager)."
  type        = string
  default     = "appadmin"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,15}$", var.master_username)) && !contains(["admin", "postgres", "rdsadmin"], var.master_username)
    error_message = "master_username invalide ou réservé."
  }
}

variable "port" {
  description = "Port PostgreSQL."
  type        = number
  default     = 5432
}

variable "multi_az" {
  description = "Déploiement Multi-AZ (true en prod, false en dev/test pour les coûts)."
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Durée de rétention des sauvegardes automatiques (jours)."
  type        = number
  default     = 1

  validation {
    condition     = var.backup_retention_period >= 0 && var.backup_retention_period <= 35
    error_message = "backup_retention_period doit être compris entre 0 et 35."
  }
}

variable "skip_final_snapshot" {
  description = "Ne pas créer de snapshot final à la suppression (true en dev/test)."
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Protection contre la suppression (true en prod)."
  type        = bool
  default     = false
}

variable "apply_immediately" {
  description = "Appliquer les modifications immédiatement plutôt qu'à la fenêtre de maintenance."
  type        = bool
  default     = true
}
