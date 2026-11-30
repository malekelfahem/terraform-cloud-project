variable "aws_region" {
  description = "Région AWS du bucket d'état (identique à celle des environnements)."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region doit être un nom de région AWS (ex. eu-west-1, us-east-1)."
  }
}

variable "project_name" {
  description = "Préfixe de nommage du projet."
  type        = string
  default     = "cloud5"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,11}$", var.project_name))
    error_message = "project_name : 2 à 12 caractères, minuscules et chiffres."
  }
}

variable "owner" {
  description = "Propriétaire des ressources (tag Owner)."
  type        = string
  default     = "malekelfahem"
}

variable "github_repository" {
  description = "Dépôt GitHub autorisé à assumer les rôles du pipeline (format propriétaire/dépôt)."
  type        = string
  default     = "malekelfahem/terraform-cloud-project"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository doit être au format propriétaire/dépôt."
  }
}

variable "enable_github_oidc" {
  description = "Crée le fournisseur OIDC GitHub et les rôles plan/apply du pipeline. false dans AWS Academy (création IAM interdite)."
  type        = bool
  default     = true
}

variable "existing_oidc_provider_arn" {
  description = "ARN d'un fournisseur OIDC GitHub déjà présent dans le compte (un seul est autorisé par compte). null = le créer."
  type        = string
  default     = null
}

variable "admin_principal_arns" {
  description = "ARN supplémentaires (rôles/utilisateurs IAM) autorisés sur le bucket d'état. L'identité qui exécute le bootstrap et le compte racine sont toujours autorisés."
  type        = list(string)
  default     = []
}

variable "deployment_environments" {
  description = "Environnements GitHub autorisés à assumer le rôle d'apply."
  type        = list(string)
  default     = ["dev", "test", "prod"]
}

variable "bucket_creation_method" {
  description = "« terraform » : ressource aws_s3_bucket (compte standard). « cli » : création par l'AWS CLI (AWS Academy, dont la SCP bloque la lecture Object Lock)."
  type        = string
  default     = "terraform"

  validation {
    condition     = contains(["terraform", "cli"], var.bucket_creation_method)
    error_message = "bucket_creation_method doit valoir terraform ou cli."
  }
}
