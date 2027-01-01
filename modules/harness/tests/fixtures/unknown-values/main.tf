# This block is not in versions.tf, because CI treats each directory with that file as a module.
terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.67"
    }
  }
}

# The outputs of these resources are unknown until they are applied.
resource "terraform_data" "image" {
  input = "123456789012.dkr.ecr.us-east-1.amazonaws.com/agent:v1"
}

resource "terraform_data" "value" {
  input = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/key"
}

module "harness" {
  source = "../../.."

  name                    = "unknown"
  model                   = { bedrock_model_config = { model_id = terraform_data.value.output } }
  system_prompt           = terraform_data.value.output
  container_configuration = { container_uri = terraform_data.image.output }

  tools = {
    browser = { agentcore_browser = { browser_arn = terraform_data.value.output } }
    orders  = { agentcore_gateway = { gateway_arn = terraform_data.value.output } }
    search = {
      remote_mcp = { url = terraform_data.value.output, headers = { x-api-key = "$${${terraform_data.value.output}}" } }
    }
  }

  skills = [
    { git = { url = terraform_data.value.output, auth = { credential_arn = terraform_data.value.output } } },
    { s3 = { uri = terraform_data.value.output } },
  ]

  memory = { agentcore_memory_configuration = { arn = terraform_data.value.output } }

  network_configuration = {
    network_mode = "VPC"
    network_mode_config = {
      security_groups = [terraform_data.value.output]
      subnets         = [terraform_data.value.output]
    }
  }

  iam_role_secret_arns = [terraform_data.value.output]
}

module "api_key" {
  source = "../../.."

  name            = "api_key"
  model           = { openai_model_config = { model_id = "gpt", api_key_arn = terraform_data.value.output } }
  system_prompt   = "You help customers."
  create_iam_role = false
  iam_role_arn    = terraform_data.value.output

  authorizer_configuration = {
    custom_jwt_authorizer = {
      discovery_url   = terraform_data.value.output
      allowed_clients = [terraform_data.value.output]
    }
  }
}
