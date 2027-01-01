# Amazon Bedrock AgentCore Gateway

Creates a gateway, its targets and rules, and the IAM role that it uses. A gateway gives agents one
address for many tools, APIs, agents and models, and keeps the credentials away from the agents.

## Usage

### Lambda Function

Describe the input of each tool with JSON Schema:

```hcl
module "gateway" {
  source  = "hansohn/agentcore/aws//modules/gateway"
  version = "~> 0.2.0"

  name = "support-tools"

  targets = {
    orders = {
      target_configuration = {
        mcp = {
          lambda = {
            lambda_arn = aws_lambda_function.orders.arn
            tool_schema = {
              inline_payload = [{
                name        = "get_order"
                description = "Gets the status of an order"
                input_schema = jsonencode({
                  type       = "object"
                  properties = { order_id = { type = "string", description = "Number of the order" } }
                  required   = ["order_id"]
                })
              }]
            }
          }
        }
      }
    }
  }
}
```

### API With a Key

Create the credential with the [identity](../identity) module:

```hcl
targets = {
  search = {
    target_configuration = {
      mcp = { open_api_schema = { s3 = { uri = "s3://my-schemas/search.yaml" } } }
    }
    credential_provider_configuration = {
      api_key = {
        provider_arn              = module.identity.api_key_credential_providers["search"].arn
        secret_arn                = aws_secretsmanager_secret.search.arn
        credential_location       = "HEADER"
        credential_parameter_name = "X-Api-Key"
      }
    }
  }
}
```

### Agents and Routing Rules

An `MCP` gateway accepts only `mcp` targets. Set `protocol_type = null` to route to agents, HTTPS
endpoints and models:

```hcl
protocol_type = null

targets = {
  stable = {
    target_configuration              = { http = { agentcore_runtime = { arn = module.stable.agent_runtime_arn } } }
    credential_provider_configuration = { gateway_iam_role = {} }
  }
  preview = {
    target_configuration              = { http = { agentcore_runtime = { arn = module.preview.agent_runtime_arn } } }
    credential_provider_configuration = { gateway_iam_role = {} }
  }
}

rules = {
  canary = {
    priority = 100
    route_to_target = {
      weighted_route = {
        stable  = { target_name = "stable", weight = 90 }
        preview = { target_name = "preview", weight = 10 }
      }
    }
  }
}
```

### JWT Authorization

Callers use IAM by default. To accept tokens from an identity provider:

```hcl
authorizer_type = "CUSTOM_JWT"

authorizer_configuration = {
  custom_jwt_authorizer = {
    discovery_url   = "https://idp.example.com/.well-known/openid-configuration"
    allowed_clients = ["my-client-id"]
  }
}
```

### Credentials for Targets

`credential_provider_configuration` sets how the gateway signs in to a target. Each type of target
supports only some credentials:

| Target | `gateway_iam_role` | `api_key` | `oauth` | `caller_iam_credentials` | `jwt_passthrough` | None |
| ------ | :-: | :-: | :-: | :-: | :-: | :-: |
| `mcp.lambda` | Default | | | | | |
| `mcp.api_gateway` | Yes | Yes | | | | Yes |
| `mcp.mcp_server`, `mcp.open_api_schema` | Yes, with `service` | Yes | Yes | | | Yes |
| `mcp.smithy_model` | Yes | | Yes | | | |
| `mcp.connector` | Yes | Depends on the connector | Depends on the connector | | | Depends on the connector |
| `http.agentcore_runtime` | Yes | | Yes | Yes | Yes | |
| `http.passthrough` | Yes | Yes | Yes | Yes | Yes | Yes |
| `inference.connector`, `inference.provider` | Yes | Yes | | | | |

### Role Permissions

The module gives the role access to:

- Lambda functions of targets and interceptors
- Schemas in S3
- Runtimes and API Gateway stages that use `gateway_iam_role`
- Credential providers, and the secrets in `secret_arn`
- The policy engine and the KMS key. A policy that uses guardrails also needs
  `bedrock:InvokeGuardrailChecks`, which you add yourself

Add the permissions for other targets that use `gateway_iam_role`, such as an MCP server, a connector,
a Smithy model or an inference target:

```hcl
source_iam_role_policy_documents = [data.aws_iam_policy_document.targets.json]
```

See [examples/gateway](../../examples/gateway).

## Notes

- **Open gateways.** With `authorizer_type = "NONE"`, anyone on the internet can call your targets with
  the permissions of the role. Use it only with an interceptor that checks the caller.
- **Shared role.** All targets share one role. Use separate gateways for targets that need separate
  permissions.
- **Tool schemas.** AWS supports only `type`, `description`, `properties`, `required` and `items`. The
  module rejects other keywords, such as `enum`, and schemas with more than 6 nested levels.
- **Changes that replace.** A change to `name`, `authorizer_type` or `protocol_type` replaces the
  gateway and changes its URL. A change to the name or type of a target replaces the target.
- **Similar names.** AWS adds a random ID to the name of a gateway. The role of `tools` therefore also
  trusts a gateway in your account with a name such as `tools-prod`.
- **MCP versions.** A gateway accepts only the versions in `supported_versions`. In our test, a gateway
  without this setting accepted only `2025-03-26`. Set the versions that your clients send.
- **Add a policy engine.** If you add one to an existing gateway, the first apply can fail with
  `Access denied while calling GetPolicyEngine`, because the new permission of the role is not active
  yet. Run the apply again.
- **Semantic search.** AWS describes it as an option that you select when you create the gateway. Decide
  before you create it.
- **MCP servers.** AWS reads the tools when you create or update the target. If the tools change later,
  call `SynchronizeGatewayTargets`, or use `listing_mode = "DYNAMIC"`.
- **API Gateway.** The identity that runs Terraform needs permission for `GetExport` on the API. The API
  must be a public REST API in the same account and Region.
- **API errors.** With the default `exception_level`, the gateway replaced a 404 response of the API
  with "An internal error occurred" in our test. To tell an agent that something does not exist, return
  status 200 with a message. We did not test `DEBUG`, which returns detailed errors to callers.
- **Encryption.** With `kms_key_arn`, the key policy must also let the role use the key. Schemas in a
  bucket with its own KMS key need `kms:Decrypt` in `source_iam_role_policy_documents`.
- **Resource policy.** The
  [AWS page](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/resource-based-policies.html)
  does not say clearly if a policy that does not name a caller blocks that caller. In our test, a policy
  that allowed only one role did not block a different role in the same account. To block other
  callers, add a `Deny` statement with an `aws:PrincipalArn` condition.
- **Tested on real AWS.** Calls to a Lambda function, and to an API Gateway API with an API key. These
  were created, but no request used them: a passthrough target with a static rule, and a policy engine
  without policies. Other targets, credentials and settings were tested only with a mocked provider.
- **Not supported.** Rate limits, model rules and fallbacks, streaming interceptors, JWT-SVID
  credentials and workload identity templates, because the AWS provider does not have them yet.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.63 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.63 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrockagentcore_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_gateway) | resource |
| [aws_bedrockagentcore_gateway_rule.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_gateway_rule) | resource |
| [aws_bedrockagentcore_gateway_target.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_gateway_target) | resource |
| [aws_bedrockagentcore_resource_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_resource_policy) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [terraform_data.protocol_type](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_authorizer_configuration"></a> [authorizer\_configuration](#input\_authorizer\_configuration) | JWT authorization for callers. Required when `authorizer_type` is `CUSTOM_JWT`. Tokens must match every rule that you set | <pre>object({<br/>    custom_jwt_authorizer = object({<br/>      discovery_url    = string<br/>      allowed_audience = optional(set(string))<br/>      allowed_clients  = optional(set(string))<br/>      allowed_scopes   = optional(set(string))<br/>      allowed_workload_configuration = optional(object({<br/>        hosting_environments = optional(list(string), [])<br/>        workload_identities  = optional(list(string))<br/>      }))<br/>      custom_claims = optional(list(object({<br/>        inbound_token_claim_name       = string<br/>        inbound_token_claim_value_type = string<br/>        claim_match_operator           = string<br/>        match_value_string             = optional(string)<br/>        match_value_string_list        = optional(set(string))<br/>      })), [])<br/>      private_endpoint = optional(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      }))<br/>      private_endpoint_overrides = optional(map(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      })), {})<br/>    })<br/>  })</pre> | `null` | no |
| <a name="input_authorizer_type"></a> [authorizer\_type](#input\_authorizer\_type) | How callers sign in: `AWS_IAM`, `CUSTOM_JWT`, `AUTHENTICATE_ONLY` or `NONE`. `NONE` lets anyone on the internet call the gateway. Changing this forces a new gateway | `string` | `"AWS_IAM"` | no |
| <a name="input_create"></a> [create](#input\_create) | Determines whether resources will be created (affects all resources) | `bool` | `true` | no |
| <a name="input_create_iam_role"></a> [create\_iam\_role](#input\_create\_iam\_role) | Determines whether the IAM role that the gateway uses is created | `bool` | `true` | no |
| <a name="input_create_resource_policy"></a> [create\_resource\_policy](#input\_create\_resource\_policy) | Determines whether a resource-based policy is attached to the gateway | `bool` | `false` | no |
| <a name="input_description"></a> [description](#input\_description) | Description of the gateway | `string` | `null` | no |
| <a name="input_exception_level"></a> [exception\_level](#input\_exception\_level) | Set `DEBUG` to return detailed errors to callers. Do not use it in production | `string` | `null` | no |
| <a name="input_iam_role_arn"></a> [iam\_role\_arn](#input\_iam\_role\_arn) | ARN of an existing IAM role for the gateway. Required when `create_iam_role` is `false` | `string` | `null` | no |
| <a name="input_iam_role_description"></a> [iam\_role\_description](#input\_iam\_role\_description) | Description of the IAM role | `string` | `"Allows an Amazon Bedrock AgentCore gateway to call its targets"` | no |
| <a name="input_iam_role_name"></a> [iam\_role\_name](#input\_iam\_role\_name) | Name to use on the IAM role | `string` | `"agentcore-gateway"` | no |
| <a name="input_iam_role_path"></a> [iam\_role\_path](#input\_iam\_role\_path) | Path of the IAM role | `string` | `null` | no |
| <a name="input_iam_role_permissions_boundary"></a> [iam\_role\_permissions\_boundary](#input\_iam\_role\_permissions\_boundary) | ARN of the policy that is used to set the permissions boundary for the IAM role | `string` | `null` | no |
| <a name="input_iam_role_tags"></a> [iam\_role\_tags](#input\_iam\_role\_tags) | A map of additional tags to add to the IAM role | `map(string)` | `{}` | no |
| <a name="input_iam_role_use_name_prefix"></a> [iam\_role\_use\_name\_prefix](#input\_iam\_role\_use\_name\_prefix) | Determines whether the IAM role name (`iam_role_name`) is used as a prefix | `bool` | `true` | no |
| <a name="input_interceptor_configuration"></a> [interceptor\_configuration](#input\_interceptor\_configuration) | Lambda functions that check or change each request or response, at most 2. `interception_points` has `REQUEST`, `RESPONSE` or both. `pass_request_headers` also sends the request headers, which can contain the token of the caller | <pre>list(object({<br/>    lambda_arn           = string<br/>    interception_points  = set(string)<br/>    pass_request_headers = optional(bool)<br/>  }))</pre> | `[]` | no |
| <a name="input_kms_key_arn"></a> [kms\_key\_arn](#input\_kms\_key\_arn) | ARN of the KMS key that encrypts the gateway. AWS uses its own key by default | `string` | `null` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the gateway. Changing this forces a new gateway | `string` | `""` | no |
| <a name="input_policy_engine_configuration"></a> [policy\_engine\_configuration](#input\_policy\_engine\_configuration) | Policy engine that decides which tools each caller can use. `mode` is `LOG_ONLY` or `ENFORCE` | <pre>object({<br/>    arn  = string<br/>    mode = string<br/>  })</pre> | `null` | no |
| <a name="input_protocol_configuration"></a> [protocol\_configuration](#input\_protocol\_configuration) | MCP settings. `search_type` `SEMANTIC` adds a tool that finds tools by description. `instructions` tells agents how to use the gateway | <pre>object({<br/>    mcp = object({<br/>      instructions       = optional(string)<br/>      search_type        = optional(string)<br/>      supported_versions = optional(set(string))<br/>      session_configuration = optional(object({<br/>        session_timeout_in_seconds = optional(number)<br/>      }))<br/>      streaming_configuration = optional(object({<br/>        enable_response_streaming = optional(bool)<br/>      }))<br/>    })<br/>  })</pre> | `null` | no |
| <a name="input_protocol_type"></a> [protocol\_type](#input\_protocol\_type) | Protocol of the gateway. `MCP` combines all targets into one MCP server and accepts only `mcp` targets. Set `null` to also use `http` and `inference` targets. Changing this forces a new gateway | `string` | `"MCP"` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_resource_policy_statements"></a> [resource\_policy\_statements](#input\_resource\_policy\_statements) | A map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the resource policy. The key is the default `sid`, so use only letters and numbers. The resource is always the gateway. With `authorizer_type` `CUSTOM_JWT`, the principal must be `*` | <pre>map(object({<br/>    sid     = optional(string)<br/>    actions = optional(list(string), ["bedrock-agentcore:InvokeGateway"])<br/>    effect  = optional(string, "Allow")<br/>    principals = list(object({<br/>      type        = string<br/>      identifiers = list(string)<br/>    }))<br/>    condition = optional(list(object({<br/>      test     = string<br/>      variable = string<br/>      values   = list(string)<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_rules"></a> [rules](#input\_rules) | A map of rules that choose a target or a configuration bundle for a request. AWS uses the first match in order of `priority`, separately for `route_to_target` and `configuration_bundle`. A request must match both `match_paths` and `match_principals` when both are set. A rule without them matches all requests. The keys of `weighted_route` and `weighted_override` are the names of the variants | <pre>map(object({<br/>    priority    = number<br/>    description = optional(string)<br/>    match_paths = optional(list(string))<br/>    match_principals = optional(list(object({<br/>      arn      = string<br/>      operator = optional(string, "StringEquals")<br/>    })))<br/>    route_to_target = optional(object({<br/>      static_route = optional(object({<br/>        target_name = string<br/>      }))<br/>      weighted_route = optional(map(object({<br/>        target_name = string<br/>        weight      = number<br/>        description = optional(string)<br/>        metadata    = optional(map(string))<br/>      })))<br/>    }))<br/>    configuration_bundle = optional(object({<br/>      static_override = optional(object({<br/>        bundle_arn     = string<br/>        bundle_version = string<br/>      }))<br/>      weighted_override = optional(map(object({<br/>        bundle_arn     = string<br/>        bundle_version = string<br/>        weight         = number<br/>        description    = optional(string)<br/>        metadata       = optional(map(string))<br/>      })))<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_source_iam_role_policy_documents"></a> [source\_iam\_role\_policy\_documents](#input\_source\_iam\_role\_policy\_documents) | List of IAM policy documents merged into the IAM role policy. Use it for targets that the module cannot grant access to, such as an MCP server, a connector or an inference target that uses `gateway_iam_role`. Each `sid` must be unique and must not start with `AgentCore` | `list(string)` | `[]` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to add to all resources | `map(string)` | `{}` | no |
| <a name="input_targets"></a> [targets](#input\_targets) | A map of targets to create. The key is the default `name`. Each entry sets one type of target. `gateway_iam_role`, `api_key`, `oauth`, `caller_iam_credentials` or `jwt_passthrough` is how the gateway signs in to the target, and a Lambda function uses `gateway_iam_role` by default. `input_schema` and `output_schema` are JSON Schema strings. `secret_arn` lets the IAM role read the secret of the credential. Set it, unless `source_iam_role_policy_documents` allows that. See the module README for examples | <pre>map(object({<br/>    name        = optional(string)<br/>    description = optional(string)<br/>    target_configuration = object({<br/>      http = optional(object({<br/>        agentcore_runtime = optional(object({<br/>          arn       = string<br/>          qualifier = optional(string)<br/>          schema = optional(object({<br/>            inline_payload = optional(string)<br/>            s3 = optional(object({<br/>              uri                     = string<br/>              bucket_owner_account_id = optional(string)<br/>            }))<br/>          }))<br/>        }))<br/>        passthrough = optional(object({<br/>          endpoint                                   = string<br/>          protocol_type                              = string<br/>          static_query_parameters                    = optional(map(string))<br/>          static_query_parameter_conflict_resolution = optional(string)<br/>          schema = optional(object({<br/>            inline_payload = optional(string)<br/>            s3 = optional(object({<br/>              uri                     = string<br/>              bucket_owner_account_id = optional(string)<br/>            }))<br/>          }))<br/>          stickiness_configuration = optional(object({<br/>            identifier           = string<br/>            timeout              = optional(number)<br/>            composite_identifier = optional(set(string))<br/>          }))<br/>        }))<br/>      }))<br/>      inference = optional(object({<br/>        connector = optional(object({<br/>          connector_id = string<br/>        }))<br/>        provider = optional(object({<br/>          endpoint = string<br/>          model_mapping = optional(object({<br/>            provider_prefix = optional(object({<br/>              separator = optional(string)<br/>              strip     = optional(bool)<br/>            }))<br/>          }))<br/>          operations = optional(list(object({<br/>            path          = string<br/>            provider_path = optional(string)<br/>            models        = optional(list(string), [])<br/>          })), [])<br/>        }))<br/>      }))<br/>      mcp = optional(object({<br/>        api_gateway = optional(object({<br/>          rest_api_id = string<br/>          stage       = string<br/>          tool_filters = list(object({<br/>            filter_path = string<br/>            methods     = list(string)<br/>          }))<br/>          tool_overrides = optional(list(object({<br/>            name        = string<br/>            description = optional(string)<br/>            method      = string<br/>            path        = string<br/>          })), [])<br/>        }))<br/>        connector = optional(object({<br/>          connector_id = string<br/>          version      = optional(string)<br/>          enabled      = optional(list(string))<br/>          configurations = list(object({<br/>            name             = string<br/>            description      = optional(string)<br/>            parameter_values = optional(string)<br/>            parameter_overrides = optional(list(object({<br/>              path        = string<br/>              description = optional(string)<br/>              visible     = optional(bool)<br/>            })), [])<br/>          }))<br/>        }))<br/>        lambda = optional(object({<br/>          lambda_arn = string<br/>          tool_schema = object({<br/>            inline_payload = optional(list(object({<br/>              name          = string<br/>              description   = string<br/>              input_schema  = string<br/>              output_schema = optional(string)<br/>            })), [])<br/>            s3 = optional(object({<br/>              uri                     = string<br/>              bucket_owner_account_id = optional(string)<br/>            }))<br/>          })<br/>        }))<br/>        mcp_server = optional(object({<br/>          endpoint          = string<br/>          listing_mode      = optional(string)<br/>          resource_priority = optional(number)<br/>          mcp_tool_schema = optional(object({<br/>            inline_payload = optional(string)<br/>            s3 = optional(object({<br/>              uri                     = string<br/>              bucket_owner_account_id = optional(string)<br/>            }))<br/>          }))<br/>        }))<br/>        open_api_schema = optional(object({<br/>          inline_payload = optional(string)<br/>          s3 = optional(object({<br/>            uri                     = string<br/>            bucket_owner_account_id = optional(string)<br/>          }))<br/>        }))<br/>        smithy_model = optional(object({<br/>          inline_payload = optional(string)<br/>          s3 = optional(object({<br/>            uri                     = string<br/>            bucket_owner_account_id = optional(string)<br/>          }))<br/>        }))<br/>      }))<br/>    })<br/>    credential_provider_configuration = optional(object({<br/>      api_key = optional(object({<br/>        provider_arn              = string<br/>        secret_arn                = optional(string)<br/>        credential_location       = optional(string)<br/>        credential_parameter_name = optional(string)<br/>        credential_prefix         = optional(string)<br/>      }))<br/>      caller_iam_credentials = optional(object({<br/>        service = string<br/>        region  = optional(string)<br/>      }))<br/>      gateway_iam_role = optional(object({<br/>        service = optional(string)<br/>        region  = optional(string)<br/>      }))<br/>      jwt_passthrough = optional(object({}))<br/>      oauth = optional(object({<br/>        provider_arn       = string<br/>        secret_arn         = optional(string)<br/>        grant_type         = optional(string)<br/>        scopes             = set(string)<br/>        default_return_url = optional(string)<br/>        custom_parameters  = optional(map(string))<br/>      }))<br/>    }))<br/>    metadata_configuration = optional(object({<br/>      allowed_query_parameters = optional(set(string))<br/>      allowed_request_headers  = optional(set(string))<br/>      allowed_response_headers = optional(set(string))<br/>    }))<br/>    private_endpoint = optional(object({<br/>      managed_vpc_resource = optional(object({<br/>        endpoint_ip_address_type = optional(string, "IPV4")<br/>        routing_domain           = optional(string)<br/>        security_group_ids       = optional(set(string))<br/>        subnet_ids               = set(string)<br/>        tags                     = optional(map(string))<br/>        vpc_identifier           = string<br/>      }))<br/>      self_managed_lattice_resource = optional(object({<br/>        resource_configuration_identifier = string<br/>      }))<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Create, update and delete timeouts of the gateway | <pre>object({<br/>    create = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_gateway_arn"></a> [gateway\_arn](#output\_gateway\_arn) | ARN of the gateway. A caller needs `bedrock-agentcore:InvokeGateway` on it when `authorizer_type` is `AWS_IAM` |
| <a name="output_gateway_id"></a> [gateway\_id](#output\_gateway\_id) | ID of the gateway |
| <a name="output_gateway_url"></a> [gateway\_url](#output\_gateway\_url) | URL of the gateway. For an MCP gateway, give it to the MCP client |
| <a name="output_iam_role_arn"></a> [iam\_role\_arn](#output\_iam\_role\_arn) | ARN of the IAM role that the gateway uses |
| <a name="output_iam_role_name"></a> [iam\_role\_name](#output\_iam\_role\_name) | Name of the IAM role that the gateway uses |
| <a name="output_iam_role_unique_id"></a> [iam\_role\_unique\_id](#output\_iam\_role\_unique\_id) | Stable and unique string identifying the IAM role |
| <a name="output_rules"></a> [rules](#output\_rules) | A map of the rules, with the ID of each |
| <a name="output_targets"></a> [targets](#output\_targets) | A map of the targets, with the name and ID of each |
| <a name="output_workload_identity_arn"></a> [workload\_identity\_arn](#output\_workload\_identity\_arn) | ARN of the workload identity that AWS creates for the gateway |
<!-- END_TF_DOCS -->
