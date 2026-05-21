variable "project" {
  description = "GCP project id hosting n8n."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.project) >= 6 && length(var.project) <= 30
    error_message = "GCP project ids are 6–30 characters."
  }
}

variable "region" {
  description = "GCP region for Cloud Run, Cloud SQL, Artifact Registry, and GCS."
  type        = string
  default     = "asia-southeast1"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+[0-9]+$", var.region))
    error_message = "Region must look like 'asia-southeast1'."
  }
}

variable "cloudsql_zone" {
  description = "Zone for the zonal Cloud SQL instance. Must be inside var.region."
  type        = string
  default     = "asia-southeast1-a"
  nullable    = false

  validation {
    condition     = startswith(var.cloudsql_zone, var.region)
    error_message = "cloudsql_zone must be a zone within region."
  }
}

variable "service_name" {
  description = "Cloud Run service name."
  type        = string
  default     = "n8n"
}

variable "domain_name" {
  description = "Public hostname mapped to Cloud Run. Replace with your own hostname."
  type        = string
  default     = "n8n.example.com"
}

variable "cloudflare_zone_name" {
  description = "Cloudflare zone apex hosting the DNS records. Replace with your own zone."
  type        = string
  default     = "example.com"
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token with Zone:DNS:Edit on cloudflare_zone_name. Pass via TF_VAR_cloudflare_api_token."
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account id that owns cloudflare_zone_name. Optional when the API token sees exactly one account."
  type        = string
  default     = ""
}

# --- Image source ---

variable "image_repository" {
  description = "Container image repository (path before :tag). Defaults to the official n8n image."
  type        = string
  default     = "docker.n8n.io/n8nio/n8n"
}

variable "image_tag" {
  description = "Official n8n container image tag. Pin a specific version and avoid latest for repeatable infrastructure."
  type        = string
  default     = "1.92.0"
}

variable "image_digest" {
  description = "Optional container image digest to pin Cloud Run to an immutable image. Include the sha256: prefix."
  type        = string
  default     = ""
}

variable "image_pull_token" {
  description = "Optional container registry pull token for private images. Leave empty when using the official public n8n image."
  type        = string
  default     = ""
  sensitive   = true
}

# --- Database ---

variable "db_tier" {
  description = "Cloud SQL machine tier."
  type        = string
  default     = "db-custom-1-3840"

  validation {
    condition     = can(regex("^db-(custom|n1|n2|f1|g1)-", var.db_tier))
    error_message = "db_tier must be a Cloud SQL machine type."
  }
}

variable "db_disk_size_gb" {
  description = "Initial Cloud SQL disk in GiB. Auto-resize is enabled."
  type        = number
  default     = 20
}

variable "db_disk_size_max_gb" {
  description = "Maximum Cloud SQL disk auto-resize ceiling."
  type        = number
  default     = 100
}

# --- SMTP ---

variable "smtp_user" {
  description = "SMTP login email for n8n user management email."
  type        = string
}

variable "smtp_pass" {
  description = "SMTP password or API key. Pass via TF_VAR_smtp_pass."
  type        = string
  sensitive   = true
}

variable "smtp_host" {
  description = "SMTP server hostname."
  type        = string
  default     = "smtp.example.com"
}

variable "smtp_port" {
  description = "SMTP server port."
  type        = string
  default     = "587"
}

variable "smtp_sender" {
  description = "Default sender shown by n8n emails."
  type        = string
  default     = "\"n8n\" <noreply@example.com>"
}

variable "smtp_dkim_target" {
  description = "Optional DKIM CNAME target from your SMTP provider. Leave empty to skip DKIM management."
  type        = string
  default     = ""
}

# --- Optional toggles ---

variable "enable_ar_mirror" {
  description = "If true, provision an Artifact Registry repo and switch the service image source to the mirrored repository. Default false uses image_repository directly."
  type        = bool
  default     = false
}

variable "enable_cross_cloud_mirror" {
  description = "If true, provision a Cloud Run job that rclone-syncs the backup bucket to a remote target."
  type        = bool
  default     = false
}

variable "enable_domain_mapping" {
  description = "If true, create the Cloud Run domain mapping. Requires Google Search Console ownership verification for the domain or parent domain."
  type        = bool
  default     = false
}

variable "cross_cloud_mirror_target" {
  description = "rclone remote URI for cross-cloud backup mirror. Required when enable_cross_cloud_mirror is true."
  type        = string
  default     = ""
}

variable "age_recipient" {
  description = "age recipient public key for the secret-export job. Private key stays offline."
  type        = string
  default     = ""
}

variable "labels" {
  description = "Labels applied to all labelable resources."
  type        = map(string)
  default = {
    app        = "n8n"
    managed_by = "opentofu"
    env        = "prod"
  }
}
