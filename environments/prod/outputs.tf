output "service_url" {
  description = "Cloud Run service URL (use this for smoke tests before DNS swap)."
  value       = module.service.service_url
}

output "fqdn" {
  description = "Public hostname mapped to Cloud Run."
  value       = module.dns.fqdn
}

output "domain_mapping_records" {
  description = "DNS resource records returned by Cloud Run domain mapping. The dns module emits the matching CNAME automatically; this output is for verification."
  value       = module.service.domain_mapping_records
}

output "cloudsql_connection_name" {
  value = module.database.connection_name
}

output "cloudsql_private_ip" {
  value = module.database.private_ip
}

output "backup_bucket" {
  value = module.backup.bucket_name
}

output "ar_repository_url" {
  description = "Empty when enable_ar_mirror=false."
  value       = module.image_registry.repository_url
}
