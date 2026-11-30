variable "name_prefix" {
  description = "Préfixe de nommage <projet>-<environnement> (ex. cloud5-dev)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}$", var.name_prefix))
    error_message = "name_prefix : minuscules, chiffres et tirets uniquement (2 à 31 caractères)."
  }
}

variable "bucket_suffix" {
  description = "Suffixe garantissant l'unicité mondiale du nom du bucket (ex. ID de compte AWS)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,20}$", var.bucket_suffix))
    error_message = "bucket_suffix : minuscules, chiffres et tirets, 20 caractères maximum."
  }
}

variable "force_destroy" {
  description = "Autorise la suppression du bucket non vide lors du destroy (true en dev/test, false en prod)."
  type        = bool
  default     = false
}

variable "log_transition_days" {
  description = "Nombre de jours avant le passage des journaux (préfixe logs/) en STANDARD_IA."
  type        = number
  default     = 30

  validation {
    condition     = var.log_transition_days >= 30
    error_message = "S3 impose au moins 30 jours avant une transition vers STANDARD_IA."
  }
}

variable "log_expiration_days" {
  description = "Nombre de jours de conservation des journaux (préfixe logs/)."
  type        = number
  default     = 90

  validation {
    condition     = var.log_expiration_days > 30
    error_message = "log_expiration_days doit être supérieur à la durée avant transition (30 jours minimum)."
  }
}

variable "noncurrent_version_expiration_days" {
  description = "Nombre de jours de conservation des anciennes versions d'objets."
  type        = number
  default     = 30

  validation {
    condition     = var.noncurrent_version_expiration_days >= 1
    error_message = "noncurrent_version_expiration_days doit être >= 1."
  }
}

variable "enable_alb_log_delivery" {
  description = "Ajoute à la policy du bucket l'autorisation d'écriture des access logs de l'ALB (préfixe logs/alb/)."
  type        = bool
  default     = true
}

variable "bucket_creation_method" {
  description = "« terraform » : ressource aws_s3_bucket (compte standard). « cli » : création/suppression par l'AWS CLI (AWS Academy, dont la SCP bloque la lecture Object Lock)."
  type        = string
  default     = "terraform"

  validation {
    condition     = contains(["terraform", "cli"], var.bucket_creation_method)
    error_message = "bucket_creation_method doit valoir terraform ou cli."
  }
}

variable "tags" {
  description = "Tags posés sur le bucket en mode « cli » (en mode « terraform », les default_tags du fournisseur s'appliquent)."
  type        = map(string)
  default     = {}
}
