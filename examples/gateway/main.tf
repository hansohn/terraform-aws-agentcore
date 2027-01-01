provider "aws" {
  region = var.region
}

locals {
  name = "agentcore-gateway"

  # The version that the README sends. A gateway rejects versions that it does not list.
  mcp_version = "2025-11-25"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

################################################################################
# Gateway
################################################################################

module "gateway" {
  source = "../../modules/gateway"

  name        = "example-tools"
  description = "Tools for a support agent"

  protocol_configuration = { mcp = { supported_versions = [local.mcp_version] } }

  targets = {
    orders = {
      description = "Orders of customers"
      target_configuration = {
        mcp = {
          lambda = {
            lambda_arn = aws_lambda_function.orders.arn
            tool_schema = {
              inline_payload = [{
                name        = "get_order"
                description = "Gets the status of an order"
                input_schema = jsonencode({
                  type = "object"
                  properties = {
                    order_id = { type = "string", description = "Number of the order, such as 1001" }
                  }
                  required = ["order_id"]
                })
              }]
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
  description   = "Returns the status of an order"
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
