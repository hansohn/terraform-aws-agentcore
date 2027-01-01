# Amazon Bedrock AgentCore Harness

Creates a harness and the IAM role that it runs with. A harness is an agent that AWS runs from
configuration: you choose the model, the instructions, the tools and the memory, and write no agent
code. To run your own code, use the [runtime](../runtime) module.

## Usage

### Bedrock Model

```hcl
module "harness" {
  source  = "hansohn/agentcore/aws//modules/harness"
  version = "~> 0.2.0"

  name          = "support"
  model         = { bedrock_model_config = { model_id = "openai.gpt-oss-120b-1:0", temperature = 0 } }
  system_prompt = "You help customers of an online shop."
}
```

The role can invoke this model only. For a `us.` or `global.` model ID, it can also use the model in the
other Regions that AWS routes to.

### Tools

The key is the name of the tool. The role gets the permissions for each tool:

```hcl
tools = {
  browser          = { agentcore_browser = {} }
  code_interpreter = { agentcore_code_interpreter = {} }
  orders           = { agentcore_gateway = { gateway_arn = module.gateway.gateway_arn } }

  search = {
    remote_mcp = {
      url     = "https://mcp.example.com/mcp"
      headers = { x-api-key = "$${${module.identity.api_key_credential_providers["search"].arn}}" }
    }
  }
}

allowed_tools = ["@browser", "@code_interpreter", "@orders", "@search"]
```

AgentCore replaces `${<ARN>}` in a header with the API key. In HCL, write the first `$` two times.

### Other Model Providers

Store the API key with the [identity](../identity) module:

```hcl
model = {
  openai_model_config = {
    model_id    = "gpt-5"
    api_key_arn = module.identity.api_key_credential_providers["openai"].arn
  }
}
```

If the key is in your own secret, also add that secret to `iam_role_secret_arns`. A LiteLLM `model_id`
that starts with `bedrock/` uses the IAM role and no key, so list its models in `iam_role_model_arns`.

### Memory

By default, AWS creates a managed memory and deletes it with the harness. To change its settings:

```hcl
memory = {
  managed_memory_configuration = {
    event_expiry_duration = 14
    strategies            = ["SEMANTIC", "USER_PREFERENCE"]
  }
}
```

To use a memory of the [memory](../memory) module, which stays when you delete the harness:

```hcl
memory = {
  agentcore_memory_configuration = {
    arn              = module.memory.memory_arn
    retrieval_config = { namespace_path = "/facts/{actorId}/" }
  }
}
```

To use no memory, set `memory = { disabled = true }`. If you change from the managed memory to one of
these, AWS keeps the old memory, and Terraform does not manage it. Delete it yourself.

### More Permissions

Add the other permissions that the agent needs, such as `bedrock:ApplyGuardrail`:

```hcl
source_iam_role_policy_documents = [data.aws_iam_policy_document.agent.json]
```

See [examples/harness](../../examples/harness).

## Notes

- **Built-in tools.** By default, the model can use a shell, files and web pages inside its session. Set
  `allowed_tools` to limit this. It limits only the model. A caller that has
  `bedrock-agentcore:InvokeAgentRuntimeCommand` can still run commands.
- **Callers.** A caller needs `bedrock-agentcore:InvokeHarness` and `bedrock-agentcore:InvokeAgentRuntime`
  on the harness ARN. Each call can replace the model, the instructions and the tools, but the IAM role
  stays the limit.
- **Cost.** AWS has no separate charge for a harness. You pay for the runtime, the memory, the tools and
  the model. The default managed memory also has a cost.
- **Permissions to deploy.** The identity that runs Terraform needs `iam:PassRole` on the role. AWS also
  creates a runtime and a memory, so it needs the create, get, update and delete actions for harnesses,
  agent runtimes and memories.
- **Slow changes.** AWS says that each create or update takes about 4 minutes, and more the first time.
- **Your own memory with strategies.** Set `retrieval_config`. Without it, the apply fails with
  "inconsistent result after apply"
  ([#49594](https://github.com/hashicorp/terraform-provider-aws/issues/49594)). The AWS provider accepts
  only one `namespace_path`.
- **Removing blocks.** The apply also fails when you remove the last tool, the last skill, the container
  image or `authorizer_configuration`, and AWS keeps the old setting
  ([#51009](https://github.com/hashicorp/terraform-provider-aws/issues/51009)). To remove it, replace the
  harness. This also deletes its managed memory:

  ```bash
  terraform apply -replace='module.harness.aws_bedrockagentcore_harness.this[0]'
  ```
- **Private endpoint overrides.** With `private_endpoint_overrides`, the first apply works, but a later
  update can fail with "inconsistent result after apply". The AWS provider loses the value when it
  updates a harness.
- **Removing other settings.** AWS keeps the last value when you remove `allowed_tools`, `truncation`,
  `max_iterations`, `max_tokens` or `timeout_seconds`. Set the value that you want instead.
- **Tags.** A change of only the tags can fail
  ([#51711](https://github.com/hashicorp/terraform-provider-aws/issues/51711)). AWS copies the tags to the
  runtime and the managed memory only at creation.
- **Secrets.** `environment_variables`, `system_prompt` and `headers` are not secret. Use an API key
  credential provider.
- **Logs.** AWS creates the log group when the harness starts, and the logs never expire. Use the
  `log_group_name` output to set the retention. `terraform destroy` does not delete the log group.
- **VPC mode.** AWS requires interface endpoints for `ecr.api` and `ecr.dkr`, and a gateway endpoint for
  Amazon S3. For Bedrock models, add one for `bedrock-runtime`.
  An image in ECR Public also needs internet access, such as a NAT gateway.
- **File systems.** An EFS or S3 Files access point needs VPC mode. Session storage does not.
- **Container images.** Build them for `arm64`, with `/bin/bash`, `tar` and a writable `/tmp`. AWS ignores
  the entry point.
- **Tested on real AWS.** An agent in `PUBLIC` mode with a Bedrock model, the code interpreter that AWS
  manages and a conversation of two questions, and a change of model on a harness that exists. A managed
  memory with the `SEMANTIC` strategy and a sliding window were created, but the test did not check
  long-term memory or truncation. Other settings were tested only with a mocked provider.
- **Not supported.** Harness endpoints
  ([#48791](https://github.com/hashicorp/terraform-provider-aws/pull/48791)) and lifecycle hooks
  ([#50663](https://github.com/hashicorp/terraform-provider-aws/pull/50663)), because the AWS provider does
  not have them yet. AWS does not document resource policies for a harness.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.67 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.67 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrockagentcore_harness.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_harness) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_allowed_tools"></a> [allowed\_tools](#input\_allowed\_tools) | Tools that the model can select. Use `shell` for a built-in tool, `@<name>` for a tool in `tools` and `@<name>/<tool>` for one tool of a gateway or MCP server. By default, AWS allows all tools in `tools` and most built-in tools, which include a shell and file access | `list(string)` | `null` | no |
| <a name="input_authorizer_configuration"></a> [authorizer\_configuration](#input\_authorizer\_configuration) | JWT authorization for callers. When this is not set, callers use IAM (SigV4). Tokens must match every rule that you set | <pre>object({<br/>    custom_jwt_authorizer = object({<br/>      discovery_url    = string<br/>      allowed_audience = optional(set(string))<br/>      allowed_clients  = optional(set(string))<br/>      allowed_scopes   = optional(set(string))<br/>      allowed_workload_configuration = optional(object({<br/>        hosting_environments = optional(list(string), [])<br/>        workload_identities  = optional(list(string))<br/>      }))<br/>      custom_claims = optional(list(object({<br/>        inbound_token_claim_name       = string<br/>        inbound_token_claim_value_type = string<br/>        claim_match_operator           = string<br/>        match_value_string             = optional(string)<br/>        match_value_string_list        = optional(set(string))<br/>      })), [])<br/>      private_endpoint = optional(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      }))<br/>      private_endpoint_overrides = optional(map(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      })), {})<br/>    })<br/>  })</pre> | `null` | no |
| <a name="input_container_configuration"></a> [container\_configuration](#input\_container\_configuration) | Container image that the agent works in, for your own tools and packages. `container_uri` is an image in Amazon ECR or ECR Public. AWS uses its own image by default | <pre>object({<br/>    container_uri = string<br/>  })</pre> | `null` | no |
| <a name="input_create"></a> [create](#input\_create) | Determines whether resources will be created (affects all resources) | `bool` | `true` | no |
| <a name="input_create_iam_role"></a> [create\_iam\_role](#input\_create\_iam\_role) | Determines whether the IAM role that the agent runs with is created | `bool` | `true` | no |
| <a name="input_environment_variables"></a> [environment\_variables](#input\_environment\_variables) | Environment variables for the agent. Do not put secrets here, because they are readable in the harness configuration and in the Terraform state. To remove all variables, use `{}` | `map(string)` | `null` | no |
| <a name="input_filesystem_configuration"></a> [filesystem\_configuration](#input\_filesystem\_configuration) | File systems to mount, at most 5. An access point needs `network_mode` `VPC`. Each entry sets exactly one of `session_storage`, `s3_files_access_point` and `efs_access_point`. Each `mount_path` is one directory below `/mnt`. `file_system_arn` and `read_only` only set the permissions of the IAM role | <pre>list(object({<br/>    session_storage = optional(object({<br/>      mount_path = string<br/>    }))<br/>    s3_files_access_point = optional(object({<br/>      access_point_arn = string<br/>      mount_path       = string<br/>      read_only        = optional(bool, false)<br/>    }))<br/>    efs_access_point = optional(object({<br/>      access_point_arn = string<br/>      file_system_arn  = string<br/>      mount_path       = string<br/>      read_only        = optional(bool, false)<br/>    }))<br/>  }))</pre> | `[]` | no |
| <a name="input_iam_role_arn"></a> [iam\_role\_arn](#input\_iam\_role\_arn) | ARN of an existing IAM role for the agent. Required when `create_iam_role` is `false` | `string` | `null` | no |
| <a name="input_iam_role_description"></a> [iam\_role\_description](#input\_iam\_role\_description) | Description of the IAM role | `string` | `"Allows an Amazon Bedrock AgentCore harness to run an agent"` | no |
| <a name="input_iam_role_model_arns"></a> [iam\_role\_model\_arns](#input\_iam\_role\_model\_arns) | ARNs of the Bedrock models and inference profiles that the agent can invoke. By default, the role can invoke the model in `bedrock_model_config`. Set this if `model_id` is the ARN of an inference profile, if a LiteLLM `model_id` starts with `bedrock/`, or if callers can select other models. Your list replaces the default | `list(string)` | `null` | no |
| <a name="input_iam_role_name"></a> [iam\_role\_name](#input\_iam\_role\_name) | Name to use on the IAM role | `string` | `"agentcore-harness"` | no |
| <a name="input_iam_role_path"></a> [iam\_role\_path](#input\_iam\_role\_path) | Path of the IAM role | `string` | `null` | no |
| <a name="input_iam_role_permissions_boundary"></a> [iam\_role\_permissions\_boundary](#input\_iam\_role\_permissions\_boundary) | ARN of the policy that is used to set the permissions boundary for the IAM role | `string` | `null` | no |
| <a name="input_iam_role_secret_arns"></a> [iam\_role\_secret\_arns](#input\_iam\_role\_secret\_arns) | ARNs of your own AWS Secrets Manager secrets that hold the keys of credential providers. The role can already read the secrets that AgentCore Identity creates | `list(string)` | `[]` | no |
| <a name="input_iam_role_tags"></a> [iam\_role\_tags](#input\_iam\_role\_tags) | A map of additional tags to add to the IAM role | `map(string)` | `{}` | no |
| <a name="input_iam_role_use_name_prefix"></a> [iam\_role\_use\_name\_prefix](#input\_iam\_role\_use\_name\_prefix) | Determines whether the IAM role name (`iam_role_name`) is used as a prefix | `bool` | `true` | no |
| <a name="input_lifecycle_configuration"></a> [lifecycle\_configuration](#input\_lifecycle\_configuration) | Session limits in seconds. `idle_runtime_session_timeout` defaults to 900, or to `max_lifetime` if that is lower. `max_lifetime` defaults to 28800 | <pre>object({<br/>    idle_runtime_session_timeout = optional(number)<br/>    max_lifetime                 = optional(number, 28800)<br/>  })</pre> | `{}` | no |
| <a name="input_max_iterations"></a> [max\_iterations](#input\_max\_iterations) | Maximum number of steps for each invocation. AWS uses 75 by default | `number` | `null` | no |
| <a name="input_max_tokens"></a> [max\_tokens](#input\_max\_tokens) | Maximum number of output tokens for each invocation, across all model calls. AWS sets no limit by default | `number` | `null` | no |
| <a name="input_memory"></a> [memory](#input\_memory) | Memory of the agent. Set exactly one of the options. By default, AWS creates a managed memory with the strategies `SEMANTIC` and `SUMMARIZATION`, which has a cost. For `agentcore_memory_configuration`, set `retrieval_config` if the memory has strategies. Changing `encryption_key_arn` is not supported by AWS | <pre>object({<br/>    disabled = optional(bool, false)<br/>    agentcore_memory_configuration = optional(object({<br/>      arn            = string<br/>      actor_id       = optional(string)<br/>      messages_count = optional(number)<br/>      retrieval_config = optional(object({<br/>        namespace_path  = string<br/>        relevance_score = optional(number, 0.2)<br/>        strategy_id     = optional(string)<br/>        top_k           = optional(number, 10)<br/>      }))<br/>    }))<br/>    managed_memory_configuration = optional(object({<br/>      encryption_key_arn    = optional(string)<br/>      event_expiry_duration = optional(number)<br/>      strategies            = optional(set(string))<br/>    }))<br/>  })</pre> | `null` | no |
| <a name="input_model"></a> [model](#input\_model) | Model that the agent uses. Set exactly one of the configurations. Each `api_key_arn` is the ARN of an API key credential provider of AgentCore Identity. `additional_params` is a JSON string. With `api_format` `responses` or `chat_completions`, Bedrock models use the Bedrock Mantle endpoint | <pre>object({<br/>    bedrock_model_config = optional(object({<br/>      model_id          = string<br/>      api_format        = optional(string)<br/>      additional_params = optional(string)<br/>      max_tokens        = optional(number)<br/>      temperature       = optional(number)<br/>      top_p             = optional(number)<br/>    }))<br/>    gemini_model_config = optional(object({<br/>      model_id          = string<br/>      api_key_arn       = string<br/>      additional_params = optional(string)<br/>      max_tokens        = optional(number)<br/>      temperature       = optional(number)<br/>      top_k             = optional(number)<br/>      top_p             = optional(number)<br/>    }))<br/>    litellm_model_config = optional(object({<br/>      model_id          = string<br/>      api_base          = optional(string)<br/>      api_key_arn       = optional(string)<br/>      additional_params = optional(string)<br/>      max_tokens        = optional(number)<br/>      temperature       = optional(number)<br/>      top_p             = optional(number)<br/>    }))<br/>    openai_model_config = optional(object({<br/>      model_id          = string<br/>      api_key_arn       = string<br/>      api_format        = optional(string)<br/>      additional_params = optional(string)<br/>      max_tokens        = optional(number)<br/>      temperature       = optional(number)<br/>      top_p             = optional(number)<br/>    }))<br/>  })</pre> | `null` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the harness. Use letters, numbers and underscores only. Changing this forces a new harness | `string` | `""` | no |
| <a name="input_network_configuration"></a> [network\_configuration](#input\_network\_configuration) | Network of the agent. `PUBLIC` gives the agent internet access. `VPC` connects it to your subnets and requires `network_mode_config` | <pre>object({<br/>    network_mode = optional(string, "PUBLIC")<br/>    network_mode_config = optional(object({<br/>      security_groups = set(string)<br/>      subnets         = set(string)<br/>    }))<br/>  })</pre> | `{}` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_skills"></a> [skills](#input\_skills) | Skills for the agent. Each entry sets exactly one source. `path` is a directory in the container image. `aws_skills = {}` adds all the skills that AWS manages, and its `paths` are patterns such as `core-skills/*`. `credential_arn` is the ARN of an API key credential provider that has an access token | <pre>list(object({<br/>    path = optional(string)<br/>    aws_skills = optional(object({<br/>      paths = optional(list(string))<br/>    }))<br/>    git = optional(object({<br/>      url  = string<br/>      path = optional(string)<br/>      auth = optional(object({<br/>        credential_arn = string<br/>        username       = optional(string, "oauth2")<br/>      }))<br/>    }))<br/>    s3 = optional(object({<br/>      uri = string<br/>    }))<br/>  }))</pre> | `[]` | no |
| <a name="input_source_iam_role_policy_documents"></a> [source\_iam\_role\_policy\_documents](#input\_source\_iam\_role\_policy\_documents) | List of IAM policy documents merged into the IAM role policy. Use it for everything else that the agent calls, such as a guardrail or an IAM-protected MCP server. Each `sid` must be unique and must not start with `AgentCore` | `list(string)` | `[]` | no |
| <a name="input_system_prompt"></a> [system\_prompt](#input\_system\_prompt) | Instructions for the agent | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to add to all resources | `map(string)` | `{}` | no |
| <a name="input_timeout_seconds"></a> [timeout\_seconds](#input\_timeout\_seconds) | Maximum time for each invocation, in seconds. AWS uses 3600 by default | `number` | `null` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Create, update and delete timeouts of the harness | <pre>object({<br/>    create = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `null` | no |
| <a name="input_tools"></a> [tools](#input\_tools) | A map of tools for the agent. The key is the default `name`. Each entry sets exactly one tool type. `agentcore_browser = {}` and `agentcore_code_interpreter = {}` use the ones that AWS manages. A gateway uses IAM by default. In `headers`, `${<ARN of an API key credential provider>}` is replaced with the API key. `input_schema` is a JSON string. Your code runs an `inline_function`, not AWS | <pre>map(object({<br/>    name = optional(string)<br/>    agentcore_browser = optional(object({<br/>      browser_arn = optional(string)<br/>    }))<br/>    agentcore_code_interpreter = optional(object({<br/>      code_interpreter_arn = optional(string)<br/>    }))<br/>    agentcore_gateway = optional(object({<br/>      gateway_arn = string<br/>      outbound_auth = optional(object({<br/>        aws_iam = optional(bool)<br/>        none    = optional(bool)<br/>        oauth = optional(object({<br/>          provider_arn       = string<br/>          scopes             = list(string)<br/>          grant_type         = optional(string)<br/>          custom_parameters  = optional(map(string))<br/>          default_return_url = optional(string)<br/>        }))<br/>      }), { aws_iam = true })<br/>    }))<br/>    inline_function = optional(object({<br/>      description  = string<br/>      input_schema = string<br/>    }))<br/>    remote_mcp = optional(object({<br/>      url     = string<br/>      headers = optional(map(string), {})<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_truncation"></a> [truncation](#input\_truncation) | How the harness shortens a long conversation. `strategy` is `sliding_window`, `summarization` or `none`. `sliding_window` and `summarization` need the configuration with the same name, for which `summarization = {}` uses the defaults of AWS | <pre>object({<br/>    strategy = string<br/>    sliding_window = optional(object({<br/>      messages_count = number<br/>    }))<br/>    summarization = optional(object({<br/>      preserve_recent_messages    = optional(number, 10)<br/>      summarization_system_prompt = optional(string)<br/>      summary_ratio               = optional(number, 0.3)<br/>    }))<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_agent_runtime_arn"></a> [agent\_runtime\_arn](#output\_agent\_runtime\_arn) | ARN of the agent runtime that AWS creates for the harness |
| <a name="output_agent_runtime_id"></a> [agent\_runtime\_id](#output\_agent\_runtime\_id) | ID of the agent runtime that AWS creates for the harness |
| <a name="output_harness_arn"></a> [harness\_arn](#output\_harness\_arn) | ARN of the harness. Use it to invoke the agent |
| <a name="output_harness_id"></a> [harness\_id](#output\_harness\_id) | ID of the harness |
| <a name="output_iam_role_arn"></a> [iam\_role\_arn](#output\_iam\_role\_arn) | ARN of the IAM role that the agent runs with |
| <a name="output_iam_role_name"></a> [iam\_role\_name](#output\_iam\_role\_name) | Name of the IAM role that the agent runs with |
| <a name="output_iam_role_unique_id"></a> [iam\_role\_unique\_id](#output\_iam\_role\_unique\_id) | Stable and unique string identifying the IAM role |
| <a name="output_log_group_name"></a> [log\_group\_name](#output\_log\_group\_name) | Name of the CloudWatch log group that AWS creates for the harness. The module does not manage it |
| <a name="output_memory_arn"></a> [memory\_arn](#output\_memory\_arn) | ARN of the memory that the harness uses: the managed memory or your own |
<!-- END_TF_DOCS -->
