variable "create" {
  description = "Determines whether resources will be created (affects all resources)"
  type        = bool
  default     = true
}

variable "region" {
  description = "Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration"
  type        = string
  default     = null
}

variable "tags" {
  description = "A map of tags to add to all resources"
  type        = map(string)
  default     = {}
}

################################################################################
# Workload Identity
################################################################################

variable "workload_identities" {
  description = "A map of workload identities for agents that run outside AgentCore Runtime. AgentCore creates the identity of a runtime or gateway itself. The key is the default `name`. `allowed_resource_oauth2_return_urls` lists the pages of your application that a user can return to after they give consent"
  type = map(object({
    name                                = optional(string)
    allowed_resource_oauth2_return_urls = optional(set(string))
    tags                                = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.workload_identities : can(regex("^[A-Za-z0-9_.-]{3,255}$", v.name != null ? v.name : k))])
    error_message = "Each name must have 3 to 255 letters, numbers, hyphens, periods and underscores."
  }

  validation {
    condition     = length(distinct([for k, v in var.workload_identities : v.name != null ? v.name : k])) == length(var.workload_identities)
    error_message = "Each entry in `workload_identities` must have a different name."
  }
}

################################################################################
# API Key Credential Provider
################################################################################

variable "api_key_credential_providers" {
  description = "A map of API keys that agents can use. The key is the default `name`. The API key is read from the `json_key` of an AWS Secrets Manager secret, so this module does not put it in the Terraform state"
  type = map(object({
    name = optional(string)
    api_key_secret_config = object({
      secret_id = string
      json_key  = string
    })
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.api_key_credential_providers : can(regex("^[a-zA-Z0-9_-]{1,128}$", v.name != null ? v.name : k))])
    error_message = "Each name must have 1 to 128 letters, numbers, hyphens and underscores."
  }

  validation {
    condition     = length(distinct([for k, v in var.api_key_credential_providers : v.name != null ? v.name : k])) == length(var.api_key_credential_providers)
    error_message = "Each entry in `api_key_credential_providers` must have a different name."
  }
}

################################################################################
# OAuth2 Credential Provider
################################################################################

variable "oauth2_credential_providers" {
  description = "A map of OAuth clients that agents can use. The key is the default `name`. `credential_provider_vendor` is a value from the [AWS API](https://docs.aws.amazon.com/bedrock-agentcore-control/latest/APIReference/API_CreateOauth2CredentialProvider.html), such as `GoogleOauth2` or `CustomOauth2`. The client secret is read from the `json_key` of an AWS Secrets Manager secret. `tenant_id` is for `MicrosoftOauth2`. `issuer`, `authorization_endpoint` and `token_endpoint` are for vendors where each customer has their own address, such as `OktaOauth2`"
  type = map(object({
    name                       = optional(string)
    credential_provider_vendor = string
    client_id                  = optional(string)
    client_secret_config = optional(object({
      secret_id = string
      json_key  = string
    }))
    tenant_id              = optional(string)
    issuer                 = optional(string)
    authorization_endpoint = optional(string)
    token_endpoint         = optional(string)

    custom_oauth2_provider_config = optional(object({
      client_authentication_method = optional(string)
      oauth_discovery = object({
        discovery_url = optional(string)
        authorization_server_metadata = optional(object({
          issuer                      = string
          authorization_endpoint      = string
          token_endpoint              = string
          response_types              = optional(set(string))
          token_endpoint_auth_methods = optional(list(string))
        }))
      })
      on_behalf_of_token_exchange_config = optional(object({
        grant_type = string
        token_exchange_grant_type_config = optional(object({
          actor_token_content = string
          actor_token_scopes  = optional(set(string))
        }))
      }))
      private_endpoint = optional(object({
        managed_vpc_resource = optional(object({
          endpoint_ip_address_type = optional(string, "IPV4")
          routing_domain           = optional(string)
          security_group_ids       = optional(set(string))
          subnet_ids               = set(string)
          tags                     = optional(map(string))
          vpc_identifier           = string
        }))
        self_managed_lattice_resource = optional(object({
          resource_configuration_identifier = string
        }))
      }))
      private_endpoint_overrides = optional(map(object({
        managed_vpc_resource = optional(object({
          endpoint_ip_address_type = optional(string, "IPV4")
          routing_domain           = optional(string)
          security_group_ids       = optional(set(string))
          subnet_ids               = set(string)
          tags                     = optional(map(string))
          vpc_identifier           = string
        }))
        self_managed_lattice_resource = optional(object({
          resource_configuration_identifier = string
        }))
      })), {})
      private_key_jwt_config = optional(object({
        kms_key_arn               = string
        signing_algorithm         = optional(string)
        additional_header_claims  = optional(map(string))
        additional_payload_claims = optional(map(string))
      }))
    }))

    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.oauth2_credential_providers : can(regex("^[a-zA-Z0-9_-]{1,128}$", v.name != null ? v.name : k))])
    error_message = "Each name must have 1 to 128 letters, numbers, hyphens and underscores."
  }

  validation {
    condition     = length(distinct([for k, v in var.oauth2_credential_providers : v.name != null ? v.name : k])) == length(var.oauth2_credential_providers)
    error_message = "Each entry in `oauth2_credential_providers` must have a different name."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) :
      (v.credential_provider_vendor == "CustomOauth2") == (v.custom_oauth2_provider_config != null)
    ])
    error_message = "`custom_oauth2_provider_config` is required for `CustomOauth2`, and is not valid for other vendors."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) :
      contains(["PRIVATE_KEY_JWT", "AWS_IAM_ID_TOKEN_JWT"], try(coalesce(v.custom_oauth2_provider_config.client_authentication_method, ""), ""))
      ? v.client_secret_config == null && (v.client_id != null || v.custom_oauth2_provider_config.client_authentication_method == "AWS_IAM_ID_TOKEN_JWT")
      : v.client_id != null && v.client_secret_config != null
    ])
    error_message = "`client_id` and `client_secret_config` are required. The `PRIVATE_KEY_JWT` method needs `client_id` and no client secret. The `AWS_IAM_ID_TOKEN_JWT` method needs no client secret, and `client_id` is optional."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) : v.custom_oauth2_provider_config == null ? true :
      (try(coalesce(v.custom_oauth2_provider_config.client_authentication_method, ""), "") == "PRIVATE_KEY_JWT") ==
      (v.custom_oauth2_provider_config.private_key_jwt_config != null)
    ])
    error_message = "`private_key_jwt_config` is required for the `PRIVATE_KEY_JWT` method, and is not valid for other methods."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) : v.custom_oauth2_provider_config == null ? true :
      (v.custom_oauth2_provider_config.oauth_discovery.discovery_url != null) !=
      (v.custom_oauth2_provider_config.oauth_discovery.authorization_server_metadata != null)
    ])
    error_message = "`oauth_discovery` must set exactly one of `discovery_url` and `authorization_server_metadata`."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) :
      try(v.custom_oauth2_provider_config.client_authentication_method, null) == null ||
      try(v.custom_oauth2_provider_config.oauth_discovery.authorization_server_metadata.token_endpoint_auth_methods, null) == null
    ])
    error_message = "Set only one of `client_authentication_method` and `token_endpoint_auth_methods`."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) : v.custom_oauth2_provider_config == null ? true :
      length(v.custom_oauth2_provider_config.private_endpoint_overrides) == 0 || v.custom_oauth2_provider_config.private_endpoint != null
    ])
    error_message = "`private_endpoint_overrides` requires `private_endpoint`."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) : v.tenant_id == null || v.credential_provider_vendor == "MicrosoftOauth2"
    ])
    error_message = "`tenant_id` is valid only for `MicrosoftOauth2`."
  }

  validation {
    condition = alltrue([
      for v in values(var.oauth2_credential_providers) :
      v.issuer == null && v.authorization_endpoint == null && v.token_endpoint == null ? true : !contains([
        "AtlassianOauth2", "CustomOauth2", "GithubOauth2", "GoogleOauth2",
        "LinkedinOauth2", "MicrosoftOauth2", "SalesforceOauth2", "SlackOauth2",
      ], v.credential_provider_vendor)
    ])
    error_message = "`issuer`, `authorization_endpoint` and `token_endpoint` are not valid for this vendor. For `CustomOauth2`, use `oauth_discovery`."
  }
}
