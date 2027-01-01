data "aws_partition" "current" {
  count = var.create ? 1 : 0
}

data "aws_caller_identity" "current" {
  count = var.create ? 1 : 0
}

data "aws_region" "current" {
  count = var.create ? 1 : 0

  region = var.region
}

locals {
  account_id      = try(data.aws_caller_identity.current[0].account_id, null)
  region          = try(data.aws_region.current[0].region, null)
  token_vault_arn = try("arn:${data.aws_partition.current[0].partition}:bedrock-agentcore:${local.region}:${local.account_id}:token-vault/default", null)
}

################################################################################
# Token Vault
################################################################################

# Each account has one token vault in each Region. Terraform does not change it on destroy.
resource "aws_bedrockagentcore_token_vault_cmk" "this" {
  count = var.create ? 1 : 0

  region = var.region

  token_vault_id = "default"

  kms_configuration {
    key_type    = var.kms_key_arn != null ? "CustomerManagedKey" : "ServiceManagedKey"
    kms_key_arn = var.kms_key_arn
  }

  lifecycle {
    precondition {
      condition     = var.kms_key_arn == null || try(split(":", var.kms_key_arn)[3], null) == local.region
      error_message = "`kms_key_arn` must be a key in the same Region as the token vault."
    }
  }
}

################################################################################
# Key Policy
################################################################################

# AgentCore uses the key with the permissions of the caller. The document must not depend on
# `kms_key_arn`, because the policy of that key uses it.
data "aws_iam_policy_document" "kms_key" {
  count = var.create ? 1 : 0

  statement {
    sid       = "AgentCoreTokenVault"
    actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["bedrock-agentcore-identity.${local.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "kms:EncryptionContext:aws-crypto-ec:aws:bedrock-agentcore-identity:token-vault-arn"
      values   = [local.token_vault_arn]
    }
  }

  statement {
    sid       = "AgentCoreTokenVaultDescribeKey"
    actions   = ["kms:DescribeKey"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["bedrock-agentcore-identity.${local.region}.amazonaws.com"]
    }
  }
}
