terraform {
  required_version = "~> 1.10"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.10"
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

variable "service_name" {
  type    = string
  default = "n8n"
}

variable "image" {
  description = "Full image reference for the n8n container."
  type        = string
  nullable    = false
}

variable "container_port" {
  type    = number
  default = 5678
}

variable "min_instances" {
  type    = number
  default = 1
}

variable "max_instances" {
  type    = number
  default = 1
}

variable "max_request_concurrency" {
  type    = number
  default = 50
}

variable "cpu" {
  type    = string
  default = "1"
}

variable "memory" {
  type    = string
  default = "1Gi"
}

variable "domain_name" {
  type     = string
  nullable = false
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

variable "encryption_key_secret_id" {
  type     = string
  nullable = false
}

variable "db_password_secret_id" {
  type     = string
  nullable = false
}

variable "smtp_pass_secret_id" {
  type     = string
  nullable = false
}

variable "image_pull_token_secret_id" {
  description = "Optional Secret Manager secret id that can hold a private image pull token for future workflows."
  type        = string
  nullable    = false
}

variable "smtp_user" {
  type     = string
  nullable = false
}

variable "smtp_sender" {
  type    = string
  default = "\"n8n\" <noreply@example.com>"
}

variable "smtp_host" {
  type    = string
  default = "smtp.example.com"
}

variable "smtp_port" {
  type    = string
  default = "587"
}

variable "labels" {
  type    = map(string)
  default = {}
}

variable "enable_domain_mapping" {
  type    = bool
  default = false
}

variable "runtime_service_account_email" {
  description = "Pre-existing runtime SA. Created at the composition layer to break runtime config ↔ service IAM cycles."
  type        = string
  nullable    = false
}

variable "vpc_network" {
  type    = string
  default = "default"
}

resource "google_project_iam_member" "cloudsql_client" {
  project = var.project
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${var.runtime_service_account_email}"
}

resource "google_cloud_run_v2_service" "this" {
  project  = var.project
  location = var.region
  name     = var.service_name
  ingress  = "INGRESS_TRAFFIC_ALL"

  labels = var.labels

  scaling {
    min_instance_count = var.min_instances
  }

  template {
    service_account = var.runtime_service_account_email

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    max_instance_request_concurrency = var.max_request_concurrency

    vpc_access {
      egress = "PRIVATE_RANGES_ONLY"
      network_interfaces {
        network = var.vpc_network
      }
    }

    containers {
      image = var.image

      ports {
        container_port = var.container_port
      }

      resources {
        cpu_idle = false
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
      }

      env {
        name  = "N8N_PORT"
        value = tostring(var.container_port)
      }
      env {
        name  = "N8N_PROTOCOL"
        value = "https"
      }
      env {
        name  = "N8N_HOST"
        value = var.domain_name
      }
      env {
        name  = "WEBHOOK_URL"
        value = "https://${var.domain_name}/"
      }
      env {
        name  = "N8N_EDITOR_BASE_URL"
        value = "https://${var.domain_name}"
      }
      env {
        name  = "GENERIC_TIMEZONE"
        value = "UTC"
      }

      env {
        name  = "DB_TYPE"
        value = "postgresdb"
      }
      env {
        name  = "DB_POSTGRESDB_HOST"
        value = "/cloudsql/${var.cloudsql_connection_name}"
      }
      env {
        name  = "DB_POSTGRESDB_DATABASE"
        value = var.database_name
      }
      env {
        name  = "DB_POSTGRESDB_USER"
        value = var.database_user
      }
      env {
        name  = "DB_POSTGRESDB_PORT"
        value = "5432"
      }
      env {
        name  = "DB_POSTGRESDB_SSL_ENABLED"
        value = "false"
      }

      env {
        name  = "N8N_EMAIL_MODE"
        value = "smtp"
      }
      env {
        name  = "N8N_SMTP_HOST"
        value = var.smtp_host
      }
      env {
        name  = "N8N_SMTP_PORT"
        value = var.smtp_port
      }
      env {
        name  = "N8N_SMTP_SSL"
        value = "false"
      }
      env {
        name  = "N8N_SMTP_STARTTLS"
        value = "true"
      }
      env {
        name  = "N8N_SMTP_USER"
        value = var.smtp_user
      }
      env {
        name  = "N8N_SMTP_SENDER"
        value = var.smtp_sender
      }

      env {
        name  = "N8N_COMMUNITY_PACKAGES_ENABLED"
        value = "true"
      }
      env {
        name  = "N8N_DIAGNOSTICS_ENABLED"
        value = "false"
      }
      env {
        name  = "N8N_VERSION_NOTIFICATIONS_ENABLED"
        value = "false"
      }
      env {
        name  = "N8N_PERSONALIZATION_ENABLED"
        value = "false"
      }
      env {
        name  = "N8N_TEMPLATES_ENABLED"
        value = "true"
      }

      env {
        name = "N8N_ENCRYPTION_KEY"
        value_source {
          secret_key_ref {
            secret  = var.encryption_key_secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "DB_POSTGRESDB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = var.db_password_secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "N8N_SMTP_PASS"
        value_source {
          secret_key_ref {
            secret  = var.smtp_pass_secret_id
            version = "latest"
          }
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

  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }
}

resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  project  = var.project
  location = var.region
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_domain_mapping" "this" {
  count = var.enable_domain_mapping ? 1 : 0

  project  = var.project
  location = var.region
  name     = var.domain_name

  metadata {
    namespace = var.project
    labels    = var.labels
  }

  spec {
    route_name = google_cloud_run_v2_service.this.name
  }
}

output "service_url" {
  value = google_cloud_run_v2_service.this.uri
}

output "service_name" {
  value = google_cloud_run_v2_service.this.name
}

output "runtime_service_account_email" {
  value = var.runtime_service_account_email
}

output "domain_mapping_records" {
  description = "Resource records the Cloudflare zone needs to point at Google. Empty until enable_domain_mapping is true and Google domain ownership is verified."
  value       = var.enable_domain_mapping ? google_cloud_run_domain_mapping.this[0].status[0].resource_records : []
}
