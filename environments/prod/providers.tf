provider "google" {
  project = var.project
  region  = var.region
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}
