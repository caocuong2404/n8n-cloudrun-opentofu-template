# OpenTofu state encryption can be configured here after you run the
# state-bootstrap module. Keep this file project-agnostic for template reuse.

terraform {
  backend "gcs" {
    # Configure at init time:
    # tofu init \
    #   -backend-config="bucket=<your-state-bucket>" \
    #   -backend-config="prefix=n8n/prod"
  }

  # Optional: enable native OpenTofu state/plan encryption once you have a KMS
  # key from modules/state-bootstrap. Uncomment and replace the key resource id.
  # encryption {
  #   key_provider "gcp_kms" "state" {
  #     kms_encryption_key = "projects/<project>/locations/<region>/keyRings/tofu-state/cryptoKeys/state-key"
  #     key_length         = 32
  #   }
  #
  #   method "aes_gcm" "state" {
  #     keys = key_provider.gcp_kms.state
  #   }
  #
  #   state {
  #     method   = method.aes_gcm.state
  #     enforced = true
  #   }
  #
  #   plan {
  #     method   = method.aes_gcm.state
  #     enforced = true
  #   }
  # }
}
