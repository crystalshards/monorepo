resource "google_secret_manager_secret_iam_member" "external_database_urls" {
  project   = var.project_id
  secret_id = module.database.database_url_secret_ids["newsletter"]
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:iyi-newsletter@iyi-lang.iam.gserviceaccount.com"
}
