terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.50"
    }
  }
}

resource "terraform_data" "unknown" {
  input = "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345"
}

module "policy" {
  source = "../../.."

  name = "support"

  policies = {
    read = {
      definition = {
        cedar = {
          statement = "permit(principal, action, resource == AgentCore::Gateway::\"${terraform_data.unknown.output}\");"
        }
      }
    }
  }
}
