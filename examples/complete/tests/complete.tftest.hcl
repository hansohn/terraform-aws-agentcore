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
      arn = "arn:aws:iam::123456789012:role/agentcore-complete-1"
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
      agent_runtime_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/example_complete-abcde12345"
      agent_runtime_id  = "example_complete-abcde12345"
    }
  }

  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = {
      gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345"
      gateway_id  = "tools-abcde12345"
      gateway_url = "https://tools-abcde12345.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp"
    }
  }

  mock_resource "aws_bedrockagentcore_memory" {
    defaults = {
      arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/example_complete-abcde12345"
      id  = "example_complete-abcde12345"
    }
  }

  mock_resource "aws_bedrockagentcore_memory_strategy" {
    defaults = {
      memory_strategy_id = "preferences-abcde12345"
    }
  }

  mock_resource "aws_bedrockagentcore_api_key_credential_provider" {
    defaults = {
      credential_provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/example_orders"
    }
  }

  mock_resource "aws_secretsmanager_secret" {
    defaults = {
      arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agentcore-complete-orders-abcdef"
    }
  }

  mock_resource "aws_api_gateway_resource" {
    defaults = {
      path = "/orders/{order_id}"
    }
  }
}

# The `build` directory with the code of the agent does not exist in the repository.
mock_provider "archive" {}

run "default" {
  command = apply

  assert {
    condition     = output.agent_runtime_arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/example_complete-abcde12345"
    error_message = "The agent runtime should be created."
  }

  assert {
    condition     = output.gateway_url != null && output.memory_id == "example_complete-abcde12345" && output.preferences_strategy_id == "preferences-abcde12345"
    error_message = "The agent should get a gateway and a memory."
  }

  assert {
    condition     = toset(flatten(data.aws_iam_policy_document.agent.statement[*].resources)) == toset(["arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/example_complete-abcde12345", module.gateway.gateway_arn])
    error_message = "The agent should be able to use only its own memory and gateway."
  }

  assert {
    condition     = toset(keys(local.environment_variables)) == toset(flatten(regexall("os\\.environ\\[\"(\\w+)\"\\]", file("app/main.py"))))
    error_message = "The agent should get each environment variable that it reads."
  }

  assert {
    condition = toset(local.model_arns) == toset([
      "arn:aws:bedrock:us-east-1:123456789012:inference-profile/global.amazon.nova-2-lite-v1:0",
      "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-2-lite-v1:0",
      "arn:aws:bedrock:::foundation-model/amazon.nova-2-lite-v1:0",
    ])
    error_message = "A global inference profile needs the profile and both forms of the model ARN."
  }

  assert {
    condition     = local.environment_variables.MODEL_ID == "global.amazon.nova-2-lite-v1:0"
    error_message = "The agent should call the inference profile that its role can use."
  }

  assert {
    condition     = aws_api_gateway_method.get_order.api_key_required && aws_api_gateway_usage_plan_key.orders.key_id == aws_api_gateway_api_key.orders.id
    error_message = "The API should accept only calls with the key."
  }

  assert {
    condition     = jsondecode(aws_secretsmanager_secret_version.orders.secret_string).api_key == aws_api_gateway_api_key.orders.value
    error_message = "The secret should hold the key of the API."
  }

  assert {
    condition     = local.mcp_version == one(regex("\"MCP-Protocol-Version\": \"([^\"]+)\"", file("app/main.py")))
    error_message = "The gateway should accept the MCP version that the agent sends."
  }
}
