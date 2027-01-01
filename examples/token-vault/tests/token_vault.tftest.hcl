# Mocked end-to-end apply of the example. It does not replace a real-account plan.
mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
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

run "default" {
  command = apply

  assert {
    condition     = output.key_type == "CustomerManagedKey"
    error_message = "The token vault should use the key of the example."
  }

  assert {
    condition     = contains(data.aws_iam_policy_document.key.source_policy_documents, module.token_vault.kms_key_policy_json)
    error_message = "The key policy should let AgentCore use the key."
  }
}

# The clean up steps in the README: the key must still exist when the token vault stops using it.
run "before_destroy" {
  command = apply

  variables {
    use_customer_managed_key = false
  }

  assert {
    condition     = output.key_type == "ServiceManagedKey" && output.kms_key_arn == run.default.kms_key_arn
    error_message = "The token vault should go back to the AWS owned key, and the key should stay."
  }
}
