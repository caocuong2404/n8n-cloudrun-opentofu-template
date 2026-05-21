terraform {
  required_version = "~> 1.10"
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.40"
    }
  }
}

variable "zone_name" {
  description = "Cloudflare zone apex, e.g. example.com."
  type        = string
  nullable    = false
}

variable "account_id" {
  description = "Cloudflare account id that owns the zone. Optional when the API token sees exactly one account."
  type        = string
  default     = ""
}

variable "domain_name" {
  description = "Full hostname for the Cloud Run service, e.g. n8n.example.com."
  type        = string
  nullable    = false
}

variable "cloud_run_target" {
  type    = string
  default = "ghs.googlehosted.com"
}

variable "smtp_dkim_target" {
  description = "Optional DKIM CNAME target supplied by your SMTP provider. Empty = skip DKIM record."
  type        = string
  default     = ""
}

variable "include_smtp_spf" {
  description = "Add a generic SPF TXT placeholder on the apex. Disable if you already manage SPF elsewhere."
  type        = bool
  default     = false
}

variable "include_smtp_verification" {
  description = "Add a provider verification TXT record when onboarding a custom email domain."
  type        = bool
  default     = false
}

variable "smtp_verification_value" {
  description = "Value for the SMTP provider verification TXT record."
  type        = string
  default     = ""
}

data "cloudflare_zone" "this" {
  name       = var.zone_name
  account_id = var.account_id == "" ? null : var.account_id
}

locals {
  record_name = trimsuffix(var.domain_name, ".${var.zone_name}")
}

resource "cloudflare_record" "n8n" {
  zone_id = data.cloudflare_zone.this.id
  name    = local.record_name
  type    = "CNAME"
  content = var.cloud_run_target
  proxied = false
  ttl     = 300
  comment = "Cloud Run domain mapping for n8n. Keep unproxied while Google managed certificates provision."
}

resource "cloudflare_record" "smtp_spf" {
  count = var.include_smtp_spf ? 1 : 0

  zone_id = data.cloudflare_zone.this.id
  name    = "@"
  type    = "TXT"
  content = "v=spf1 include:_spf.example.com -all"
  ttl     = 300
  comment = "Generic SPF placeholder. Replace with your SMTP provider SPF mechanism."
}

resource "cloudflare_record" "smtp_dkim" {
  count = var.smtp_dkim_target == "" ? 0 : 1

  zone_id = data.cloudflare_zone.this.id
  name    = "smtp._domainkey"
  type    = "CNAME"
  content = var.smtp_dkim_target
  proxied = false
  ttl     = 300
  comment = "SMTP provider DKIM signing key."
}

resource "cloudflare_record" "smtp_verification" {
  count = var.include_smtp_verification ? 1 : 0

  zone_id = data.cloudflare_zone.this.id
  name    = "@"
  type    = "TXT"
  content = var.smtp_verification_value
  ttl     = 300
  comment = "SMTP provider domain verification."
}

output "fqdn" {
  value = "${cloudflare_record.n8n.name}.${var.zone_name}"
}

output "zone_id" {
  value = data.cloudflare_zone.this.id
}
