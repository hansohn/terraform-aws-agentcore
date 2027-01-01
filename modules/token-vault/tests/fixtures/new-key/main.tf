# A key in the same configuration: its ARN is unknown at plan time, and its policy comes from the module.
terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.18"
    }
  }
}

resource "aws_kms_key" "this" {
  enable_key_rotation = true
  policy              = module.token_vault.kms_key_policy_json
}

module "token_vault" {
  source = "../../.."

  kms_key_arn = aws_kms_key.this.arn
}

output "key_type" {
  description = "Key type of the token vault"
  value       = module.token_vault.key_type
}
