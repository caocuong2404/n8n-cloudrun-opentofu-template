terraform {
  required_version = "~> 1.10"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.10"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

variable "project" {
  type     = string
  nullable = false
}

variable "region" {
  type     = string
  nullable = false
}

variable "service_name_prefix" {
  type    = string
  default = "n8n"
}

variable "cloudsql_connection_name" {
  type     = string
  nullable = false
}

variable "database_name" {
  type     = string
  nullable = false
}

variable "database_user" {
  type     = string
  nullable = false
}

variable "db_password_secret_id" {
  type     = string
  nullable = false
}

variable "encryption_key_secret_id" {
  type     = string
  nullable = false
}

variable "smtp_pass_secret_id" {
  type     = string
  nullable = false
}

variable "image_pull_token_secret_id" {
  type     = string
  nullable = false
}

variable "backup_image" {
  description = "Container image for the pg_dump + age + rclone job."
  type        = string
  default     = "gcr.io/google.com/cloudsdktool/google-cloud-cli:slim"
}

variable "schedule_cron" {
  description = "Cron expression in UTC for the daily pg_dump job. 0 18 * * * ≈ 01:00 ICT."
  type        = string
  default     = "0 18 * * *"
}

variable "enable_cross_cloud_mirror" {
  type    = bool
  default = false
}

variable "cross_cloud_mirror_target" {
  type    = string
  default = ""
}

variable "age_recipient" {
  description = "age recipient public key for the secret-export job. Empty disables the job."
  type        = string
  default     = ""
}

variable "labels" {
  type    = map(string)
  default = {}
}

variable "vpc_network" {
  type    = string
  default = "default"
}

resource "random_id" "bucket_suffix" {
  byte_length = 4
}

resource "google_kms_key_ring" "backups" {
  project  = var.project
  name     = "${var.service_name_prefix}-backups"
  location = var.region
}

resource "google_kms_crypto_key" "backups" {
  name            = "backup-key"
  key_ring        = google_kms_key_ring.backups.id
  rotation_period = "7776000s" # 90 days

  lifecycle {
    prevent_destroy = true
  }
}

# Allow the GCS service agent to encrypt/decrypt with the CMEK key BEFORE
# the bucket is created (otherwise bucket creation fails).
data "google_storage_project_service_account" "gcs" {
  project = var.project
}

resource "google_kms_crypto_key_iam_member" "gcs_agent" {
  crypto_key_id = google_kms_crypto_key.backups.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${data.google_storage_project_service_account.gcs.email_address}"
}

resource "google_storage_bucket" "backups" {
  project       = var.project
  name          = "${var.service_name_prefix}-backups-${random_id.bucket_suffix.hex}"
  location      = var.region
  storage_class = "STANDARD"

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  encryption {
    default_kms_key_name = google_kms_crypto_key.backups.id
  }

  lifecycle_rule {
    condition {
      age = 30
    }
    action {
      type          = "SetStorageClass"
      storage_class = "NEARLINE"
    }
  }

  lifecycle_rule {
    condition {
      age = 90
    }
    action {
      type          = "SetStorageClass"
      storage_class = "COLDLINE"
    }
  }

  retention_policy {
    retention_period = 60 * 60 * 24 * 7 # 7 days soft lock
    is_locked        = false
  }

  labels = var.labels

  depends_on = [google_kms_crypto_key_iam_member.gcs_agent]

  lifecycle {
    prevent_destroy = true
  }
}

# Dedicated SA for backup jobs.
resource "google_service_account" "backup_runner" {
  project      = var.project
  account_id   = "${var.service_name_prefix}-backup"
  display_name = "Backup runner SA for ${var.service_name_prefix}"
}

resource "google_project_iam_member" "backup_cloudsql_client" {
  project = var.project
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.backup_runner.email}"
}

resource "google_storage_bucket_iam_member" "backup_writer" {
  bucket = google_storage_bucket.backups.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.backup_runner.email}"
}

resource "google_secret_manager_secret_iam_member" "backup_db_pass_accessor" {
  project   = var.project
  secret_id = var.db_password_secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.backup_runner.email}"
}

# pg_dump Cloud Run Job. The container is expected to:
#   1. Pull DB password from Secret Manager
#   2. Run cloud-sql-proxy → pg_dump -Fc -Z 9 --no-owner --no-privileges
#   3. Write n8n-<ts>.dump + .sha256 to gs://<bucket>/
resource "google_cloud_run_v2_job" "pg_dump" {
  project  = var.project
  location = var.region
  name     = "${var.service_name_prefix}-pgdump"

  template {
    template {
      service_account = google_service_account.backup_runner.email
      timeout         = "1800s"

      max_retries = 1

      vpc_access {
        egress = "PRIVATE_RANGES_ONLY"
        network_interfaces {
          network = var.vpc_network
        }
      }

      containers {
        image = var.backup_image

        env {
          name  = "GCS_BUCKET"
          value = google_storage_bucket.backups.name
        }
        env {
          name  = "CLOUDSQL_CONNECTION_NAME"
          value = var.cloudsql_connection_name
        }
        env {
          name  = "DB_NAME"
          value = var.database_name
        }
        env {
          name  = "DB_USER"
          value = var.database_user
        }

        env {
          name = "DB_PASSWORD"
          value_source {
            secret_key_ref {
              secret  = var.db_password_secret_id
              version = "latest"
            }
          }
        }

        resources {
          limits = {
            cpu    = "1"
            memory = "1Gi"
          }
        }

        volume_mounts {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      volumes {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [var.cloudsql_connection_name]
        }
      }
    }
  }

  labels = var.labels
}

# Cloud Scheduler triggers the Run Job via the Cloud Run Admin API.
# Requires roles/run.developer on the scheduler SA scoped to the job.
resource "google_service_account" "scheduler" {
  project      = var.project
  account_id   = "${var.service_name_prefix}-scheduler"
  display_name = "Scheduler SA that triggers backup jobs"
}

resource "google_cloud_run_v2_job_iam_member" "scheduler_invoker_pgdump" {
  project  = var.project
  location = var.region
  name     = google_cloud_run_v2_job.pg_dump.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.scheduler.email}"
}

resource "google_cloud_scheduler_job" "pg_dump_daily" {
  project   = var.project
  region    = var.region
  name      = "${var.service_name_prefix}-pgdump-daily"
  schedule  = var.schedule_cron
  time_zone = "Etc/UTC"

  http_target {
    http_method = "POST"
    uri         = "https://${var.region}-run.googleapis.com/apis/run.googleapis.com/v1/namespaces/${var.project}/jobs/${google_cloud_run_v2_job.pg_dump.name}:run"

    oauth_token {
      service_account_email = google_service_account.scheduler.email
    }
  }
}

# Optional secret-export job (manual trigger). Bundles secret versions into
# an age-encrypted JSON, uploads to backups bucket. Disabled when
# var.age_recipient is empty.
resource "google_secret_manager_secret_iam_member" "backup_secrets_accessor" {
  for_each = var.age_recipient == "" ? {} : {
    encryption_key   = var.encryption_key_secret_id
    db_password      = var.db_password_secret_id
    smtp_pass        = var.smtp_pass_secret_id
    image_pull_token = var.image_pull_token_secret_id
  }

  project   = var.project
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.backup_runner.email}"
}

resource "google_cloud_run_v2_job" "secret_export" {
  count = var.age_recipient == "" ? 0 : 1

  project  = var.project
  location = var.region
  name     = "${var.service_name_prefix}-secret-export"

  template {
    template {
      service_account = google_service_account.backup_runner.email
      timeout         = "600s"
      max_retries     = 0

      containers {
        image = var.backup_image

        env {
          name  = "GCS_BUCKET"
          value = google_storage_bucket.backups.name
        }
        env {
          name  = "AGE_RECIPIENT"
          value = var.age_recipient
        }
        env {
          name  = "SECRET_IDS"
          value = "${var.encryption_key_secret_id},${var.db_password_secret_id},${var.smtp_pass_secret_id},${var.image_pull_token_secret_id}"
        }

        resources {
          limits = {
            cpu    = "1"
            memory = "512Mi"
          }
        }
      }
    }
  }

  labels = var.labels
}

# Optional cross-cloud rclone mirror job (default disabled).
resource "google_cloud_run_v2_job" "cross_cloud_mirror" {
  count = var.enable_cross_cloud_mirror ? 1 : 0

  project  = var.project
  location = var.region
  name     = "${var.service_name_prefix}-mirror"

  template {
    template {
      service_account = google_service_account.backup_runner.email
      timeout         = "3600s"
      max_retries     = 1

      containers {
        image = var.backup_image

        env {
          name  = "SOURCE"
          value = "gs://${google_storage_bucket.backups.name}"
        }
        env {
          name  = "TARGET"
          value = var.cross_cloud_mirror_target
        }

        resources {
          limits = {
            cpu    = "1"
            memory = "1Gi"
          }
        }
      }
    }
  }

  labels = var.labels
}

output "bucket_name" {
  value = google_storage_bucket.backups.name
}

output "kms_crypto_key_id" {
  value = google_kms_crypto_key.backups.id
}

output "pg_dump_job_name" {
  value = google_cloud_run_v2_job.pg_dump.name
}

output "scheduler_service_account_email" {
  value = google_service_account.scheduler.email
}

output "backup_runner_service_account_email" {
  value = google_service_account.backup_runner.email
}
