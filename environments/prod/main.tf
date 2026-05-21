locals {
  mirrored_image_repository = "${module.image_registry.repository_url}/${var.service_name}"
  effective_image_tagged    = var.enable_ar_mirror ? "${local.mirrored_image_repository}:${var.image_tag}" : "${var.image_repository}:${var.image_tag}"
  effective_image           = var.image_digest == "" ? local.effective_image_tagged : "${local.effective_image_tagged}@${var.image_digest}"
}

# Runtime SA created at the composition layer so runtime config and service
# modules can both reference it without forming a dependency cycle.
resource "google_service_account" "n8n_runtime" {
  project      = var.project
  account_id   = "${var.service_name}-runtime"
  display_name = "Runtime SA for ${var.service_name} Cloud Run service"
}

module "image_registry" {
  source = "../../modules/image-registry"

  project       = var.project
  region        = var.region
  enabled       = var.enable_ar_mirror
  repository_id = "containers"
  labels        = var.labels
}

module "runtime_config" {
  source = "../../modules/runtime-config"

  project                       = var.project
  runtime_service_account_email = google_service_account.n8n_runtime.email
  smtp_pass                     = var.smtp_pass
  image_pull_token              = var.image_pull_token
  labels                        = var.labels
}

module "database" {
  source = "../../modules/database"

  project          = var.project
  region           = var.region
  zone             = var.cloudsql_zone
  user_password    = module.runtime_config.db_password
  tier             = var.db_tier
  disk_size_gb     = var.db_disk_size_gb
  disk_size_max_gb = var.db_disk_size_max_gb
  labels           = var.labels
}

module "service" {
  source = "../../modules/service"

  project                       = var.project
  region                        = var.region
  service_name                  = var.service_name
  image                         = local.effective_image
  domain_name                   = var.domain_name
  cloudsql_connection_name      = module.database.connection_name
  database_name                 = module.database.database_name
  database_user                 = module.database.user_name
  encryption_key_secret_id      = module.runtime_config.encryption_key_secret_id
  db_password_secret_id         = module.runtime_config.db_password_secret_id
  smtp_pass_secret_id           = module.runtime_config.smtp_pass_secret_id
  image_pull_token_secret_id    = module.runtime_config.image_pull_token_secret_id
  smtp_user                     = var.smtp_user
  smtp_sender                   = var.smtp_sender
  smtp_host                     = var.smtp_host
  smtp_port                     = var.smtp_port
  enable_domain_mapping         = var.enable_domain_mapping
  runtime_service_account_email = google_service_account.n8n_runtime.email
  labels                        = var.labels
}

module "dns" {
  source = "../../modules/dns"

  zone_name                 = var.cloudflare_zone_name
  account_id                = var.cloudflare_account_id
  domain_name               = var.domain_name
  smtp_dkim_target          = var.smtp_dkim_target
  include_smtp_spf          = false
  include_smtp_verification = false
}

module "backup" {
  source = "../../modules/backup"

  project                    = var.project
  region                     = var.region
  cloudsql_connection_name   = module.database.connection_name
  database_name              = module.database.database_name
  database_user              = module.database.user_name
  db_password_secret_id      = module.runtime_config.db_password_secret_id
  encryption_key_secret_id   = module.runtime_config.encryption_key_secret_id
  smtp_pass_secret_id        = module.runtime_config.smtp_pass_secret_id
  image_pull_token_secret_id = module.runtime_config.image_pull_token_secret_id
  enable_cross_cloud_mirror  = var.enable_cross_cloud_mirror
  cross_cloud_mirror_target  = var.cross_cloud_mirror_target
  age_recipient              = var.age_recipient
  labels                     = var.labels
}
