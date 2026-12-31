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

# The output of this resource is unknown until it is applied.
resource "terraform_data" "value" {
  input = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123"
}

module "identity" {
  source = "../../.."

  workload_identities = { agent = { allowed_resource_oauth2_return_urls = [terraform_data.value.output] } }

  api_key_credential_providers = {
    search = { api_key_secret_config = { secret_id = terraform_data.value.output, json_key = "KEY" } }
  }

  oauth2_credential_providers = {
    github = {
      credential_provider_vendor = "GithubOauth2"
      client_id                  = terraform_data.value.output
      client_secret_config       = { secret_id = terraform_data.value.output, json_key = "KEY" }
    }
    private_key = {
      credential_provider_vendor = "CustomOauth2"
      client_id                  = terraform_data.value.output
      custom_oauth2_provider_config = {
        client_authentication_method = "PRIVATE_KEY_JWT"
        oauth_discovery              = { discovery_url = terraform_data.value.output }
        private_key_jwt_config       = { kms_key_arn = terraform_data.value.output }
      }
    }
  }
}
