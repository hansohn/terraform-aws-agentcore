provider "aws" {
  region = var.region
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  name = "agentcore-complete"

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  # Bucket names are global, so include the account ID.
  bucket_name = "${local.name}-${local.account_id}"

  # The `global.` inference profile can send a request to any commercial Region. Before you change the
  # model, test many questions: some models often send a wrong input to the tool.
  model_id = "amazon.nova-2-lite-v1:0"

  model_arns = [
    "arn:${local.partition}:bedrock:${local.region}:${local.account_id}:inference-profile/global.${local.model_id}",
    "arn:${local.partition}:bedrock:${local.region}::foundation-model/${local.model_id}",
    "arn:${local.partition}:bedrock:::foundation-model/${local.model_id}",
  ]

  # The agent does not start without these.
  environment_variables = {
    GATEWAY_URL             = module.gateway.gateway_url
    MEMORY_ID               = module.memory.memory_id
    MODEL_ID                = "global.${local.model_id}"
    PREFERENCES_STRATEGY_ID = module.memory.strategies["preferences"].id
    REGION                  = local.region
  }

  # The version that app/main.py sends. A gateway rejects versions that it does not list.
  mcp_version = "2025-11-25"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

################################################################################
# Agent Runtime
################################################################################

module "runtime" {
  source = "../../modules/runtime"

  name        = "example_complete"
  description = "Support agent with memory and tools"

  code_configuration = {
    entry_point = ["main.py"]
    runtime     = "PYTHON_3_13"
    s3 = {
      bucket     = module.code_bucket.s3_bucket_id
      prefix     = aws_s3_object.agent.key
      version_id = aws_s3_object.agent.version_id
    }
  }

  environment_variables = local.environment_variables

  lifecycle_configuration = {
    idle_runtime_session_timeout = 300
    max_lifetime                 = 3600
  }

  iam_role_model_arns = local.model_arns

  source_iam_role_policy_documents = [data.aws_iam_policy_document.agent.json]

  tags = local.tags
}

data "aws_iam_policy_document" "agent" {
  statement {
    sid = "Memory"
    actions = [
      "bedrock-agentcore:CreateEvent",
      "bedrock-agentcore:ListEvents",
      "bedrock-agentcore:RetrieveMemoryRecords",
    ]
    resources = [module.memory.memory_arn]
  }

  statement {
    sid       = "Gateway"
    actions   = ["bedrock-agentcore:InvokeGateway"]
    resources = [module.gateway.gateway_arn]
  }
}

################################################################################
# Memory
################################################################################

module "memory" {
  source = "../../modules/memory"

  name                  = "example_complete"
  description           = "Remembers customers of a support agent"
  event_expiry_duration = 7

  strategies = {
    preferences = {
      description = "How each customer wants to be helped"
      type        = "USER_PREFERENCE"
    }
  }

  tags = local.tags
}

################################################################################
# Gateway
################################################################################

module "gateway" {
  source = "../../modules/gateway"

  name        = "example-complete"
  description = "Tools for a support agent"

  protocol_configuration = { mcp = { supported_versions = [local.mcp_version] } }

  targets = {
    orders = {
      description = "Orders of customers"
      target_configuration = {
        mcp = {
          api_gateway = {
            rest_api_id  = aws_api_gateway_rest_api.orders.id
            stage        = aws_api_gateway_stage.orders.stage_name
            tool_filters = [{ filter_path = aws_api_gateway_resource.order.path, methods = ["GET"] }]
            tool_overrides = [{
              name        = "get_order"
              description = "Gets the status of an order. The order_id has only digits, such as 1001"
              method      = "GET"
              path        = aws_api_gateway_resource.order.path
            }]
          }
        }
      }
      credential_provider_configuration = {
        api_key = {
          provider_arn              = module.identity.api_key_credential_providers["example_orders"].arn
          secret_arn                = aws_secretsmanager_secret.orders.arn
          credential_location       = "HEADER"
          credential_parameter_name = "x-api-key"
        }
      }
    }
  }

  tags = local.tags

  # AgentCore reads the methods of the API only when it creates or updates the target.
  depends_on = [aws_api_gateway_method_settings.orders]
}

################################################################################
# Identity
################################################################################

module "identity" {
  source = "../../modules/identity"

  api_key_credential_providers = {
    example_orders = {
      api_key_secret_config = {
        secret_id = aws_secretsmanager_secret.orders.arn
        json_key  = "api_key"
      }
    }
  }

  tags = local.tags

  # AgentCore reads the secret, so it must have a value first.
  depends_on = [aws_secretsmanager_secret_version.orders]
}

resource "aws_secretsmanager_secret" "orders" {
  name_prefix = "${local.name}-orders-"
  description = "API key of the orders API"

  # For the example only: lets `terraform destroy` delete the secret immediately.
  recovery_window_in_days = 0

  tags = local.tags
}

# For the example only: Terraform creates this key, so the key is in the state. Set the value of a
# real key outside Terraform.
resource "aws_secretsmanager_secret_version" "orders" {
  secret_id     = aws_secretsmanager_secret.orders.id
  secret_string = jsonencode({ api_key = aws_api_gateway_api_key.orders.value })
}

################################################################################
# Orders API
################################################################################

# Stands in for your own API. It returns sample data, and knows only order 1001.
resource "aws_api_gateway_rest_api" "orders" {
  name        = "${local.name}-orders"
  description = "Sample orders for the AgentCore complete example"

  endpoint_configuration {
    types = ["REGIONAL"]
  }

  tags = local.tags
}

resource "aws_api_gateway_resource" "orders" {
  rest_api_id = aws_api_gateway_rest_api.orders.id
  parent_id   = aws_api_gateway_rest_api.orders.root_resource_id
  path_part   = "orders"
}

resource "aws_api_gateway_resource" "order" {
  rest_api_id = aws_api_gateway_rest_api.orders.id
  parent_id   = aws_api_gateway_resource.orders.id
  path_part   = "{order_id}"
}

resource "aws_api_gateway_method" "get_order" {
  rest_api_id      = aws_api_gateway_rest_api.orders.id
  resource_id      = aws_api_gateway_resource.order.id
  http_method      = "GET"
  operation_name   = "get_order"
  authorization    = "NONE"
  api_key_required = true

  request_parameters = { "method.request.path.order_id" = true }
}

resource "aws_api_gateway_integration" "get_order" {
  rest_api_id = aws_api_gateway_rest_api.orders.id
  resource_id = aws_api_gateway_resource.order.id
  http_method = aws_api_gateway_method.get_order.http_method
  type        = "MOCK"

  request_templates = {
    "application/json" = <<-EOT
      #if($input.params('order_id') == "1001")
      {"statusCode": 200}
      #else
      {"statusCode": 404}
      #end
    EOT
  }
}

locals {
  order_responses = {
    "200" = { order_id = "1001", status = "shipped", delivery = "tomorrow" }
    "404" = { message = "There is no order with this number" }
  }
}

resource "aws_api_gateway_method_response" "get_order" {
  for_each = local.order_responses

  rest_api_id = aws_api_gateway_rest_api.orders.id
  resource_id = aws_api_gateway_resource.order.id
  http_method = aws_api_gateway_method.get_order.http_method
  status_code = each.key

  response_models = { "application/json" = "Empty" }
}

resource "aws_api_gateway_integration_response" "get_order" {
  for_each = local.order_responses

  rest_api_id = aws_api_gateway_rest_api.orders.id
  resource_id = aws_api_gateway_resource.order.id
  http_method = aws_api_gateway_method.get_order.http_method
  status_code = aws_api_gateway_method_response.get_order[each.key].status_code

  # The response without a pattern is the default.
  selection_pattern  = each.key == "200" ? null : each.key
  response_templates = { "application/json" = jsonencode(each.value) }

  depends_on = [aws_api_gateway_integration.get_order]
}

resource "aws_api_gateway_deployment" "orders" {
  rest_api_id = aws_api_gateway_rest_api.orders.id

  # Deploys the API again when it changes. The hash uses only values that this file sets, because AWS
  # fills in the others after the first apply. If you set more arguments, such as `uri`, add them here.
  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.orders.path_part,
      aws_api_gateway_resource.order.path_part,
      aws_api_gateway_method.get_order.http_method,
      aws_api_gateway_method.get_order.operation_name,
      aws_api_gateway_method.get_order.authorization,
      aws_api_gateway_method.get_order.api_key_required,
      aws_api_gateway_method.get_order.request_parameters,
      aws_api_gateway_integration.get_order.type,
      aws_api_gateway_integration.get_order.request_templates,
      { for k, v in aws_api_gateway_method_response.get_order : k => v.response_models },
      { for k, v in aws_api_gateway_integration_response.get_order : k => v.response_templates },
      # AWS returns an empty string for a pattern that is not set.
      { for k, v in aws_api_gateway_integration_response.get_order : k => try(coalesce(v.selection_pattern), "") },
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_stage" "orders" {
  rest_api_id   = aws_api_gateway_rest_api.orders.id
  deployment_id = aws_api_gateway_deployment.orders.id
  stage_name    = "v1"

  tags = local.tags
}

resource "aws_api_gateway_method_settings" "orders" {
  rest_api_id = aws_api_gateway_rest_api.orders.id
  stage_name  = aws_api_gateway_stage.orders.stage_name
  method_path = "*/*"

  settings {
    throttling_rate_limit  = 10
    throttling_burst_limit = 10
  }
}

resource "aws_api_gateway_api_key" "orders" {
  name        = "${local.name}-orders"
  description = "Key that the AgentCore gateway sends to the orders API"

  tags = local.tags
}

resource "aws_api_gateway_usage_plan" "orders" {
  name = "${local.name}-orders"

  api_stages {
    api_id = aws_api_gateway_rest_api.orders.id
    stage  = aws_api_gateway_stage.orders.stage_name
  }

  tags = local.tags
}

resource "aws_api_gateway_usage_plan_key" "orders" {
  key_id        = aws_api_gateway_api_key.orders.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.orders.id
}

################################################################################
# Agent Code
################################################################################

# See the README for the commands that create the `build` directory.
data "archive_file" "agent" {
  type        = "zip"
  source_dir  = "${path.module}/build"
  excludes    = ["**/__pycache__/**"]
  output_path = "${path.module}/.terraform/agent.zip"

  # AgentCore must be able to read each file.
  output_file_mode = "0644"
}

resource "aws_s3_object" "agent" {
  bucket = module.code_bucket.s3_bucket_id
  key    = "agent.zip"

  source      = data.archive_file.agent.output_path
  source_hash = data.archive_file.agent.output_base64sha256

  tags = local.tags

  # The file gets a version ID only if versioning is on before the upload.
  depends_on = [module.code_bucket]
}

# The code is not sensitive, so the bucket uses the default encryption of Amazon S3.
#trivy:ignore:AWS-0132
module "code_bucket" {
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "~> 5.18"

  bucket = local.bucket_name

  # For the example only: lets `terraform destroy` delete the code.
  force_destroy = true

  attach_deny_insecure_transport_policy = true

  # Each upload gets a version ID, which deploys a new version of the agent.
  versioning = { enabled = true }

  tags = local.tags
}
