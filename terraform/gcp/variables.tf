variable "project_id" {
  description = "GCP project ID to deploy into. Set with TF_VAR_project_id."
  type        = string
}

variable "project" {
  description = "Short project name used in every resource name. Lowercase letters and numbers only."
  type        = string
  default     = "webapp"

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.project))
    error_message = "project must be 3-10 lowercase letters or numbers."
  }
}

variable "environment" {
  description = "Environment name. Must match the current workspace (dev or prod)."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be \"dev\" or \"prod\"."
  }
}

variable "region" {
  description = "GCP region for Cloud Run and Artifact Registry."
  type        = string
  default     = "us-central1"
}

variable "image_tag" {
  description = "Tag of the container image to run (built with gcloud builds submit)."
  type        = string
  default     = "latest"
}

variable "max_instances" {
  description = "Most Cloud Run instances allowed at once. Cloud Run scales to zero when idle."
  type        = number
  default     = 1
}
