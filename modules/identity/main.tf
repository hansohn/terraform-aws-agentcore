data "aws_partition" "current" {
  count = var.create ? 1 : 0
}

data "aws_caller_identity" "current" {
  count = var.create ? 1 : 0
}

data "aws_region" "current" {
  count = var.create ? 1 : 0

  region = var.region
}

locals {
  agentcore_arn = try("arn:${data.aws_partition.current[0].partition}:bedrock-agentcore:${data.aws_region.current[0].region}:${data.aws_caller_identity.current[0].account_id}", null)

  # Vendors that have a configuration block of their own in the AWS provider.
  oauth2_vendors = [
    "AtlassianOauth2",
    "CustomOauth2",
    "GithubOauth2",
    "GoogleOauth2",
    "LinkedinOauth2",
    "MicrosoftOauth2",
    "SalesforceOauth2",
    "SlackOauth2",
  ]
}

################################################################################
# Workload Identity
################################################################################

resource "aws_bedrockagentcore_workload_identity" "this" {
  for_each = { for k, v in var.workload_identities : k => v if var.create }

  region = var.region

  name                                = each.value.name != null ? each.value.name : each.key
  allowed_resource_oauth2_return_urls = each.value.allowed_resource_oauth2_return_urls

  tags = merge(var.tags, each.value.tags)
}

################################################################################
# API Key Credential Provider
################################################################################

resource "aws_bedrockagentcore_api_key_credential_provider" "this" {
  for_each = { for k, v in var.api_key_credential_providers : k => v if var.create }

  region = var.region

  name                  = each.value.name != null ? each.value.name : each.key
  api_key_secret_source = "EXTERNAL"

  api_key_secret_config {
    secret_id = each.value.api_key_secret_config.secret_id
    json_key  = each.value.api_key_secret_config.json_key
  }

  tags = merge(var.tags, each.value.tags)
}

################################################################################
# OAuth2 Credential Provider
################################################################################

resource "aws_bedrockagentcore_oauth2_credential_provider" "this" {
  for_each = { for k, v in var.oauth2_credential_providers : k => v if var.create }

  region = var.region

  name                       = each.value.name != null ? each.value.name : each.key
  credential_provider_vendor = each.value.credential_provider_vendor

  oauth2_provider_config {
    dynamic "atlassian_oauth2_provider_config" {
      for_each = each.value.credential_provider_vendor == "AtlassianOauth2" ? [1] : []

      content {
        client_id            = each.value.client_id
        client_secret_source = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    dynamic "github_oauth2_provider_config" {
      for_each = each.value.credential_provider_vendor == "GithubOauth2" ? [1] : []

      content {
        client_id            = each.value.client_id
        client_secret_source = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    dynamic "google_oauth2_provider_config" {
      for_each = each.value.credential_provider_vendor == "GoogleOauth2" ? [1] : []

      content {
        client_id            = each.value.client_id
        client_secret_source = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    dynamic "linkedin_oauth2_provider_config" {
      for_each = each.value.credential_provider_vendor == "LinkedinOauth2" ? [1] : []

      content {
        client_id            = each.value.client_id
        client_secret_source = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    dynamic "salesforce_oauth2_provider_config" {
      for_each = each.value.credential_provider_vendor == "SalesforceOauth2" ? [1] : []

      content {
        client_id            = each.value.client_id
        client_secret_source = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    dynamic "slack_oauth2_provider_config" {
      for_each = each.value.credential_provider_vendor == "SlackOauth2" ? [1] : []

      content {
        client_id            = each.value.client_id
        client_secret_source = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    dynamic "microsoft_oauth2_provider_config" {
      for_each = each.value.credential_provider_vendor == "MicrosoftOauth2" ? [1] : []

      content {
        tenant_id            = each.value.tenant_id
        client_id            = each.value.client_id
        client_secret_source = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    # All vendors that do not have a block of their own.
    dynamic "included_oauth2_provider_config" {
      for_each = !contains(local.oauth2_vendors, each.value.credential_provider_vendor) ? [1] : []

      content {
        issuer                 = each.value.issuer
        authorization_endpoint = each.value.authorization_endpoint
        token_endpoint         = each.value.token_endpoint
        client_id              = each.value.client_id
        client_secret_source   = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }
      }
    }

    dynamic "custom_oauth2_provider_config" {
      iterator = custom
      for_each = each.value.custom_oauth2_provider_config != null ? [each.value.custom_oauth2_provider_config] : []

      content {
        client_authentication_method = custom.value.client_authentication_method
        client_id                    = each.value.client_id
        client_secret_source         = each.value.client_secret_config != null ? "EXTERNAL" : null

        dynamic "client_secret_config" {
          for_each = each.value.client_secret_config != null ? [each.value.client_secret_config] : []

          content {
            secret_id = client_secret_config.value.secret_id
            json_key  = client_secret_config.value.json_key
          }
        }

        dynamic "oauth_discovery" {
          for_each = [custom.value.oauth_discovery]

          content {
            discovery_url = oauth_discovery.value.discovery_url

            dynamic "authorization_server_metadata" {
              for_each = oauth_discovery.value.authorization_server_metadata != null ? [oauth_discovery.value.authorization_server_metadata] : []

              content {
                issuer                      = authorization_server_metadata.value.issuer
                authorization_endpoint      = authorization_server_metadata.value.authorization_endpoint
                token_endpoint              = authorization_server_metadata.value.token_endpoint
                response_types              = authorization_server_metadata.value.response_types
                token_endpoint_auth_methods = authorization_server_metadata.value.token_endpoint_auth_methods
              }
            }
          }
        }

        dynamic "on_behalf_of_token_exchange_config" {
          for_each = custom.value.on_behalf_of_token_exchange_config != null ? [custom.value.on_behalf_of_token_exchange_config] : []

          content {
            grant_type = on_behalf_of_token_exchange_config.value.grant_type

            dynamic "token_exchange_grant_type_config" {
              for_each = on_behalf_of_token_exchange_config.value.token_exchange_grant_type_config != null ? [on_behalf_of_token_exchange_config.value.token_exchange_grant_type_config] : []

              content {
                actor_token_content = token_exchange_grant_type_config.value.actor_token_content
                actor_token_scopes  = token_exchange_grant_type_config.value.actor_token_scopes
              }
            }
          }
        }

        dynamic "private_endpoint" {
          for_each = custom.value.private_endpoint != null ? [custom.value.private_endpoint] : []

          content {
            dynamic "managed_vpc_resource" {
              for_each = private_endpoint.value.managed_vpc_resource != null ? [private_endpoint.value.managed_vpc_resource] : []

              content {
                endpoint_ip_address_type = managed_vpc_resource.value.endpoint_ip_address_type
                routing_domain           = managed_vpc_resource.value.routing_domain
                security_group_ids       = managed_vpc_resource.value.security_group_ids
                subnet_ids               = managed_vpc_resource.value.subnet_ids
                tags                     = managed_vpc_resource.value.tags
                vpc_identifier           = managed_vpc_resource.value.vpc_identifier
              }
            }

            dynamic "self_managed_lattice_resource" {
              for_each = private_endpoint.value.self_managed_lattice_resource != null ? [private_endpoint.value.self_managed_lattice_resource] : []

              content {
                resource_configuration_identifier = self_managed_lattice_resource.value.resource_configuration_identifier
              }
            }
          }
        }

        dynamic "private_endpoint_override" {
          for_each = custom.value.private_endpoint_overrides

          content {
            domain = private_endpoint_override.key

            private_endpoint {
              dynamic "managed_vpc_resource" {
                for_each = private_endpoint_override.value.managed_vpc_resource != null ? [private_endpoint_override.value.managed_vpc_resource] : []

                content {
                  endpoint_ip_address_type = managed_vpc_resource.value.endpoint_ip_address_type
                  routing_domain           = managed_vpc_resource.value.routing_domain
                  security_group_ids       = managed_vpc_resource.value.security_group_ids
                  subnet_ids               = managed_vpc_resource.value.subnet_ids
                  tags                     = managed_vpc_resource.value.tags
                  vpc_identifier           = managed_vpc_resource.value.vpc_identifier
                }
              }

              dynamic "self_managed_lattice_resource" {
                for_each = private_endpoint_override.value.self_managed_lattice_resource != null ? [private_endpoint_override.value.self_managed_lattice_resource] : []

                content {
                  resource_configuration_identifier = self_managed_lattice_resource.value.resource_configuration_identifier
                }
              }
            }
          }
        }

        dynamic "private_key_jwt_config" {
          for_each = custom.value.private_key_jwt_config != null ? [custom.value.private_key_jwt_config] : []

          content {
            signing_algorithm         = private_key_jwt_config.value.signing_algorithm
            additional_header_claims  = private_key_jwt_config.value.additional_header_claims
            additional_payload_claims = private_key_jwt_config.value.additional_payload_claims

            private_key_source {
              kms_key_source {
                kms_key_arn = private_key_jwt_config.value.kms_key_arn
              }
            }
          }
        }
      }
    }
  }

  tags = merge(var.tags, each.value.tags)
}
