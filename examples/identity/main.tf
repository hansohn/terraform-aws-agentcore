provider "aws" {
  region = var.region
}

locals {
  name = "agentcore-identity"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

################################################################################
# Identity
################################################################################

module "identity" {
  source = "../../modules/identity"

  workload_identities = {
    example_agent = { allowed_resource_oauth2_return_urls = ["https://example.com/oauth/callback"] }
  }

  api_key_credential_providers = {
    example_search = {
      api_key_secret_config = {
        secret_id = aws_secretsmanager_secret.this.arn
        json_key  = "search_api_key"
      }
    }
  }

  oauth2_credential_providers = {
    example_github = {
      credential_provider_vendor = "GithubOauth2"
      client_id                  = "replace-me"
      client_secret_config = {
        secret_id = aws_secretsmanager_secret.this.arn
        json_key  = "github_client_secret"
      }
    }
  }

  tags = local.tags

  # AgentCore reads the secret, so it must have a value first.
  depends_on = [aws_secretsmanager_secret_version.this]
}

################################################################################
# Secret
################################################################################

resource "aws_secretsmanager_secret" "this" {
  name_prefix = "${local.name}-"
  description = "Credentials for the AgentCore identity example"

  # For the example only: lets `terraform destroy` delete the secret immediately.
  recovery_window_in_days = 0

  tags = local.tags
}

# Placeholders. Set the real values outside Terraform, so that they are not in the state.
resource "aws_secretsmanager_secret_version" "this" {
  secret_id = aws_secretsmanager_secret.this.id
  secret_string = jsonencode({
    search_api_key       = "replace-me"
    github_client_secret = "replace-me"
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}
