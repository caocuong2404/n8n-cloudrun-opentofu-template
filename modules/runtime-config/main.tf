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

variable "runtime_service_account_email" {
  description = "Runtime Cloud Run service account that can read runtime Secret Manager entries."
  type        = string
  nullable    = false
}

variable "smtp_pass" {
  description = "SMTP password/API key stored in Secret Manager."
  type        = string
  sensitive   = true
}

variable "image_pull_token" {
  description = "Optional image pull token stored for private registry workflows."
  type        = string
  default     = ""
  sensitive   = true
}

variable "labels" {
  type    = map(string)
  default = {}
}

resource "random_password" "n8n_encryption_key" {
  length  = 32
  special = false
}

resource "random_password" "db_password" {
  length  = 32
  special = true
}

locals {
  runtime_values = {
    n8n_encryption_key = random_password.n8n_encryption_key.result
    db_password        = random_password.db_password.result
    smtp_pass          = var.smtp_pass
    image_pull_token   = var.image_pull_token
  }
}

resource "google_secret_manager_secret" "this" {
  for_each = local.runtime_values

  project   = var.project
  secret_id = "n8n-${replace(each.key, "_", "-")}"
  labels    = var.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "this" {
  for_each = local.runtime_values

  secret      = google_secret_manager_secret.this[each.key].id
  secret_data = each.value
}

resource "google_secret_manager_secret_iam_member" "runtime_accessor" {
  for_each = google_secret_manager_secret.this

  project   = var.project
  secret_id = each.value.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${var.runtime_service_account_email}"
}

output "encryption_key_secret_id" {
  value = google_secret_manager_secret.this["n8n_encryption_key"].secret_id
}

output "db_password_secret_id" {
  value = google_secret_manager_secret.this["db_password"].secret_id
}

output "smtp_pass_secret_id" {
  value = google_secret_manager_secret.this["smtp_pass"].secret_id
}

output "image_pull_token_secret_id" {
  value = google_secret_manager_secret.this["image_pull_token"].secret_id
}

output "db_password" {
  value     = random_password.db_password.result
  sensitive = true
}
