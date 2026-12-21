# Cloudflare R2 remote state.
# The endpoint comes from AWS_ENDPOINT_URL_S3 in terraform.env, so no account ID is hardcoded.
terraform {
  backend "s3" {
    bucket = "terraform-state"
    key    = "homelab/terraform.tfstate"
    region = "auto"

    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true

    use_path_style = true

    # State locking: creates terraform.tfstate.tflock in R2 during plan/apply
    use_lockfile = true
  }
}
