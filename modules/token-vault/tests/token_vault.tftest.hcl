mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  # The mocked provider cannot render policy JSON; give documents a valid body so
  # resources that consume them can be applied. Tests check the `statement` blocks.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:123456789012:key/11111111-2222-3333-4444-555555555555"
    }
  }
}

run "disabled" {
  command = plan

  variables {
    create = false
  }

  assert {
    condition     = length(aws_bedrockagentcore_token_vault_cmk.this) == 0
    error_message = "No resources should be planned when create is false."
  }

  assert {
    condition     = output.token_vault_arn == null && output.key_type == null && output.kms_key_policy_json == null
    error_message = "Outputs should be null when create is false."
  }
}

run "defaults_to_aws_owned_key" {
  command = apply

  assert {
    condition     = output.key_type == "ServiceManagedKey" && aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].kms_key_arn == null
    error_message = "The token vault should use a key that AWS owns when kms_key_arn is null."
  }

  assert {
    condition     = aws_bedrockagentcore_token_vault_cmk.this[0].token_vault_id == "default"
    error_message = "The module should manage the default token vault."
  }

  assert {
    condition     = output.token_vault_arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default"
    error_message = "The ARN of the token vault is wrong."
  }
}

run "customer_managed_key" {
  command = apply

  variables {
    region      = "eu-west-1"
    kms_key_arn = "arn:aws:kms:eu-west-1:123456789012:key/11111111-2222-3333-4444-555555555555"
  }

  assert {
    condition     = output.key_type == "CustomerManagedKey" && aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].kms_key_arn == var.kms_key_arn
    error_message = "The token vault should use the customer managed key."
  }

  assert {
    condition     = aws_bedrockagentcore_token_vault_cmk.this[0].region == "eu-west-1" && data.aws_region.current[0].region == "eu-west-1"
    error_message = "The region should apply to the token vault and the key policy."
  }
}

run "back_to_aws_owned_key" {
  command = apply

  assert {
    condition     = output.key_type == "ServiceManagedKey" && aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].kms_key_arn == null
    error_message = "The token vault should go back to a key that AWS owns."
  }
}

run "key_policy" {
  command = apply

  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.kms_key[0].statement : anytrue([
        for c in s.condition : c.test == "StringEquals" && c.variable == "kms:CallerAccount" && contains(c.values, "123456789012")
        ]) && anytrue([
        for c in s.condition : c.test == "StringEquals" && c.variable == "kms:ViaService" && contains(c.values, "bedrock-agentcore-identity.us-east-1.amazonaws.com")
      ])
    ])
    error_message = "Each statement should allow only callers in the account, through AgentCore Identity."
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.kms_key[0].statement[0].condition :
      c.test == "ArnEquals" && c.variable == "kms:EncryptionContext:aws-crypto-ec:aws:bedrock-agentcore-identity:token-vault-arn" && contains(c.values, output.token_vault_arn)
    ])
    error_message = "Encryption and decryption should work only for the token vault."
  }

  assert {
    condition = (
      data.aws_iam_policy_document.kms_key[0].statement[0].actions == toset(["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext"]) &&
      data.aws_iam_policy_document.kms_key[0].statement[1].actions == toset(["kms:DescribeKey"])
    )
    error_message = "The policy should allow only the actions that AgentCore needs."
  }
}

run "key_policy_principals" {
  command = apply

  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.kms_key[0].statement :
      length(s.principals) == 1 && one(s.principals).type == "AWS" && one(s.principals).identifiers == toset(["*"])
    ])
    error_message = "The conditions limit the callers, so the principal should be all AWS principals."
  }
}

run "key_in_same_configuration" {
  command = apply

  module {
    source = "./tests/fixtures/new-key"
  }

  assert {
    condition     = output.key_type == "CustomerManagedKey"
    error_message = "A key in the same configuration should work in one apply."
  }
}

run "rejects_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:123456789012:alias/agents"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_id" {
  command = plan

  variables {
    kms_key_arn = "11111111-2222-3333-4444-555555555555"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_in_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:123456789012:key/11111111-2222-3333-4444-555555555555"
  }

  expect_failures = [aws_bedrockagentcore_token_vault_cmk.this]
}

run "rejects_multi_region_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/mrk-11111111222233334444555555555555"
  }

  expect_failures = [var.kms_key_arn]
}
