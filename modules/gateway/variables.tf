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
# Gateway
################################################################################

variable "name" {
  description = "Name of the gateway. Changing this forces a new gateway"
  type        = string
  default     = ""

  validation {
    condition     = !var.create || can(regex("^([0-9a-zA-Z]-?){1,100}$", var.name))
    error_message = "`name` is required when `create` is `true`. It must have at most 100 letters, numbers and single hyphens, and must not start with a hyphen."
  }
}

variable "description" {
  description = "Description of the gateway"
  type        = string
  default     = null
}

variable "protocol_type" {
  description = "Protocol of the gateway. `MCP` combines all targets into one MCP server and accepts only `mcp` targets. Set `null` to also use `http` and `inference` targets. Changing this forces a new gateway"
  type        = string
  default     = "MCP"

  validation {
    condition     = var.protocol_type == null ? true : var.protocol_type == "MCP"
    error_message = "`protocol_type` must be `MCP` or `null`."
  }
}

variable "authorizer_type" {
  description = "How callers sign in: `AWS_IAM`, `CUSTOM_JWT`, `AUTHENTICATE_ONLY` or `NONE`. `NONE` lets anyone on the internet call the gateway. Changing this forces a new gateway"
  type        = string
  default     = "AWS_IAM"
  nullable    = false

  validation {
    condition     = contains(["AWS_IAM", "CUSTOM_JWT", "AUTHENTICATE_ONLY", "NONE"], var.authorizer_type)
    error_message = "`authorizer_type` must be `AWS_IAM`, `CUSTOM_JWT`, `AUTHENTICATE_ONLY` or `NONE`."
  }

  validation {
    condition     = (var.authorizer_type == "CUSTOM_JWT") == (var.authorizer_configuration != null)
    error_message = "`authorizer_configuration` is required when `authorizer_type` is `CUSTOM_JWT`, and is not valid for other types."
  }
}

variable "authorizer_configuration" {
  description = "JWT authorization for callers. Required when `authorizer_type` is `CUSTOM_JWT`. Tokens must match every rule that you set"
  type = object({
    custom_jwt_authorizer = object({
      discovery_url    = string
      allowed_audience = optional(set(string))
      allowed_clients  = optional(set(string))
      allowed_scopes   = optional(set(string))
      allowed_workload_configuration = optional(object({
        hosting_environments = optional(list(string), [])
        workload_identities  = optional(list(string))
      }))
      custom_claims = optional(list(object({
        inbound_token_claim_name       = string
        inbound_token_claim_value_type = string
        claim_match_operator           = string
        match_value_string             = optional(string)
        match_value_string_list        = optional(set(string))
      })), [])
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
    })
  })
  default = null

  validation {
    condition = var.authorizer_configuration == null || anytrue([
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_audience, []), [])) > 0,
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_clients, []), [])) > 0,
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_scopes, []), [])) > 0,
      length(try(var.authorizer_configuration.custom_jwt_authorizer.custom_claims, [])) > 0,
    ])
    error_message = "`custom_jwt_authorizer` must set at least one of `allowed_audience`, `allowed_clients`, `allowed_scopes` and `custom_claims`. Otherwise any token from the identity provider could be accepted."
  }
}

variable "protocol_configuration" {
  description = "MCP settings. `search_type` `SEMANTIC` adds a tool that finds tools by description. `instructions` tells agents how to use the gateway"
  type = object({
    mcp = object({
      instructions       = optional(string)
      search_type        = optional(string)
      supported_versions = optional(set(string))
      session_configuration = optional(object({
        session_timeout_in_seconds = optional(number)
      }))
      streaming_configuration = optional(object({
        enable_response_streaming = optional(bool)
      }))
    })
  })
  default = null

  validation {
    condition     = var.protocol_configuration == null || var.protocol_type != null
    error_message = "`protocol_configuration` requires `protocol_type` `MCP`."
  }
}

variable "interceptor_configuration" {
  description = "Lambda functions that check or change each request or response, at most 2. `interception_points` has `REQUEST`, `RESPONSE` or both. `pass_request_headers` also sends the request headers, which can contain the token of the caller"
  type = list(object({
    lambda_arn           = string
    interception_points  = set(string)
    pass_request_headers = optional(bool)
  }))
  default  = []
  nullable = false

  validation {
    condition     = length(var.interceptor_configuration) <= 2
    error_message = "`interceptor_configuration` can have at most 2 entries."
  }
}

variable "policy_engine_configuration" {
  description = "Policy engine that decides which tools each caller can use. `mode` is `LOG_ONLY` or `ENFORCE`"
  type = object({
    arn  = string
    mode = string
  })
  default = null
}

variable "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the gateway. AWS uses its own key by default"
  type        = string
  default     = null
}

variable "exception_level" {
  description = "Set `DEBUG` to return detailed errors to callers. Do not use it in production"
  type        = string
  default     = null
}

variable "timeouts" {
  description = "Create, update and delete timeouts of the gateway"
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

################################################################################
# Gateway Target
################################################################################

variable "targets" {
  description = "A map of targets to create. The key is the default `name`. Each entry sets one type of target. `gateway_iam_role`, `api_key`, `oauth`, `caller_iam_credentials` or `jwt_passthrough` is how the gateway signs in to the target, and a Lambda function uses `gateway_iam_role` by default. `input_schema` and `output_schema` are JSON Schema strings. `secret_arn` lets the IAM role read the secret of the credential. Set it, unless `source_iam_role_policy_documents` allows that. See the module README for examples"
  type = map(object({
    name        = optional(string)
    description = optional(string)
    target_configuration = object({
      http = optional(object({
        agentcore_runtime = optional(object({
          arn       = string
          qualifier = optional(string)
          schema = optional(object({
            inline_payload = optional(string)
            s3 = optional(object({
              uri                     = string
              bucket_owner_account_id = optional(string)
            }))
          }))
        }))
        passthrough = optional(object({
          endpoint                                   = string
          protocol_type                              = string
          static_query_parameters                    = optional(map(string))
          static_query_parameter_conflict_resolution = optional(string)
          schema = optional(object({
            inline_payload = optional(string)
            s3 = optional(object({
              uri                     = string
              bucket_owner_account_id = optional(string)
            }))
          }))
          stickiness_configuration = optional(object({
            identifier           = string
            timeout              = optional(number)
            composite_identifier = optional(set(string))
          }))
        }))
      }))
      inference = optional(object({
        connector = optional(object({
          connector_id = string
        }))
        provider = optional(object({
          endpoint = string
          model_mapping = optional(object({
            provider_prefix = optional(object({
              separator = optional(string)
              strip     = optional(bool)
            }))
          }))
          operations = optional(list(object({
            path          = string
            provider_path = optional(string)
            models        = optional(list(string), [])
          })), [])
        }))
      }))
      mcp = optional(object({
        api_gateway = optional(object({
          rest_api_id = string
          stage       = string
          tool_filters = list(object({
            filter_path = string
            methods     = list(string)
          }))
          tool_overrides = optional(list(object({
            name        = string
            description = optional(string)
            method      = string
            path        = string
          })), [])
        }))
        connector = optional(object({
          connector_id = string
          version      = optional(string)
          enabled      = optional(list(string))
          configurations = list(object({
            name             = string
            description      = optional(string)
            parameter_values = optional(string)
            parameter_overrides = optional(list(object({
              path        = string
              description = optional(string)
              visible     = optional(bool)
            })), [])
          }))
        }))
        lambda = optional(object({
          lambda_arn = string
          tool_schema = object({
            inline_payload = optional(list(object({
              name          = string
              description   = string
              input_schema  = string
              output_schema = optional(string)
            })), [])
            s3 = optional(object({
              uri                     = string
              bucket_owner_account_id = optional(string)
            }))
          })
        }))
        mcp_server = optional(object({
          endpoint          = string
          listing_mode      = optional(string)
          resource_priority = optional(number)
          mcp_tool_schema = optional(object({
            inline_payload = optional(string)
            s3 = optional(object({
              uri                     = string
              bucket_owner_account_id = optional(string)
            }))
          }))
        }))
        open_api_schema = optional(object({
          inline_payload = optional(string)
          s3 = optional(object({
            uri                     = string
            bucket_owner_account_id = optional(string)
          }))
        }))
        smithy_model = optional(object({
          inline_payload = optional(string)
          s3 = optional(object({
            uri                     = string
            bucket_owner_account_id = optional(string)
          }))
        }))
      }))
    })
    credential_provider_configuration = optional(object({
      api_key = optional(object({
        provider_arn              = string
        secret_arn                = optional(string)
        credential_location       = optional(string)
        credential_parameter_name = optional(string)
        credential_prefix         = optional(string)
      }))
      caller_iam_credentials = optional(object({
        service = string
        region  = optional(string)
      }))
      gateway_iam_role = optional(object({
        service = optional(string)
        region  = optional(string)
      }))
      jwt_passthrough = optional(object({}))
      oauth = optional(object({
        provider_arn       = string
        secret_arn         = optional(string)
        grant_type         = optional(string)
        scopes             = set(string)
        default_return_url = optional(string)
        custom_parameters  = optional(map(string))
      }))
    }))
    metadata_configuration = optional(object({
      allowed_query_parameters = optional(set(string))
      allowed_request_headers  = optional(set(string))
      allowed_response_headers = optional(set(string))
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
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.targets : can(regex("^([0-9a-zA-Z]-?){1,100}$", v.name != null ? v.name : k))])
    error_message = "Each target name must have at most 100 letters, numbers and single hyphens, and must not start with a hyphen."
  }

  validation {
    condition     = length(distinct([for k, v in var.targets : v.name != null ? v.name : k])) == length(var.targets)
    error_message = "Each target must have a different name."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : length([for s in [try(v.target_configuration.http.agentcore_runtime, null) != null, try(v.target_configuration.http.passthrough, null) != null, try(v.target_configuration.inference.connector, null) != null, try(v.target_configuration.inference.provider, null) != null, try(v.target_configuration.mcp.api_gateway, null) != null, try(v.target_configuration.mcp.connector, null) != null, try(v.target_configuration.mcp.lambda, null) != null, try(v.target_configuration.mcp.mcp_server, null) != null, try(v.target_configuration.mcp.open_api_schema, null) != null, try(v.target_configuration.mcp.smithy_model, null) != null] : s if s]) == 1])
    error_message = "Each `target_configuration` must set exactly one type of target, such as `mcp.lambda` or `http.agentcore_runtime`."
  }

  validation {
    condition     = var.protocol_type == null ? true : alltrue([for v in values(var.targets) : try(v.target_configuration.mcp, null) != null])
    error_message = "A gateway with `protocol_type` `MCP` accepts only `mcp` targets. Set `protocol_type = null` to use `http` and `inference` targets."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : v.credential_provider_configuration == null ? true : length([for s in [try(v.credential_provider_configuration.api_key, null) != null, try(v.credential_provider_configuration.caller_iam_credentials, null) != null, try(v.credential_provider_configuration.gateway_iam_role, null) != null, try(v.credential_provider_configuration.jwt_passthrough, null) != null, try(v.credential_provider_configuration.oauth, null) != null] : s if s]) == 1])
    error_message = "Each `credential_provider_configuration` must set exactly one type of credential."
  }

  validation {
    condition = alltrue(flatten([for v in values(var.targets) : [
      for kind in ["http.agentcore_runtime", "inference.connector", "inference.provider", "mcp.smithy_model"] :
      try(v.target_configuration[split(".", kind)[0]][split(".", kind)[1]], null) == null || v.credential_provider_configuration != null
    ]]))
    error_message = "An `agentcore_runtime`, `inference` or `smithy_model` target requires `credential_provider_configuration`."
  }

  # From https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-outbound-auth.html
  validation {
    condition = alltrue(flatten([for v in values(var.targets) : [
      for kind, allowed in {
        "http.agentcore_runtime" = ["caller_iam_credentials", "gateway_iam_role", "jwt_passthrough", "oauth"]
        "inference.connector"    = ["api_key", "gateway_iam_role"]
        "inference.provider"     = ["api_key", "gateway_iam_role"]
        "mcp.api_gateway"        = ["api_key", "gateway_iam_role"]
        "mcp.connector"          = ["api_key", "gateway_iam_role", "oauth"]
        "mcp.lambda"             = ["gateway_iam_role"]
        "mcp.mcp_server"         = ["api_key", "gateway_iam_role", "oauth"]
        "mcp.open_api_schema"    = ["api_key", "gateway_iam_role", "oauth"]
        "mcp.smithy_model"       = ["gateway_iam_role", "oauth"]
        } : [
        for name in ["api_key", "caller_iam_credentials", "gateway_iam_role", "jwt_passthrough", "oauth"] :
        try(v.target_configuration[split(".", kind)[0]][split(".", kind)[1]], null) == null ||
        try(v.credential_provider_configuration[name], null) == null || contains(allowed, name)
      ]
    ]]))
    error_message = "This type of target does not support this type of credential. See the table in the module README."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : try(v.credential_provider_configuration.caller_iam_credentials, null) != null ? contains(["AWS_IAM", "AUTHENTICATE_ONLY"], var.authorizer_type) : true])
    error_message = "`caller_iam_credentials` requires `authorizer_type` `AWS_IAM` or `AUTHENTICATE_ONLY`."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : try(v.credential_provider_configuration.jwt_passthrough, null) != null ? contains(["CUSTOM_JWT", "NONE"], var.authorizer_type) : true])
    error_message = "`jwt_passthrough` requires `authorizer_type` `CUSTOM_JWT` or `NONE`."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : try(v.credential_provider_configuration.gateway_iam_role, null) != null && (try(v.target_configuration.mcp.mcp_server, null) != null || try(v.target_configuration.mcp.open_api_schema, null) != null) ? v.credential_provider_configuration.gateway_iam_role.service != null : true])
    error_message = "`gateway_iam_role` requires `service` for an `mcp_server` or `open_api_schema` target, such as `bedrock-agentcore` or `execute-api`."
  }

  validation {
    condition = alltrue(flatten([for v in values(var.targets) : [
      for kind in ["api_gateway", "connector", "lambda", "smithy_model"] :
      try(v.target_configuration.mcp[kind], null) == null || try(v.credential_provider_configuration.gateway_iam_role.service, null) == null
    ]]))
    error_message = "`gateway_iam_role` does not accept `service` for an `api_gateway`, `connector`, `lambda` or `smithy_model` target."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : try(v.credential_provider_configuration.oauth.grant_type, null) == "AUTHORIZATION_CODE" ? v.credential_provider_configuration.oauth.default_return_url != null : true])
    error_message = "`default_return_url` is required when `grant_type` is `AUTHORIZATION_CODE`."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : try(v.target_configuration.mcp.mcp_server.listing_mode, null) == "DYNAMIC" ? try(v.credential_provider_configuration.oauth.grant_type, null) != "AUTHORIZATION_CODE" && try(var.protocol_configuration.mcp.search_type, null) == null : true])
    error_message = "`listing_mode` `DYNAMIC` does not work with `search_type` or the `AUTHORIZATION_CODE` grant type."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : alltrue([for s in [try(v.target_configuration.http.agentcore_runtime.schema, null), try(v.target_configuration.http.passthrough.schema, null), try(v.target_configuration.mcp.mcp_server.mcp_tool_schema, null), try(v.target_configuration.mcp.open_api_schema, null), try(v.target_configuration.mcp.smithy_model, null)] : s == null ? true : (s.inline_payload != null) != (s.s3 != null)])])
    error_message = "Each schema must set exactly one of `inline_payload` and `s3`."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : try(v.target_configuration.mcp.lambda, null) == null ? true : (length(v.target_configuration.mcp.lambda.tool_schema.inline_payload) > 0) != (v.target_configuration.mcp.lambda.tool_schema.s3 != null)])
    error_message = "The `tool_schema` of a Lambda function must set exactly one of `inline_payload` and `s3`."
  }

  validation {
    condition     = alltrue(flatten([for v in values(var.targets) : [for s in flatten([for t in try(v.target_configuration.mcp.lambda.tool_schema.inline_payload, []) : [t.input_schema, t.output_schema]]) : s == null ? true : try(jsondecode(s).type, "") == "object"]]))
    error_message = "Each `input_schema` and `output_schema` must be a JSON Schema with `type` `object`. Use `jsonencode`."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : v.private_endpoint == null ? true : (v.private_endpoint.managed_vpc_resource != null) != (v.private_endpoint.self_managed_lattice_resource != null)])
    error_message = "Each `private_endpoint` must set exactly one of `managed_vpc_resource` and `self_managed_lattice_resource`."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : v.private_endpoint == null]) || var.authorizer_type != "NONE" || length(var.interceptor_configuration) > 0
    error_message = "A target with `private_endpoint` needs an authorizer or an interceptor. Do not use `authorizer_type` `NONE`."
  }
}

################################################################################
# Gateway Rule
################################################################################

variable "rules" {
  description = "A map of rules that choose a target or a configuration bundle for a request. AWS uses the first match in order of `priority`, separately for `route_to_target` and `configuration_bundle`. A request must match both `match_paths` and `match_principals` when both are set. A rule without them matches all requests. The keys of `weighted_route` and `weighted_override` are the names of the variants"
  type = map(object({
    priority    = number
    description = optional(string)
    match_paths = optional(list(string))
    match_principals = optional(list(object({
      arn      = string
      operator = optional(string, "StringEquals")
    })))
    route_to_target = optional(object({
      static_route = optional(object({
        target_name = string
      }))
      weighted_route = optional(map(object({
        target_name = string
        weight      = number
        description = optional(string)
        metadata    = optional(map(string))
      })))
    }))
    configuration_bundle = optional(object({
      static_override = optional(object({
        bundle_arn     = string
        bundle_version = string
      }))
      weighted_override = optional(map(object({
        bundle_arn     = string
        bundle_version = string
        weight         = number
        description    = optional(string)
        metadata       = optional(map(string))
      })))
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(distinct([for v in values(var.rules) : v.priority])) == length(var.rules)
    error_message = "Each rule must have a different `priority`."
  }

  validation {
    condition     = alltrue([for v in values(var.rules) : v.route_to_target != null || v.configuration_bundle != null])
    error_message = "Each rule must set `route_to_target`, `configuration_bundle` or both."
  }

  validation {
    condition = alltrue([for v in values(var.rules) :
      (v.route_to_target == null ? true : (v.route_to_target.static_route != null) != (v.route_to_target.weighted_route != null)) &&
      (v.configuration_bundle == null ? true : (v.configuration_bundle.static_override != null) != (v.configuration_bundle.weighted_override != null))
    ])
    error_message = "Set exactly one of `static_route` and `weighted_route`, and exactly one of `static_override` and `weighted_override`."
  }

  validation {
    condition = alltrue(flatten([for v in values(var.rules) : [
      for w in [try(v.route_to_target.weighted_route, null), try(v.configuration_bundle.weighted_override, null)] :
      w == null ? true : length(w) == 2 && sum(concat([0], values(w)[*].weight)) == 100
    ]]))
    error_message = "`weighted_route` and `weighted_override` must have exactly two entries, and their weights must add up to 100."
  }
}

################################################################################
# Resource Policy
################################################################################

variable "create_resource_policy" {
  description = "Determines whether a resource-based policy is attached to the gateway"
  type        = bool
  default     = false
}

variable "resource_policy_statements" {
  description = "A map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the resource policy. The key is the default `sid`, so use only letters and numbers. The resource is always the gateway. With `authorizer_type` `CUSTOM_JWT`, the principal must be `*`"
  type = map(object({
    sid     = optional(string)
    actions = optional(list(string), ["bedrock-agentcore:InvokeGateway"])
    effect  = optional(string, "Allow")
    principals = list(object({
      type        = string
      identifiers = list(string)
    }))
    condition = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = !var.create || !var.create_resource_policy || length(var.resource_policy_statements) > 0
    error_message = "`create_resource_policy` requires at least one entry in `resource_policy_statements`."
  }
}

################################################################################
# IAM Role
################################################################################

variable "create_iam_role" {
  description = "Determines whether the IAM role that the gateway uses is created"
  type        = bool
  default     = true
}

variable "iam_role_arn" {
  description = "ARN of an existing IAM role for the gateway. Required when `create_iam_role` is `false`"
  type        = string
  default     = null

  validation {
    condition     = !var.create || var.create_iam_role || var.iam_role_arn != null
    error_message = "`iam_role_arn` is required when `create_iam_role` is `false`."
  }
}

variable "iam_role_name" {
  description = "Name to use on the IAM role"
  type        = string
  default     = "agentcore-gateway"
}

variable "iam_role_use_name_prefix" {
  description = "Determines whether the IAM role name (`iam_role_name`) is used as a prefix"
  type        = bool
  default     = true
}

variable "iam_role_path" {
  description = "Path of the IAM role"
  type        = string
  default     = null
}

variable "iam_role_description" {
  description = "Description of the IAM role"
  type        = string
  default     = "Allows an Amazon Bedrock AgentCore gateway to call its targets"
}

variable "iam_role_permissions_boundary" {
  description = "ARN of the policy that is used to set the permissions boundary for the IAM role"
  type        = string
  default     = null
}

variable "iam_role_tags" {
  description = "A map of additional tags to add to the IAM role"
  type        = map(string)
  default     = {}
}

variable "source_iam_role_policy_documents" {
  description = "List of IAM policy documents merged into the IAM role policy. Use it for targets that the module cannot grant access to, such as an MCP server, a connector or an inference target that uses `gateway_iam_role`. Each `sid` must be unique and must not start with `AgentCore`"
  type        = list(string)
  default     = []
}
