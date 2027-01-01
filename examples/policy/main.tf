provider "aws" {
  region = var.region
}

locals {
  name = "agentcore-policy"

  # The version that the README sends. A gateway rejects versions that it does not list.
  mcp_version = "2025-11-25"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

data "aws_caller_identity" "current" {}

################################################################################
# Policy
################################################################################

module "policy" {
  source = "../../modules/policy"

  name        = "example_support"
  description = "Rules for the tools of a support agent"

  policies = {
    read_orders = {
      description = "Callers in this account can read orders"
      definition = {
        cedar = {
          statement = <<-EOT
            permit(
              principal is AgentCore::IamEntity,
              action == AgentCore::Action::"${module.gateway.targets["orders"].name}___get_order",
              resource == AgentCore::Gateway::"${module.gateway.gateway_arn}"
            )
            when { principal.id like "arn:*:${data.aws_caller_identity.current.account_id}:*" };
          EOT
        }
      }
    }

    small_refunds = {
      description = "Callers in this account can refund at most 50 dollars"
      definition = {
        cedar = {
          statement = <<-EOT
            permit(
              principal is AgentCore::IamEntity,
              action == AgentCore::Action::"${module.gateway.targets["orders"].name}___refund_order",
              resource == AgentCore::Gateway::"${module.gateway.gateway_arn}"
            )
            when {
              principal.id like "arn:*:${data.aws_caller_identity.current.account_id}:*" &&
              context.input.amount_cents <= 5000
            };
          EOT
        }
      }
    }
  }

  tags = local.tags
}

################################################################################
# Gateway
################################################################################

module "gateway" {
  source = "../../modules/gateway"

  name        = "example-policy-tools"
  description = "Tools for a support agent"

  # Each call that no policy permits is denied.
  policy_engine_configuration = {
    arn  = module.policy.policy_engine_arn
    mode = "ENFORCE"
  }

  protocol_configuration = { mcp = { supported_versions = [local.mcp_version] } }

  targets = {
    orders = {
      description = "Orders of customers"
      target_configuration = {
        mcp = {
          lambda = {
            lambda_arn = aws_lambda_function.orders.arn
            tool_schema = {
              inline_payload = [
                {
                  name        = "get_order"
                  description = "Gets the status of an order"
                  input_schema = jsonencode({
                    type = "object"
                    properties = {
                      order_id = { type = "string", description = "Number of the order, such as 1001" }
                    }
                    required = ["order_id"]
                  })
                },
                {
                  name        = "refund_order"
                  description = "Refunds an order"
                  input_schema = jsonencode({
                    type = "object"
                    properties = {
                      order_id     = { type = "string", description = "Number of the order, such as 1001" }
                      amount_cents = { type = "integer", description = "Amount to refund, in cents" }
                    }
                    required = ["order_id", "amount_cents"]
                  })
                },
              ]
            }
          }
        }
      }
    }
  }

  tags = local.tags
}

################################################################################
# Lambda Function
################################################################################

data "archive_file" "orders" {
  type        = "zip"
  source_file = "${path.module}/app/main.py"
  output_path = "${path.module}/.terraform/orders.zip"
}

resource "aws_lambda_function" "orders" {
  function_name = "${local.name}-orders"
  description   = "Gets and refunds sample orders"
  role          = aws_iam_role.orders.arn

  filename         = data.archive_file.orders.output_path
  source_code_hash = data.archive_file.orders.output_base64sha256
  handler          = "main.handler"
  runtime          = "python3.13"
  architectures    = ["arm64"]

  tags = local.tags
}

data "aws_iam_policy_document" "orders" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# The function calls no other service and writes no logs, so its role has no permissions.
resource "aws_iam_role" "orders" {
  name_prefix        = "${local.name}-orders-"
  assume_role_policy = data.aws_iam_policy_document.orders.json

  tags = local.tags
}
