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

variable "enabled" {
  description = "If false, no Artifact Registry resources are created. Enable this when you want a private mirror of the selected container image."
  type        = bool
  default     = false
}

variable "repository_id" {
  type    = string
  default = "containers"
}

variable "labels" {
  type    = map(string)
  default = {}
}

resource "google_artifact_registry_repository" "this" {
  count = var.enabled ? 1 : 0

  project       = var.project
  location      = var.region
  repository_id = var.repository_id
  description   = "Docker container images mirrored for controlled deployments."
  format        = "DOCKER"
  labels        = var.labels

  cleanup_policies {
    id     = "keep-latest-30"
    action = "KEEP"
    most_recent_versions {
      keep_count = 30
    }
  }
}

output "repository_url" {
  description = "AR repo URL prefix (empty when disabled)."
  value       = var.enabled ? "${var.region}-docker.pkg.dev/${var.project}/${google_artifact_registry_repository.this[0].repository_id}" : ""
}

output "enabled" {
  value = var.enabled
}
