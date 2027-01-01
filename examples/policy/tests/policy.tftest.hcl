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

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/agentcore-policy-1"
    }
  }

  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = {
      gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345"
      gateway_id  = "tools-abcde12345"
      gateway_url = "https://tools-abcde12345.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp"
    }
  }

  mock_resource "aws_bedrockagentcore_policy_engine" {
    defaults = {
      policy_engine_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:policy-engine/example_support-abcde12345"
      policy_engine_id  = "example_support-abcde12345"
    }
  }

  mock_resource "aws_lambda_function" {
    defaults = {
      arn = "arn:aws:lambda:us-east-1:123456789012:function:agentcore-policy-orders"
    }
  }
}

run "default" {
  command = apply

  assert {
    condition     = output.policies["read_orders"].name == "read_orders" && output.policies["small_refunds"].name == "small_refunds"
    error_message = "The policies should be created."
  }

  assert {
    condition = alltrue([
      for v in local.policies : contains(
        [for t in local.tools : "orders___${t.name}"],
        one(regex("AgentCore::Action::\"([^\"]+)\"", v.definition.cedar.statement))
      ) && strcontains(v.definition.cedar.statement, "resource == AgentCore::Gateway::\"${module.gateway.gateway_arn}\"")
    ])
    error_message = "Each policy should name a tool of the gateway."
  }

  assert {
    condition     = alltrue([for v in local.policies : strcontains(v.definition.cedar.statement, "principal.id like \"arn:*:123456789012:*\"")])
    error_message = "Each policy should permit only callers in the account."
  }

  assert {
    condition     = strcontains(local.policies.small_refunds.definition.cedar.statement, "context.input.amount_cents <= 5000") && local.mode == "ENFORCE"
    error_message = "The engine should deny large refunds."
  }

  assert {
    condition     = endswith(output.policy_engine_arn, "policy-engine/example_support-abcde12345")
    error_message = "The engine should be created."
  }

  assert {
    condition     = local.mcp_version == one(regex("MCP-Protocol-Version: ([0-9-]+)", file("README.md")))
    error_message = "The gateway should accept the MCP version in the README."
  }
}
