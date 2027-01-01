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
      arn = "arn:aws:iam::123456789012:role/agentcore-harness-1"
    }
  }

  mock_resource "aws_bedrockagentcore_harness" {
    defaults = {
      arn        = "arn:aws:bedrock-agentcore:us-east-1:123456789012:harness/example_analyst-abcde12345"
      harness_id = "example_analyst-abcde12345"
      environment_actual = [{
        agentcore_runtime_environment = [{
          agent_runtime_arn        = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/harness_example_analyst-fghij67890"
          agent_runtime_id         = "harness_example_analyst-fghij67890"
          agent_runtime_name       = "harness_example_analyst"
          filesystem_configuration = []
          lifecycle_configuration  = []
          network_configuration    = []
        }]
      }]
      memory_actual = [{
        agentcore_memory_configuration = []
        disabled                       = []
        managed_memory_configuration = [{
          arn                   = "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/example_analyst-klmno12345"
          encryption_key_arn    = ""
          event_expiry_duration = 30
          strategies            = ["SEMANTIC", "SUMMARIZATION"]
        }]
      }]
    }
  }
}

run "default" {
  command = apply

  assert {
    condition     = output.harness_arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:harness/example_analyst-abcde12345"
    error_message = "The harness should be created."
  }

  assert {
    condition     = output.log_group_name == "/aws/bedrock-agentcore/runtimes/harness_example_analyst-fghij67890-DEFAULT"
    error_message = "The log group name should be the one that AWS creates."
  }
}
