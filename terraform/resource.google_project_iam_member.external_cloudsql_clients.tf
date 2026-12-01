resource "google_project_iam_member" "external_cloudsql_clients" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:iyi-newsletter@iyi-lang.iam.gserviceaccount.com"
}
