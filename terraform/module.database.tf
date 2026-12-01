# Database Module
# One Cloud SQL Postgres instance, with a database, role, and connection
# secret per application. External database apps do not have local sites or
# migration Jobs.
module "database" {
  source = "./modules/database"

  project_id = var.project_id
  region     = var.region
  apps       = setunion(local.database_apps, local.external_database_apps)

  depends_on = [module.project_services]
}
