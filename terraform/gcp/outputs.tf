output "image_repository" {
  description = "Push the app image here (gcloud builds submit --tag <this>/skycowboy:latest)."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.repo.repository_id}"
}

output "service_name" {
  value = google_cloud_run_v2_service.app.name
}

output "web_app_url" {
  value = google_cloud_run_v2_service.app.uri
}
