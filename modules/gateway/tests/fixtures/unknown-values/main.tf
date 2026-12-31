# This block is not in versions.tf, because CI treats each directory with that file as a module.
terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.63"
    }
  }
}

# The outputs of these resources are unknown until they are applied.
resource "terraform_data" "value" {
  input = "arn:aws:lambda:us-east-1:123456789012:function:orders"
}

resource "terraform_data" "schema" {
  input = jsonencode({ type = "object", properties = { id = { type = "string" } } })
}

module "gateway" {
  source = "../../.."

  name        = "tools"
  kms_key_arn = terraform_data.value.output

  interceptor_configuration   = [{ lambda_arn = terraform_data.value.output, interception_points = ["REQUEST"] }]
  policy_engine_configuration = { arn = terraform_data.value.output, mode = "ENFORCE" }

  targets = {
    orders = {
      target_configuration = { mcp = { lambda = {
        lambda_arn  = terraform_data.value.output
        tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = terraform_data.schema.output }] }
      } } }
    }
    api = {
      target_configuration              = { mcp = { open_api_schema = { s3 = { uri = terraform_data.value.output } } } }
      credential_provider_configuration = { api_key = { provider_arn = terraform_data.value.output, secret_arn = terraform_data.value.output } }
    }
  }

  create_resource_policy     = true
  resource_policy_statements = { Caller = { principals = [{ type = "AWS", identifiers = [terraform_data.value.output] }] } }
}

module "http" {
  source = "../../.."

  name            = "agents"
  protocol_type   = null
  create_iam_role = false
  iam_role_arn    = terraform_data.value.output

  targets = {
    support = {
      target_configuration              = { http = { agentcore_runtime = { arn = terraform_data.value.output } } }
      credential_provider_configuration = { gateway_iam_role = {} }
    }
  }

  rules = { all = { priority = 1, match_principals = [{ arn = terraform_data.value.output }], route_to_target = { static_route = { target_name = "support" } } } }
}
