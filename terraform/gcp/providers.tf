terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# The project ID is NOT written here. Set it with:
#   export TF_VAR_project_id=$(gcloud config get-value project)
# so no IDs end up in Git.
provider "google" {
  project = var.project_id
  region  = var.region
}
