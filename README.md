# n8n Cloud Run OpenTofu Template

Reusable OpenTofu infrastructure template for deploying the official n8n container on Google Cloud Run with Cloud SQL, Secret Manager, Cloudflare DNS, and backup building blocks.

This repository is designed as a Solution Architect learning template: it shows how to compose managed cloud services into a production-style workflow automation platform while keeping the modules small and understandable.

## What this template provisions

- Cloud Run v2 service for n8n
- Cloud SQL for PostgreSQL with private IP
- Secret Manager entries for runtime configuration
- Dedicated runtime service account and IAM bindings
- Optional Cloud Run custom domain mapping
- Cloudflare DNS CNAME for the mapped hostname
- GCS backup bucket with KMS encryption
- Cloud Run backup job skeleton and Cloud Scheduler trigger
- Optional Artifact Registry image mirror
- GitHub Actions workflow for fmt, validate, scan, and optional plan

## Architecture

```text
User Browser
    |
Cloudflare DNS (DNS-only CNAME)
    |
Google Cloud Run domain mapping
    |
Cloud Run n8n service
    |-- Secret Manager
    |-- Cloud SQL PostgreSQL via private IP
    |-- GCS backup bucket via scheduled backup job
```

## Prerequisites

- OpenTofu 1.10+
- Google Cloud project with billing enabled
- `gcloud` authenticated locally, or CI Workload Identity Federation
- Cloudflare zone and API token with DNS edit access
- SMTP provider credentials for n8n email
- Google Search Console domain ownership verification if enabling custom domain mapping

## Quick start

```bash
cd environments/prod
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` with your project, domain, region, and SMTP user.

Pass secrets via environment variables:

```bash
export TF_VAR_cloudflare_api_token="..."
export TF_VAR_smtp_pass="..."
```

Initialize without the remote backend for a first syntax check:

```bash
tofu init -backend=false
tofu validate
```

For real deployment, first bootstrap remote state resources:

```bash
cd ../../modules/state-bootstrap
tofu init
tofu apply
```

Then initialize prod with your generated state bucket:

```bash
cd ../../environments/prod
tofu init \
  -backend-config="bucket=<your-state-bucket>" \
  -backend-config="prefix=n8n/prod"

tofu plan
tofu apply
```

## Custom domain notes

1. Verify the hostname or parent domain in Google Search Console.
2. Set `enable_domain_mapping = true`.
3. Apply OpenTofu.
4. Keep the Cloudflare record DNS-only while Google provisions the managed certificate.
5. Verify HTTPS after certificate propagation.

## Image strategy

The default image is the official n8n container:

```hcl
image_repository = "docker.n8n.io/n8nio/n8n"
image_tag        = "1.92.0"
```

Pin an explicit version for repeatable infrastructure. You can optionally set `image_digest` for immutable deployments.

## Security notes

- Do not commit `terraform.tfvars`, state files, plan files, or environment files.
- Store secrets in environment variables or a secret-management workflow.
- Keep Cloud SQL on private IP.
- Keep Cloudflare DNS records unproxied while Google-managed certificates are provisioning.
- Review IAM roles before using this template in production.

## Learning goals

This template is useful for practicing:

- Infrastructure modularization with OpenTofu
- Cloud Run service composition
- Private database connectivity
- DNS and managed certificate workflows
- Secret Manager based runtime configuration
- Backup architecture and lifecycle policies
- CI checks for infrastructure repositories

## Repository structure

```text
environments/prod/       # Production composition layer
modules/runtime-config/  # Secret Manager + generated runtime values
modules/database/        # Cloud SQL PostgreSQL
modules/service/         # Cloud Run service and optional domain mapping
modules/dns/             # Cloudflare DNS records
modules/backup/          # Backup storage and scheduled job skeleton
modules/image-registry/  # Optional Artifact Registry mirror
modules/state-bootstrap/ # One-time remote state bootstrap
examples/minimal/        # Validation fixture
```

## License

MIT
