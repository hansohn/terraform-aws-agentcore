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

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/agentcore-runtime-1"
    }
  }

  mock_resource "aws_s3_bucket" {
    defaults = {
      id  = "code"
      arn = "arn:aws:s3:::code"
    }
  }

  mock_resource "aws_s3_object" {
    defaults = {
      version_id = "version-1"
    }
  }

  mock_resource "aws_bedrockagentcore_agent_runtime" {
    defaults = {
      agent_runtime_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/example_echo-abcde12345"
      agent_runtime_id  = "example_echo-abcde12345"
    }
  }
}

run "default" {
  command = apply

  assert {
    condition     = output.agent_runtime_arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/example_echo-abcde12345"
    error_message = "The agent runtime should be created."
  }

  assert {
    condition     = output.endpoints["preview"].name == "preview"
    error_message = "The preview endpoint should be created."
  }
}
