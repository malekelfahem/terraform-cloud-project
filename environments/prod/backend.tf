# Backend distant S3 : état chiffré, versionné (bucket du bootstrap), verrou natif S3.
# bucket et region sont fournis à l'init (configuration partielle) :
#   terraform init -backend-config="bucket=<bucket>" -backend-config="region=<region>"
terraform {
  backend "s3" {
    key          = "prod/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
