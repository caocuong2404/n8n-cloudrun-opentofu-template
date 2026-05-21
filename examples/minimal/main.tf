terraform {
  required_version = "~> 1.10"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.10"
    }
  }
}

provider "google" {
  project               = "example-project"
  region                = "asia-southeast1"
  alias                 = "fixture"
  credentials           = "{\"type\":\"service_account\"}"
  request_timeout       = "5s"
  user_project_override = false
}

resource "google_service_account" "fixture_runtime" {
  provider     = google.fixture
  project      = "example-project"
  account_id   = "n8n-runtime-fixture"
  display_name = "Fixture runtime SA"
}

module "service" {
  source = "../../modules/service"

  project                       = "example-project"
  region                        = "asia-southeast1"
  service_name                  = "n8n-fixture"
  image                         = "docker.n8n.io/n8nio/n8n:fixture"
  domain_name                   = "n8n.example.com"
  cloudsql_connection_name      = "example-project:asia-southeast1:fixture-instance"
  database_name                 = "n8n"
  database_user                 = "n8n"
  encryption_key_secret_id      = "n8n-encryption-key"
  db_password_secret_id         = "n8n-db-password"
  smtp_pass_secret_id           = "n8n-smtp-pass"
  image_pull_token_secret_id    = "n8n-image-pull-token"
  smtp_user                     = "noreply@example.com"
  runtime_service_account_email = google_service_account.fixture_runtime.email
}
