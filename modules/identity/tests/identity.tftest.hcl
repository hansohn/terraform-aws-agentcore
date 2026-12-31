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
}

variables {
  tags = {
    Environment = "test"
  }
}

run "disabled" {
  command = plan

  variables {
    create                       = false
    workload_identities          = { agent = {} }
    api_key_credential_providers = { search = { api_key_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
    oauth2_credential_providers  = { github = { credential_provider_vendor = "GithubOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_workload_identity.this) + length(aws_bedrockagentcore_api_key_credential_provider.this) + length(aws_bedrockagentcore_oauth2_credential_provider.this) == 0
    error_message = "No resources should be planned when create is false."
  }

  assert {
    condition     = output.token_vault_arn == null && output.workload_identity_directory_arn == null && length(output.workload_identities) == 0
    error_message = "Outputs should be empty when create is false."
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_bedrockagentcore_workload_identity.this) + length(aws_bedrockagentcore_api_key_credential_provider.this) + length(aws_bedrockagentcore_oauth2_credential_provider.this) == 0
    error_message = "Nothing should be created by default."
  }

  assert {
    condition     = output.token_vault_arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default" && output.workload_identity_directory_arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:workload-identity-directory/default"
    error_message = "The ARNs of the vault and the directory should be those of the account."
  }
}

run "workload_identity_and_api_key" {
  command = apply

  variables {
    workload_identities = {
      agent = { name = "billing.agent", allowed_resource_oauth2_return_urls = ["https://app.example.com/callback"], tags = { Team = "billing" } }
    }
    api_key_credential_providers = { search = { api_key_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
  }

  assert {
    condition     = output.workload_identities["agent"].name == "billing.agent" && aws_bedrockagentcore_workload_identity.this["agent"].tags["Team"] == "billing" && aws_bedrockagentcore_workload_identity.this["agent"].tags["Environment"] == "test"
    error_message = "The identity should have its own name and tags."
  }

  assert {
    condition = (
      aws_bedrockagentcore_api_key_credential_provider.this["search"].name == "search" &&
      aws_bedrockagentcore_api_key_credential_provider.this["search"].api_key_secret_source == "EXTERNAL" &&
      aws_bedrockagentcore_api_key_credential_provider.this["search"].api_key_secret_config[0].json_key == "KEY"
    )
    error_message = "The API key should come from the secret."
  }
}

run "vendors" {
  command = apply

  variables {
    oauth2_credential_providers = {
      atlassian  = { credential_provider_vendor = "AtlassianOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }
      github     = { credential_provider_vendor = "GithubOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }
      google     = { credential_provider_vendor = "GoogleOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }
      linkedin   = { credential_provider_vendor = "LinkedinOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }
      salesforce = { credential_provider_vendor = "SalesforceOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }
      slack      = { credential_provider_vendor = "SlackOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }
      spotify    = { credential_provider_vendor = "SpotifyOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }
      microsoft  = { credential_provider_vendor = "MicrosoftOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, tenant_id = "tenant" }
      okta       = { credential_provider_vendor = "OktaOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, issuer = "https://example.okta.com", authorization_endpoint = "https://example.okta.com/authorize", token_endpoint = "https://example.okta.com/token" }
    }
  }

  assert {
    condition = alltrue([
      for k, v in aws_bedrockagentcore_oauth2_credential_provider.this : length(flatten([
        v.oauth2_provider_config[0].atlassian_oauth2_provider_config,
        v.oauth2_provider_config[0].custom_oauth2_provider_config,
        v.oauth2_provider_config[0].github_oauth2_provider_config,
        v.oauth2_provider_config[0].google_oauth2_provider_config,
        v.oauth2_provider_config[0].included_oauth2_provider_config,
        v.oauth2_provider_config[0].linkedin_oauth2_provider_config,
        v.oauth2_provider_config[0].microsoft_oauth2_provider_config,
        v.oauth2_provider_config[0].salesforce_oauth2_provider_config,
        v.oauth2_provider_config[0].slack_oauth2_provider_config,
      ])) == 1
    ])
    error_message = "Each vendor should have exactly one configuration block."
  }

  assert {
    condition     = aws_bedrockagentcore_oauth2_credential_provider.this["google"].oauth2_provider_config[0].google_oauth2_provider_config[0].client_secret_source == "EXTERNAL"
    error_message = "The client secret should come from the secret."
  }

  assert {
    condition     = nonsensitive(aws_bedrockagentcore_oauth2_credential_provider.this["microsoft"].oauth2_provider_config[0].microsoft_oauth2_provider_config[0].tenant_id) == "tenant"
    error_message = "The tenant should be sent."
  }

  assert {
    condition     = aws_bedrockagentcore_oauth2_credential_provider.this["okta"].oauth2_provider_config[0].included_oauth2_provider_config[0].issuer == "https://example.okta.com"
    error_message = "A vendor without a block of its own should use the included block."
  }
}

run "custom_discovery_url" {
  command = apply

  variables {
    oauth2_credential_providers = {
      idp = {
        credential_provider_vendor = "CustomOauth2"
        client_id                  = "id"
        client_secret_config       = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }
        custom_oauth2_provider_config = {
          oauth_discovery                    = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }
          on_behalf_of_token_exchange_config = { grant_type = "TOKEN_EXCHANGE", token_exchange_grant_type_config = { actor_token_content = "M2M", actor_token_scopes = ["agent"] } }
          private_endpoint                   = { managed_vpc_resource = { subnet_ids = ["subnet-1"], vpc_identifier = "vpc-1" } }
          private_endpoint_overrides         = { "token.example.com" = { self_managed_lattice_resource = { resource_configuration_identifier = "rcfg-1" } } }
        }
      }
    }
  }

  assert {
    condition = (
      aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].oauth_discovery[0].discovery_url == "https://idp.example.com/.well-known/openid-configuration" &&
      aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].on_behalf_of_token_exchange_config[0].token_exchange_grant_type_config[0].actor_token_content == "M2M"
    )
    error_message = "The discovery URL and the token exchange should be sent."
  }

  assert {
    condition = (
      aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].private_endpoint[0].managed_vpc_resource[0].endpoint_ip_address_type == "IPV4" &&
      aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].private_endpoint_override[0].domain == "token.example.com"
    )
    error_message = "The private endpoints should be sent."
  }
}

run "custom_private_key" {
  command = apply

  variables {
    oauth2_credential_providers = {
      idp = {
        credential_provider_vendor = "CustomOauth2"
        client_id                  = "id"
        custom_oauth2_provider_config = {
          client_authentication_method = "PRIVATE_KEY_JWT"
          oauth_discovery = { authorization_server_metadata = {
            issuer                 = "https://idp.example.com"
            authorization_endpoint = "https://idp.example.com/authorize"
            token_endpoint         = "https://idp.example.com/token"
          } }
          private_key_jwt_config = { kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/1" }
        }
      }
    }
  }

  assert {
    condition = (
      length(aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_secret_config) == 0 &&
      aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].private_key_jwt_config[0].private_key_source[0].kms_key_source[0].kms_key_arn == "arn:aws:kms:us-east-1:123456789012:key/1"
    )
    error_message = "A client that signs with a KMS key should have no client secret."
  }
}

run "custom_iam_token" {
  command = plan

  variables {
    oauth2_credential_providers = {
      idp = {
        credential_provider_vendor = "CustomOauth2"
        custom_oauth2_provider_config = {
          client_authentication_method = "AWS_IAM_ID_TOKEN_JWT"
          oauth_discovery              = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }
        }
      }
    }
  }
  assert {
    condition     = aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_authentication_method == "AWS_IAM_ID_TOKEN_JWT" && aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_secret_source == null && length(aws_bedrockagentcore_oauth2_credential_provider.this["idp"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_secret_config) == 0
    error_message = "A client that uses an IAM token should have no client secret."
  }
}

# Values from resources in the same apply are unknown at plan time.
run "unknown_values" {
  command = plan

  module {
    source = "./tests/fixtures/unknown-values"
  }
}

################################################################################
# Validation
################################################################################

run "rejects_short_identity_name" {
  command = plan
  variables {
    workload_identities = { ab = {} }
  }
  expect_failures = [var.workload_identities]
}

run "rejects_duplicate_identity_names" {
  command = plan
  variables {
    workload_identities = { a = { name = "agent" }, b = { name = "agent" } }
  }
  expect_failures = [var.workload_identities]
}

run "rejects_api_key_name_with_period" {
  command = plan
  variables {
    api_key_credential_providers = { "a.b" = { api_key_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
  }
  expect_failures = [var.api_key_credential_providers]
}

run "rejects_duplicate_api_key_names" {
  command = plan
  variables {
    api_key_credential_providers = { a = { name = "x", api_key_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }, b = { name = "x", api_key_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
  }
  expect_failures = [var.api_key_credential_providers]
}

run "rejects_custom_without_configuration" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_configuration_on_vendor" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "GithubOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, custom_oauth2_provider_config = { oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_missing_client_secret" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "GithubOauth2", client_id = "id" } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_client_secret_with_private_key" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, custom_oauth2_provider_config = { client_authentication_method = "PRIVATE_KEY_JWT", oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }, private_key_jwt_config = { kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/1" } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_private_key_method_without_key" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", custom_oauth2_provider_config = { client_authentication_method = "PRIVATE_KEY_JWT", oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_empty_discovery" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, custom_oauth2_provider_config = { oauth_discovery = {} } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_override_without_private_endpoint" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, custom_oauth2_provider_config = { oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }, private_endpoint_overrides = { "a.example.com" = { self_managed_lattice_resource = { resource_configuration_identifier = "rcfg-1" } } } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_tenant_on_google" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "GoogleOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, tenant_id = "t" } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_issuer_on_google" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "GoogleOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, issuer = "https://a.example.com" } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_private_key_without_client_id" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", custom_oauth2_provider_config = { client_authentication_method = "PRIVATE_KEY_JWT", oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }, private_key_jwt_config = { kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/1" } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_key_with_other_method" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, custom_oauth2_provider_config = { client_authentication_method = "CLIENT_SECRET_POST", oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }, private_key_jwt_config = { kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/1" } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_two_discovery_sources" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, custom_oauth2_provider_config = { oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration", authorization_server_metadata = { issuer = "https://a", authorization_endpoint = "https://a/authorize", token_endpoint = "https://a/token" } } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_two_authentication_methods" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { credential_provider_vendor = "CustomOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" }, custom_oauth2_provider_config = { client_authentication_method = "CLIENT_SECRET_POST", oauth_discovery = { authorization_server_metadata = { issuer = "https://a", authorization_endpoint = "https://a/authorize", token_endpoint = "https://a/token", token_endpoint_auth_methods = ["client_secret_post"] } } } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_oauth_name_with_period" {
  command = plan
  variables {
    oauth2_credential_providers = { "a.b" = { credential_provider_vendor = "GithubOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}

run "rejects_duplicate_oauth_names" {
  command = plan
  variables {
    oauth2_credential_providers = { a = { name = "x", credential_provider_vendor = "GithubOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } }, b = { name = "x", credential_provider_vendor = "GithubOauth2", client_id = "id", client_secret_config = { secret_id = "arn:aws:secretsmanager:us-east-1:123456789012:secret:agent-abc123", json_key = "KEY" } } }
  }
  expect_failures = [var.oauth2_credential_providers]
}
