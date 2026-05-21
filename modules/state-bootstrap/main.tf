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

# One-shot module: provisions the GCS state bucket + KMS key used by the
# OpenTofu state encryption block in environments/prod/backend.tf.
#
# Apply locally with state stored on disk, then commit nothing from this
# module's tfstate (use a separate workspace or destroy local state after
# capturing outputs in the README).

variable "project" {
  type     = string
  nullable = false
}

variable "region" {
  type     = string
  default  = "asia-southeast1"
  nullable = false
}

variable "state_bucket_name" {
  description = "Globally-unique GCS bucket name for OpenTofu state."
  type        = string
  nullable    = false
}

variable "kms_keyring_name" {
  type    = string
  default = "tofu-state"
}

variable "kms_key_name" {
  type    = string
  default = "state-key"
}

variable "labels" {
  type    = map(string)
  default = {}
}

resource "google_kms_key_ring" "state" {
  name     = var.kms_keyring_name
  location = var.region
  project  = var.project
}

resource "google_kms_crypto_key" "state" {
  name            = var.kms_key_name
  key_ring        = google_kms_key_ring.state.id
  rotation_period = "7776000s" # 90 days

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_storage_bucket" "state" {
  name          = var.state_bucket_name
  project       = var.project
  location      = var.region
  storage_class = "STANDARD"

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 30
    }
    action {
      type = "Delete"
    }
  }

  labels = var.labels

  lifecycle {
    prevent_destroy = true
  }
}

# Allow OpenTofu (CI/operator) SAs that use this bucket to also use the KMS key.
# Bind the project's GCS service agent so that bucket-level CMEK works if the
# operator chooses to encrypt the bucket itself with the same key.
data "google_storage_project_service_account" "gcs_account" {
  project = var.project
}

resource "google_kms_crypto_key_iam_member" "gcs_agent" {
  crypto_key_id = google_kms_crypto_key.state.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}"
}

output "state_bucket" {
  value = google_storage_bucket.state.name
}

output "kms_crypto_key_id" {
  description = "Use this in environments/prod/backend.tf encryption block."
  value       = google_kms_crypto_key.state.id
}
