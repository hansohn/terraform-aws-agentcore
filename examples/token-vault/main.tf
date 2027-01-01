provider "aws" {
  region = var.region
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  name = "agentcore-token-vault"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

################################################################################
# Token Vault
################################################################################

module "token_vault" {
  source = "../../modules/token-vault"

  kms_key_arn = var.use_customer_managed_key ? aws_kms_key.this.arn : null
}

################################################################################
# Supporting Resources
################################################################################

resource "aws_kms_key" "this" {
  description             = "AgentCore token vault"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.key.json

  tags = local.tags

  # If the key is replaced, the token vault gets the new key before the old key is deleted.
  lifecycle {
    create_before_destroy = true
  }
}

data "aws_iam_policy_document" "key" {
  source_policy_documents = compact([module.token_vault.kms_key_policy_json])

  statement {
    sid       = "Administration"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}
