# ---------------------------------------------------------------------------
# Naming
# ---------------------------------------------------------------------------

locals {
  name  = "${var.project}-${var.environment}"
  image = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.repo.repository_id}/skycowboy:${var.image_tag}"

  labels = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }
}

# ---------------------------------------------------------------------------
# Turn on the Google APIs this project needs
# ---------------------------------------------------------------------------

resource "google_project_service" "services" {
  for_each = toset([
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
  ])

  service = each.value

  # Leave the APIs on after destroy; turning them off can break other work
  # in the same project.
  disable_on_destroy = false

  lifecycle {
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match. Run 'terraform workspace select ${var.environment}' or use the matching .tfvars file."
    }
  }
}

# ---------------------------------------------------------------------------
# Artifact Registry: where the app's container image is stored
# ---------------------------------------------------------------------------

resource "google_artifact_registry_repository" "repo" {
  repository_id = "${local.name}-images"
  location      = var.region
  format        = "DOCKER"
  description   = "Container images for the Sky Cowboy app (${var.environment})"
  labels        = local.labels

  depends_on = [google_project_service.services]
}

# ---------------------------------------------------------------------------
# Cloud Run service: runs the container and gives it a public HTTPS URL
# ---------------------------------------------------------------------------

resource "google_cloud_run_v2_service" "app" {
  name                = "${local.name}-app"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false
  labels              = local.labels

  template {
    scaling {
      min_instance_count = 0 # scale to zero when idle (free when unused)
      max_instance_count = var.max_instances
    }

    containers {
      image = local.image

      ports {
        container_port = 8080
      }

      env {
        name  = "ENVIRONMENT"
        value = var.environment
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [google_project_service.services]
}

# Let anyone on the internet open the site (no Google sign-in required).
resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.app.name
  location = google_cloud_run_v2_service.app.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}
