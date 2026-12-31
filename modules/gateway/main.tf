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
  partition  = try(data.aws_partition.current[0].partition, "")
  dns_suffix = try(data.aws_partition.current[0].dns_suffix, "")
  account_id = try(data.aws_caller_identity.current[0].account_id, "")
  region     = try(data.aws_region.current[0].region, "")

  agentcore_arn = "arn:${local.partition}:bedrock-agentcore:${local.region}:${local.account_id}"

  create_iam_role = var.create && var.create_iam_role

  # A Lambda function accepts only the role of the gateway, so that is its default.
  targets = {
    for k, v in var.targets : k => merge(v, {
      name = v.name != null ? v.name : k
      credentials = (
        v.credential_provider_configuration != null ? v.credential_provider_configuration :
        try(v.target_configuration.mcp.lambda, null) != null ? {
          api_key                = null
          caller_iam_credentials = null
          gateway_iam_role       = { service = null, region = null }
          jwt_passthrough        = null
          oauth                  = null
        } : null
      )
    }) if var.create
  }
}

################################################################################
# Gateway
################################################################################

resource "aws_bedrockagentcore_gateway" "this" {
  count = var.create ? 1 : 0

  region = var.region

  name            = var.name
  description     = var.description
  role_arn        = local.create_iam_role ? aws_iam_role.this[0].arn : var.iam_role_arn
  authorizer_type = var.authorizer_type
  protocol_type   = var.protocol_type
  kms_key_arn     = var.kms_key_arn
  exception_level = var.exception_level

  dynamic "authorizer_configuration" {
    for_each = var.authorizer_configuration != null ? [var.authorizer_configuration.custom_jwt_authorizer] : []
    iterator = jwt

    content {
      custom_jwt_authorizer {
        discovery_url    = jwt.value.discovery_url
        allowed_audience = jwt.value.allowed_audience
        allowed_clients  = jwt.value.allowed_clients
        allowed_scopes   = jwt.value.allowed_scopes

        dynamic "allowed_workload_configuration" {
          for_each = jwt.value.allowed_workload_configuration != null ? [jwt.value.allowed_workload_configuration] : []

          content {
            workload_identities = allowed_workload_configuration.value.workload_identities

            dynamic "hosting_environment" {
              for_each = allowed_workload_configuration.value.hosting_environments

              content {
                arn = hosting_environment.value
              }
            }
          }
        }

        dynamic "custom_claim" {
          for_each = jwt.value.custom_claims

          content {
            inbound_token_claim_name       = custom_claim.value.inbound_token_claim_name
            inbound_token_claim_value_type = custom_claim.value.inbound_token_claim_value_type

            authorizing_claim_match_value {
              claim_match_operator = custom_claim.value.claim_match_operator

              claim_match_value {
                match_value_string      = custom_claim.value.match_value_string
                match_value_string_list = custom_claim.value.match_value_string_list
              }
            }
          }
        }

        dynamic "private_endpoint" {
          for_each = jwt.value.private_endpoint != null ? [jwt.value.private_endpoint] : []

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

        dynamic "private_endpoint_overrides" {
          for_each = jwt.value.private_endpoint_overrides

          content {
            domain = private_endpoint_overrides.key

            private_endpoint {
              dynamic "managed_vpc_resource" {
                for_each = private_endpoint_overrides.value.managed_vpc_resource != null ? [private_endpoint_overrides.value.managed_vpc_resource] : []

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
                for_each = private_endpoint_overrides.value.self_managed_lattice_resource != null ? [private_endpoint_overrides.value.self_managed_lattice_resource] : []

                content {
                  resource_configuration_identifier = self_managed_lattice_resource.value.resource_configuration_identifier
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "protocol_configuration" {
    for_each = var.protocol_configuration != null ? [var.protocol_configuration.mcp] : []
    iterator = mcp

    content {
      mcp {
        instructions       = mcp.value.instructions
        search_type        = mcp.value.search_type
        supported_versions = mcp.value.supported_versions
        dynamic "session_configuration" {
          for_each = mcp.value.session_configuration != null ? [mcp.value.session_configuration] : []

          content {
            session_timeout_in_seconds = session_configuration.value.session_timeout_in_seconds
          }
        }

        dynamic "streaming_configuration" {
          for_each = mcp.value.streaming_configuration != null ? [mcp.value.streaming_configuration] : []

          content {
            enable_response_streaming = streaming_configuration.value.enable_response_streaming
          }
        }
      }
    }
  }

  dynamic "interceptor_configuration" {
    for_each = var.interceptor_configuration

    content {
      interception_points = interceptor_configuration.value.interception_points

      interceptor {
        lambda {
          arn = interceptor_configuration.value.lambda_arn
        }
      }

      dynamic "input_configuration" {
        for_each = interceptor_configuration.value.pass_request_headers != null ? [interceptor_configuration.value.pass_request_headers] : []

        content {
          pass_request_headers = input_configuration.value
        }
      }
    }
  }

  dynamic "policy_engine_configuration" {
    for_each = var.policy_engine_configuration != null ? [var.policy_engine_configuration] : []

    content {
      arn  = policy_engine_configuration.value.arn
      mode = policy_engine_configuration.value.mode
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  tags = var.tags

  lifecycle {
    replace_triggered_by = [terraform_data.protocol_type]
  }

  # AWS checks the role when it creates the gateway, so the policy must exist first.
  depends_on = [aws_iam_role_policy.this]
}

# The AWS provider ignores a change of `protocol_type` to `null`, so a change replaces the gateway.
resource "terraform_data" "protocol_type" {
  count = var.create ? 1 : 0

  input = var.protocol_type
}

################################################################################
# Gateway Target
################################################################################

locals {
  # Every schema in the tool schemas of a target, by depth: the root, its properties and items, and so on.
  schemas_0 = { for k, v in local.targets : k => [
    for s in flatten([for t in try(v.target_configuration.mcp.lambda.tool_schema.inline_payload, []) : [t.input_schema, t.output_schema]]) :
    jsondecode(s) if s != null
  ] }
  schemas_1 = { for k, v in local.schemas_0 : k => flatten([for s in v : concat(try(values(s.properties), []), [for i in [try(s.items, null)] : i if i != null])]) }
  schemas_2 = { for k, v in local.schemas_1 : k => flatten([for s in v : concat(try(values(s.properties), []), [for i in [try(s.items, null)] : i if i != null])]) }
  schemas_3 = { for k, v in local.schemas_2 : k => flatten([for s in v : concat(try(values(s.properties), []), [for i in [try(s.items, null)] : i if i != null])]) }
  schemas_4 = { for k, v in local.schemas_3 : k => flatten([for s in v : concat(try(values(s.properties), []), [for i in [try(s.items, null)] : i if i != null])]) }
  schemas_5 = { for k, v in local.schemas_4 : k => flatten([for s in v : concat(try(values(s.properties), []), [for i in [try(s.items, null)] : i if i != null])]) }
  schemas_6 = { for k, v in local.schemas_5 : k => flatten([for s in v : concat(try(values(s.properties), []), [for i in [try(s.items, null)] : i if i != null])]) }
  schemas_7 = { for k, v in local.schemas_6 : k => flatten([for s in v : concat(try(values(s.properties), []), [for i in [try(s.items, null)] : i if i != null])]) }

  schemas = { for k, v in local.targets : k => concat(
    local.schemas_0[k], local.schemas_1[k], local.schemas_2[k], local.schemas_3[k], local.schemas_4[k], local.schemas_5[k], local.schemas_6[k],
  ) }

  # The provider reads these levels back without empty values, so it fails after the apply if there are any.
  schemas_deep = { for k, v in local.targets : k => concat(local.schemas_3[k], local.schemas_4[k], local.schemas_5[k], local.schemas_6[k]) }
}

resource "aws_bedrockagentcore_gateway_target" "this" {
  for_each = local.targets

  region = var.region

  gateway_identifier = aws_bedrockagentcore_gateway.this[0].gateway_id
  name               = each.value.name
  description        = each.value.description

  target_configuration {
    dynamic "http" {
      for_each = each.value.target_configuration.http != null ? [each.value.target_configuration.http] : []

      content {
        dynamic "agentcore_runtime" {
          for_each = http.value.agentcore_runtime != null ? [http.value.agentcore_runtime] : []

          content {
            arn       = agentcore_runtime.value.arn
            qualifier = agentcore_runtime.value.qualifier

            dynamic "schema" {
              for_each = agentcore_runtime.value.schema != null ? [agentcore_runtime.value.schema] : []

              content {
                source {
                  dynamic "inline_payload" {
                    for_each = schema.value.inline_payload != null ? [schema.value.inline_payload] : []

                    content {
                      payload = inline_payload.value
                    }
                  }

                  dynamic "s3" {
                    for_each = schema.value.s3 != null ? [schema.value.s3] : []

                    content {
                      uri                     = s3.value.uri
                      bucket_owner_account_id = s3.value.bucket_owner_account_id
                    }
                  }
                }
              }
            }
          }
        }

        dynamic "passthrough" {
          for_each = http.value.passthrough != null ? [http.value.passthrough] : []

          content {
            endpoint                                   = passthrough.value.endpoint
            protocol_type                              = passthrough.value.protocol_type
            static_query_parameters                    = passthrough.value.static_query_parameters
            static_query_parameter_conflict_resolution = passthrough.value.static_query_parameter_conflict_resolution

            dynamic "schema" {
              for_each = passthrough.value.schema != null ? [passthrough.value.schema] : []

              content {
                source {
                  dynamic "inline_payload" {
                    for_each = schema.value.inline_payload != null ? [schema.value.inline_payload] : []

                    content {
                      payload = inline_payload.value
                    }
                  }

                  dynamic "s3" {
                    for_each = schema.value.s3 != null ? [schema.value.s3] : []

                    content {
                      uri                     = s3.value.uri
                      bucket_owner_account_id = s3.value.bucket_owner_account_id
                    }
                  }
                }
              }
            }

            dynamic "stickiness_configuration" {
              for_each = passthrough.value.stickiness_configuration != null ? [passthrough.value.stickiness_configuration] : []

              content {
                identifier           = stickiness_configuration.value.identifier
                timeout              = stickiness_configuration.value.timeout
                composite_identifier = stickiness_configuration.value.composite_identifier
              }
            }
          }
        }
      }
    }

    dynamic "inference" {
      for_each = each.value.target_configuration.inference != null ? [each.value.target_configuration.inference] : []

      content {
        dynamic "connector" {
          for_each = inference.value.connector != null ? [inference.value.connector] : []

          content {
            source {
              connector_id = connector.value.connector_id
            }
          }
        }

        dynamic "provider" {
          for_each = inference.value.provider != null ? [inference.value.provider] : []

          content {
            endpoint = provider.value.endpoint

            dynamic "model_mapping" {
              for_each = provider.value.model_mapping != null ? [provider.value.model_mapping] : []

              content {
                dynamic "provider_prefix" {
                  for_each = model_mapping.value.provider_prefix != null ? [model_mapping.value.provider_prefix] : []

                  content {
                    separator = provider_prefix.value.separator
                    strip     = provider_prefix.value.strip
                  }
                }
              }
            }

            dynamic "operation" {
              for_each = provider.value.operations

              content {
                path          = operation.value.path
                provider_path = operation.value.provider_path

                dynamic "model" {
                  for_each = operation.value.models

                  content {
                    model = model.value
                  }
                }
              }
            }
          }
        }
      }
    }

    dynamic "mcp" {
      for_each = each.value.target_configuration.mcp != null ? [each.value.target_configuration.mcp] : []

      content {
        dynamic "api_gateway" {
          for_each = mcp.value.api_gateway != null ? [mcp.value.api_gateway] : []

          content {
            rest_api_id = api_gateway.value.rest_api_id
            stage       = api_gateway.value.stage

            api_gateway_tool_configuration {
              dynamic "tool_filter" {
                for_each = api_gateway.value.tool_filters

                content {
                  filter_path = tool_filter.value.filter_path
                  methods     = tool_filter.value.methods
                }
              }

              dynamic "tool_override" {
                for_each = api_gateway.value.tool_overrides

                content {
                  name        = tool_override.value.name
                  description = tool_override.value.description
                  method      = tool_override.value.method
                  path        = tool_override.value.path
                }
              }
            }
          }
        }

        dynamic "connector" {
          for_each = mcp.value.connector != null ? [mcp.value.connector] : []

          content {
            enabled = connector.value.enabled

            source {
              connector_id = connector.value.connector_id
              version      = connector.value.version
            }

            dynamic "configuration" {
              for_each = connector.value.configurations

              content {
                name             = configuration.value.name
                description      = configuration.value.description
                parameter_values = configuration.value.parameter_values

                dynamic "parameter_override" {
                  for_each = configuration.value.parameter_overrides

                  content {
                    path        = parameter_override.value.path
                    description = parameter_override.value.description
                    visible     = parameter_override.value.visible
                  }
                }
              }
            }
          }
        }

        dynamic "lambda" {
          for_each = mcp.value.lambda != null ? [mcp.value.lambda] : []

          content {
            lambda_arn = lambda.value.lambda_arn

            tool_schema {
              # Each tool takes its schemas as JSON Schema. The provider has blocks for the first levels and
              # JSON arguments for the levels below them.
              dynamic "inline_payload" {
                for_each = lambda.value.tool_schema.inline_payload

                content {
                  name        = inline_payload.value.name
                  description = inline_payload.value.description
                  dynamic "input_schema" {
                    for_each = [jsondecode(inline_payload.value.input_schema)]
                    iterator = schema

                    content {
                      type        = schema.value.type
                      description = try(schema.value.description, null)

                      dynamic "property" {
                        for_each = try(schema.value.properties, {})

                        content {
                          name        = property.key
                          type        = property.value.type
                          description = try(property.value.description, null)
                          required    = contains(try(schema.value.required, []), property.key)

                          dynamic "property" {
                            for_each = try(property.value.properties, {})
                            iterator = leaf

                            content {
                              name            = leaf.key
                              type            = leaf.value.type
                              description     = try(leaf.value.description, null)
                              required        = contains(try(property.value.required, []), leaf.key)
                              items_json      = can(leaf.value.items) ? jsonencode(leaf.value.items) : null
                              properties_json = length(try(leaf.value.properties, {})) > 0 ? jsonencode({ for k in ["properties", "required"] : k => leaf.value[k] if length(try(leaf.value[k], [])) > 0 }) : null
                            }
                          }

                          dynamic "items" {
                            for_each = [for v in [try(property.value.items, null)] : v if v != null]

                            content {
                              type        = items.value.type
                              description = try(items.value.description, null)

                              dynamic "property" {
                                for_each = try(items.value.properties, {})
                                iterator = leaf

                                content {
                                  name            = leaf.key
                                  type            = leaf.value.type
                                  description     = try(leaf.value.description, null)
                                  required        = contains(try(items.value.required, []), leaf.key)
                                  items_json      = can(leaf.value.items) ? jsonencode(leaf.value.items) : null
                                  properties_json = length(try(leaf.value.properties, {})) > 0 ? jsonencode({ for k in ["properties", "required"] : k => leaf.value[k] if length(try(leaf.value[k], [])) > 0 }) : null
                                }
                              }

                              dynamic "items" {
                                for_each = [for v in [try(items.value.items, null)] : v if v != null]
                                iterator = leaf

                                content {
                                  type            = leaf.value.type
                                  description     = try(leaf.value.description, null)
                                  items_json      = can(leaf.value.items) ? jsonencode(leaf.value.items) : null
                                  properties_json = length(try(leaf.value.properties, {})) > 0 ? jsonencode({ for k in ["properties", "required"] : k => leaf.value[k] if length(try(leaf.value[k], [])) > 0 }) : null
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                  dynamic "output_schema" {
                    for_each = [for v in [inline_payload.value.output_schema] : jsondecode(v) if v != null]
                    iterator = schema

                    content {
                      type        = schema.value.type
                      description = try(schema.value.description, null)

                      dynamic "property" {
                        for_each = try(schema.value.properties, {})

                        content {
                          name        = property.key
                          type        = property.value.type
                          description = try(property.value.description, null)
                          required    = contains(try(schema.value.required, []), property.key)

                          dynamic "property" {
                            for_each = try(property.value.properties, {})
                            iterator = leaf

                            content {
                              name            = leaf.key
                              type            = leaf.value.type
                              description     = try(leaf.value.description, null)
                              required        = contains(try(property.value.required, []), leaf.key)
                              items_json      = can(leaf.value.items) ? jsonencode(leaf.value.items) : null
                              properties_json = length(try(leaf.value.properties, {})) > 0 ? jsonencode({ for k in ["properties", "required"] : k => leaf.value[k] if length(try(leaf.value[k], [])) > 0 }) : null
                            }
                          }

                          dynamic "items" {
                            for_each = [for v in [try(property.value.items, null)] : v if v != null]

                            content {
                              type        = items.value.type
                              description = try(items.value.description, null)

                              dynamic "property" {
                                for_each = try(items.value.properties, {})
                                iterator = leaf

                                content {
                                  name            = leaf.key
                                  type            = leaf.value.type
                                  description     = try(leaf.value.description, null)
                                  required        = contains(try(items.value.required, []), leaf.key)
                                  items_json      = can(leaf.value.items) ? jsonencode(leaf.value.items) : null
                                  properties_json = length(try(leaf.value.properties, {})) > 0 ? jsonencode({ for k in ["properties", "required"] : k => leaf.value[k] if length(try(leaf.value[k], [])) > 0 }) : null
                                }
                              }

                              dynamic "items" {
                                for_each = [for v in [try(items.value.items, null)] : v if v != null]
                                iterator = leaf

                                content {
                                  type            = leaf.value.type
                                  description     = try(leaf.value.description, null)
                                  items_json      = can(leaf.value.items) ? jsonencode(leaf.value.items) : null
                                  properties_json = length(try(leaf.value.properties, {})) > 0 ? jsonencode({ for k in ["properties", "required"] : k => leaf.value[k] if length(try(leaf.value[k], [])) > 0 }) : null
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }

                }
              }

              dynamic "s3" {
                for_each = lambda.value.tool_schema.s3 != null ? [lambda.value.tool_schema.s3] : []

                content {
                  uri                     = s3.value.uri
                  bucket_owner_account_id = s3.value.bucket_owner_account_id
                }
              }
            }
          }
        }

        dynamic "mcp_server" {
          for_each = mcp.value.mcp_server != null ? [mcp.value.mcp_server] : []

          content {
            endpoint          = mcp_server.value.endpoint
            listing_mode      = mcp_server.value.listing_mode
            resource_priority = mcp_server.value.resource_priority

            dynamic "mcp_tool_schema" {
              for_each = mcp_server.value.mcp_tool_schema != null ? [mcp_server.value.mcp_tool_schema] : []

              content {
                dynamic "inline_payload" {
                  for_each = mcp_tool_schema.value.inline_payload != null ? [mcp_tool_schema.value.inline_payload] : []

                  content {
                    payload = inline_payload.value
                  }
                }

                dynamic "s3" {
                  for_each = mcp_tool_schema.value.s3 != null ? [mcp_tool_schema.value.s3] : []

                  content {
                    uri                     = s3.value.uri
                    bucket_owner_account_id = s3.value.bucket_owner_account_id
                  }
                }
              }
            }
          }
        }

        dynamic "open_api_schema" {
          for_each = mcp.value.open_api_schema != null ? [mcp.value.open_api_schema] : []

          content {
            dynamic "inline_payload" {
              for_each = open_api_schema.value.inline_payload != null ? [open_api_schema.value.inline_payload] : []

              content {
                payload = inline_payload.value
              }
            }

            dynamic "s3" {
              for_each = open_api_schema.value.s3 != null ? [open_api_schema.value.s3] : []

              content {
                uri                     = s3.value.uri
                bucket_owner_account_id = s3.value.bucket_owner_account_id
              }
            }
          }
        }

        dynamic "smithy_model" {
          for_each = mcp.value.smithy_model != null ? [mcp.value.smithy_model] : []

          content {
            dynamic "inline_payload" {
              for_each = smithy_model.value.inline_payload != null ? [smithy_model.value.inline_payload] : []

              content {
                payload = inline_payload.value
              }
            }

            dynamic "s3" {
              for_each = smithy_model.value.s3 != null ? [smithy_model.value.s3] : []

              content {
                uri                     = s3.value.uri
                bucket_owner_account_id = s3.value.bucket_owner_account_id
              }
            }
          }
        }
      }
    }
  }

  dynamic "credential_provider_configuration" {
    for_each = each.value.credentials != null ? [each.value.credentials] : []
    iterator = credentials

    content {
      dynamic "api_key" {
        for_each = credentials.value.api_key != null ? [credentials.value.api_key] : []

        content {
          provider_arn              = api_key.value.provider_arn
          credential_location       = api_key.value.credential_location
          credential_parameter_name = api_key.value.credential_parameter_name
          credential_prefix         = api_key.value.credential_prefix
        }
      }

      dynamic "caller_iam_credentials" {
        for_each = credentials.value.caller_iam_credentials != null ? [credentials.value.caller_iam_credentials] : []

        content {
          service = caller_iam_credentials.value.service
          region  = caller_iam_credentials.value.region
        }
      }

      dynamic "gateway_iam_role" {
        for_each = credentials.value.gateway_iam_role != null ? [credentials.value.gateway_iam_role] : []

        content {
          service = gateway_iam_role.value.service
          region  = gateway_iam_role.value.region
        }
      }

      dynamic "jwt_passthrough" {
        for_each = credentials.value.jwt_passthrough != null ? [1] : []

        content {}
      }

      dynamic "oauth" {
        for_each = credentials.value.oauth != null ? [credentials.value.oauth] : []

        content {
          provider_arn       = oauth.value.provider_arn
          grant_type         = oauth.value.grant_type
          scopes             = oauth.value.scopes
          default_return_url = oauth.value.default_return_url
          custom_parameters  = oauth.value.custom_parameters
        }
      }
    }
  }

  dynamic "metadata_configuration" {
    for_each = each.value.metadata_configuration != null ? [each.value.metadata_configuration] : []

    content {
      allowed_query_parameters = metadata_configuration.value.allowed_query_parameters
      allowed_request_headers  = metadata_configuration.value.allowed_request_headers
      allowed_response_headers = metadata_configuration.value.allowed_response_headers
    }
  }

  dynamic "private_endpoint" {
    for_each = each.value.private_endpoint != null ? [each.value.private_endpoint] : []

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

  lifecycle {
    precondition {
      condition     = alltrue([for s in local.schemas[each.key] : contains(["array", "boolean", "integer", "number", "object", "string"], try(tostring(s.type), ""))])
      error_message = "Target `${each.key}`: each part of a tool schema must have a `type` of `string`, `number`, `integer`, `boolean`, `array` or `object`."
    }

    precondition {
      condition = alltrue([
        for s in local.schemas[each.key] : alltrue([for key in try(keys(s), []) : contains(["description", "items", "properties", "required", "type"], key)])
      ])
      error_message = "Target `${each.key}`: AWS supports only `type`, `description`, `properties`, `required` and `items` in a tool schema. Put other rules, such as the values of an `enum`, in the `description`."
    }

    precondition {
      condition = alltrue([
        for s in local.schemas[each.key] : alltrue([for name in try(s.required, []) : contains(try(keys(s.properties), []), name)])
      ])
      error_message = "Target `${each.key}`: `required` in a tool schema has a name that is not in `properties`."
    }

    precondition {
      condition = alltrue([
        for s in local.schemas_deep[each.key] : alltrue([for key in ["description", "properties", "required"] : try(length(s[key]), 1) > 0])
      ])
      error_message = "Target `${each.key}`: remove the empty `description`, `properties` and `required` values from the nested parts of the tool schema."
    }

    precondition {
      condition     = length(local.schemas_7[each.key]) == 0
      error_message = "Target `${each.key}`: a tool schema can have at most 6 nested levels."
    }
  }

  # AWS checks that the role can use the target when it creates it.
  depends_on = [aws_iam_role_policy.this]
}

################################################################################
# Gateway Rule
################################################################################

resource "aws_bedrockagentcore_gateway_rule" "this" {
  for_each = { for k, v in var.rules : k => v if var.create }

  region = var.region

  gateway_identifier = aws_bedrockagentcore_gateway.this[0].gateway_id
  priority           = each.value.priority
  description        = each.value.description

  # Each block has one type of condition, and a request must match all of them.
  dynamic "condition" {
    for_each = each.value.match_paths != null ? [each.value.match_paths] : []

    content {
      match_paths {
        any_of = condition.value
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.match_principals != null ? [each.value.match_principals] : []

    content {
      match_principals {
        dynamic "any_of" {
          for_each = condition.value

          content {
            iam_principal {
              arn      = any_of.value.arn
              operator = any_of.value.operator
            }
          }
        }
      }
    }
  }

  dynamic "action" {
    for_each = each.value.configuration_bundle != null ? [each.value.configuration_bundle] : []

    content {
      configuration_bundle {
        dynamic "static_override" {
          for_each = action.value.static_override != null ? [action.value.static_override] : []

          content {
            bundle_arn     = static_override.value.bundle_arn
            bundle_version = static_override.value.bundle_version
          }
        }

        dynamic "weighted_override" {
          for_each = action.value.weighted_override != null ? [action.value.weighted_override] : []

          content {
            dynamic "traffic_split" {
              for_each = weighted_override.value

              content {
                name        = traffic_split.key
                weight      = traffic_split.value.weight
                description = traffic_split.value.description
                metadata    = traffic_split.value.metadata
                configuration_bundle {
                  bundle_arn     = traffic_split.value.bundle_arn
                  bundle_version = traffic_split.value.bundle_version
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "action" {
    for_each = each.value.route_to_target != null ? [each.value.route_to_target] : []

    content {
      route_to_target {
        dynamic "static_route" {
          for_each = action.value.static_route != null ? [action.value.static_route] : []

          content {
            target_name = static_route.value.target_name
          }
        }

        dynamic "weighted_route" {
          for_each = action.value.weighted_route != null ? [action.value.weighted_route] : []

          content {
            dynamic "traffic_split" {
              for_each = weighted_route.value

              content {
                name        = traffic_split.key
                weight      = traffic_split.value.weight
                description = traffic_split.value.description
                metadata    = traffic_split.value.metadata
                target_name = traffic_split.value.target_name
              }
            }
          }
        }
      }
    }
  }

  # A rule refers to its targets by name.
  depends_on = [aws_bedrockagentcore_gateway_target.this]
}

################################################################################
# Resource Policy
################################################################################

data "aws_iam_policy_document" "resource_policy" {
  count = var.create && var.create_resource_policy ? 1 : 0

  dynamic "statement" {
    for_each = var.resource_policy_statements

    content {
      sid       = statement.value.sid != null ? statement.value.sid : statement.key
      actions   = statement.value.actions
      effect    = statement.value.effect
      resources = [aws_bedrockagentcore_gateway.this[0].gateway_arn]

      dynamic "principals" {
        for_each = statement.value.principals

        content {
          type        = principals.value.type
          identifiers = principals.value.identifiers
        }
      }

      dynamic "condition" {
        for_each = statement.value.condition

        content {
          test     = condition.value.test
          variable = condition.value.variable
          values   = condition.value.values
        }
      }
    }
  }
}

resource "aws_bedrockagentcore_resource_policy" "this" {
  count = var.create && var.create_resource_policy ? 1 : 0

  region = var.region

  resource_arn = aws_bedrockagentcore_gateway.this[0].gateway_arn
  policy       = data.aws_iam_policy_document.resource_policy[0].json
}

################################################################################
# IAM Role
################################################################################

locals {
  target_list = values(local.targets)

  lambda_arns = distinct(concat(
    [for v in local.target_list : v.target_configuration.mcp.lambda.lambda_arn if try(v.target_configuration.mcp.lambda, null) != null],
    [for v in var.interceptor_configuration : v.lambda_arn],
  ))

  schema_uris = distinct([
    for v in flatten([
      for t in local.target_list : [
        try(t.target_configuration.http.agentcore_runtime.schema.s3.uri, null),
        try(t.target_configuration.http.passthrough.schema.s3.uri, null),
        try(t.target_configuration.mcp.lambda.tool_schema.s3.uri, null),
        try(t.target_configuration.mcp.mcp_server.mcp_tool_schema.s3.uri, null),
        try(t.target_configuration.mcp.open_api_schema.s3.uri, null),
        try(t.target_configuration.mcp.smithy_model.s3.uri, null),
      ]
    ]) : v if v != null
  ])

  runtimes = [
    for v in local.target_list : v.target_configuration.http.agentcore_runtime
    if try(v.target_configuration.http.agentcore_runtime, null) != null && try(v.credentials.gateway_iam_role, null) != null
  ]

  rest_apis = [
    for v in local.target_list : v.target_configuration.mcp.api_gateway
    if try(v.target_configuration.mcp.api_gateway, null) != null && try(v.credentials.gateway_iam_role, null) != null
  ]

  api_keys = [for v in local.target_list : v.credentials.api_key if try(v.credentials.api_key, null) != null]
  oauth    = [for v in local.target_list : v.credentials.oauth if try(v.credentials.oauth, null) != null]

  secret_arns = distinct([for v in concat(local.api_keys[*].secret_arn, local.oauth[*].secret_arn) : v if v != null])

  # AWS creates a workload identity for the gateway. Its name starts with the gateway name in lowercase.
  workload_identity_arns = [
    "${local.agentcore_arn}:workload-identity-directory/default",
    "${local.agentcore_arn}:workload-identity-directory/default/workload-identity/${lower(var.name)}-*",
  ]
}

data "aws_iam_policy_document" "assume_role" {
  count = local.create_iam_role ? 1 : 0

  statement {
    sid     = "AgentCoreAssumeRole"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["bedrock-agentcore.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["${local.agentcore_arn}:gateway/${lower(var.name)}-*"]
    }
  }
}

resource "aws_iam_role" "this" {
  count = local.create_iam_role ? 1 : 0

  name        = var.iam_role_use_name_prefix ? null : var.iam_role_name
  name_prefix = var.iam_role_use_name_prefix ? "${var.iam_role_name}-" : null
  path        = var.iam_role_path
  description = var.iam_role_description

  assume_role_policy    = data.aws_iam_policy_document.assume_role[0].json
  permissions_boundary  = var.iam_role_permissions_boundary
  force_detach_policies = true

  tags = merge(var.tags, var.iam_role_tags)
}

data "aws_iam_policy_document" "this" {
  count = local.create_iam_role ? 1 : 0

  # A statement below replaces a source statement that has the same `sid`, so each `sid`
  # starts with `AgentCore`.
  source_policy_documents = var.source_iam_role_policy_documents

  dynamic "statement" {
    for_each = length(local.lambda_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreInvokeFunctions"
      actions   = ["lambda:InvokeFunction"]
      resources = local.lambda_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.schema_uris) > 0 ? [1] : []

    content {
      sid       = "AgentCoreReadSchemas"
      actions   = ["s3:GetObject"]
      resources = [for v in local.schema_uris : "arn:${local.partition}:s3:::${trimprefix(v, "s3://")}"]
    }
  }

  dynamic "statement" {
    for_each = length(local.runtimes) > 0 ? [1] : []

    content {
      sid     = "AgentCoreInvokeRuntimes"
      actions = ["bedrock-agentcore:InvokeAgentRuntime"]
      resources = distinct(flatten([
        for v in local.runtimes : [v.arn, "${v.arn}/runtime-endpoint/${v.qualifier != null ? v.qualifier : "DEFAULT"}"]
      ]))
    }
  }

  dynamic "statement" {
    for_each = length(local.rest_apis) > 0 ? [1] : []

    content {
      sid     = "AgentCoreInvokeApis"
      actions = ["execute-api:Invoke"]
      resources = distinct([
        for v in local.rest_apis : "arn:${local.partition}:execute-api:${local.region}:${local.account_id}:${v.rest_api_id}/${v.stage}/*/*"
      ])
    }
  }

  # Every gateway gets this statement, because a policy cannot be empty.
  statement {
    sid       = "AgentCoreWorkloadAccessToken"
    actions   = ["bedrock-agentcore:GetWorkloadAccessToken"]
    resources = local.workload_identity_arns
  }

  dynamic "statement" {
    for_each = length(local.api_keys) > 0 ? [1] : []

    content {
      sid       = "AgentCoreApiKeys"
      actions   = ["bedrock-agentcore:GetResourceApiKey"]
      resources = distinct(concat(local.workload_identity_arns, ["${local.agentcore_arn}:token-vault/default"], local.api_keys[*].provider_arn))
    }
  }

  dynamic "statement" {
    for_each = length(local.oauth) > 0 ? [1] : []

    content {
      sid       = "AgentCoreOauth2Tokens"
      actions   = ["bedrock-agentcore:GetResourceOauth2Token"]
      resources = distinct(concat(local.workload_identity_arns, ["${local.agentcore_arn}:token-vault/default"], local.oauth[*].provider_arn))
    }
  }

  dynamic "statement" {
    for_each = length(local.secret_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreCredentialSecrets"
      actions   = ["secretsmanager:GetSecretValue"]
      resources = local.secret_arns
    }
  }

  dynamic "statement" {
    for_each = var.policy_engine_configuration != null ? [1] : []

    content {
      sid       = "AgentCorePolicyEngine"
      actions   = ["bedrock-agentcore:GetPolicyEngine"]
      resources = [var.policy_engine_configuration.arn]
    }
  }

  dynamic "statement" {
    for_each = var.policy_engine_configuration != null ? [1] : []

    content {
      sid     = "AgentCorePolicyDecisions"
      actions = ["bedrock-agentcore:AuthorizeAction", "bedrock-agentcore:PartiallyAuthorizeActions"]
      resources = [
        var.policy_engine_configuration.arn,
        "${local.agentcore_arn}:gateway/${lower(var.name)}-*",
      ]
    }
  }

  dynamic "statement" {
    for_each = var.kms_key_arn != null ? [1] : []

    content {
      sid       = "AgentCoreEncryption"
      actions   = ["kms:CreateGrant", "kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      resources = [var.kms_key_arn]

      condition {
        test     = "StringEquals"
        variable = "kms:ViaService"
        values   = ["bedrock-agentcore.${local.region}.${local.dns_suffix}"]
      }
    }
  }
}

resource "aws_iam_role_policy" "this" {
  count = local.create_iam_role ? 1 : 0

  name   = "gateway"
  role   = aws_iam_role.this[0].id
  policy = data.aws_iam_policy_document.this[0].json
}
