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

variable "zone" {
  type     = string
  nullable = false
}

variable "instance_name" {
  type    = string
  default = "n8n-prod"
}

variable "database_name" {
  type    = string
  default = "n8n"
}

variable "user_name" {
  type    = string
  default = "n8n"
}

variable "user_password" {
  description = "Sourced from modules/secrets so the password is consistent with Secret Manager."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "tier" {
  type    = string
  default = "db-custom-1-3840"
}

variable "disk_size_gb" {
  type    = number
  default = 20
}

variable "disk_size_max_gb" {
  type    = number
  default = 100
}

variable "labels" {
  type    = map(string)
  default = {}
}

# Service Networking peering for private IP. The peering range itself must
# be created once on the project; we declare it here for completeness so
# `tofu apply` is self-sufficient on a green-field project.
resource "google_compute_network" "default" {
  count   = 0 # use the default VPC; override by passing a network if needed
  project = var.project
  name    = "default"
}

data "google_compute_network" "default" {
  project = var.project
  name    = "default"
}

resource "google_compute_global_address" "private_ip_range" {
  project       = var.project
  name          = "google-managed-services-default"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = data.google_compute_network.default.id
}

resource "google_service_networking_connection" "private_vpc" {
  network                 = data.google_compute_network.default.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_range.name]

  # Service Networking connection deletion is unreliable; document and proceed.
  deletion_policy = "ABANDON"
}

resource "google_sql_database_instance" "this" {
  project          = var.project
  name             = var.instance_name
  region           = var.region
  database_version = "POSTGRES_18"

  depends_on = [google_service_networking_connection.private_vpc]

  settings {
    tier              = var.tier
    edition           = "ENTERPRISE"
    availability_type = "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = var.disk_size_gb
    disk_autoresize   = true

    user_labels = var.labels

    location_preference {
      zone = var.zone
    }

    ip_configuration {
      ipv4_enabled                                  = false
      private_network                               = data.google_compute_network.default.id
      enable_private_path_for_google_cloud_services = true
      ssl_mode                                      = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      start_time                     = "03:00"
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = 7
        retention_unit   = "COUNT"
      }
    }

    insights_config {
      query_insights_enabled  = true
      query_string_length     = 1024
      record_application_tags = true
      record_client_address   = false
    }

    maintenance_window {
      day          = 7 # Sunday
      hour         = 19
      update_track = "stable"
    }
  }

  deletion_protection = true

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_sql_database" "n8n" {
  project  = var.project
  instance = google_sql_database_instance.this.name
  name     = var.database_name
}

resource "google_sql_user" "n8n" {
  project  = var.project
  instance = google_sql_database_instance.this.name
  name     = var.user_name
  password = var.user_password
}

output "instance_name" {
  value = google_sql_database_instance.this.name
}

output "connection_name" {
  description = "Cloud SQL connection name for /cloudsql/<connection-name> Unix socket."
  value       = google_sql_database_instance.this.connection_name
}

output "private_ip" {
  value = google_sql_database_instance.this.private_ip_address
}

output "database_name" {
  value = google_sql_database.n8n.name
}

output "user_name" {
  value = google_sql_user.n8n.name
}
