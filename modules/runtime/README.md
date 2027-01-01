# Amazon Bedrock AgentCore Runtime

Creates an agent runtime, its endpoints and the IAM role that the agent runs with. The agent
runs from a container image or from a ZIP file.

## Usage

### Container Image

```hcl
module "runtime" {
  source  = "hansohn/agentcore/aws//modules/runtime"
  version = "~> 0.1.0"

  name                    = "support"
  container_configuration = { container_uri = "${aws_ecr_repository.agent.repository_url}:v1" }

  iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"]
}
```

### ZIP File

Use a bucket with versioning, and pass `version_id`. Terraform then deploys each new upload:

```hcl
module "runtime" {
  source  = "hansohn/agentcore/aws//modules/runtime"
  version = "~> 0.1.0"

  name = "support"

  code_configuration = {
    entry_point = ["main.py"]
    runtime     = "PYTHON_3_13"
    s3 = {
      bucket     = aws_s3_object.agent.bucket
      prefix     = aws_s3_object.agent.key
      version_id = aws_s3_object.agent.version_id
    }
  }
}
```

### Endpoints

AWS creates a `DEFAULT` endpoint that always serves the latest version. Add an endpoint to keep
callers on a version that you choose:

```hcl
endpoints = {
  prod = { agent_runtime_version = "3" }
}
```

### JWT Authorization

Callers use IAM by default. To accept tokens from an identity provider:

```hcl
authorizer_configuration = {
  custom_jwt_authorizer = {
    discovery_url   = "https://idp.example.com/.well-known/openid-configuration"
    allowed_clients = ["my-client-id"]
  }
}
```

### More Permissions

The IAM role can write its own logs, traces and metrics, pull its image and invoke the models in
`iam_role_model_arns`. Add the other permissions that the agent needs:

```hcl
source_iam_role_policy_documents = [data.aws_iam_policy_document.agent.json]
```

See [examples/runtime](../../examples/runtime).

## Notes

- **Permissions to deploy.** The identity that runs Terraform needs `iam:PassRole` on the role. For
  a ZIP file, give it `s3:GetObject` on the file too. For VPC mode, it can need
  `iam:CreateServiceLinkedRole`.
- **CPU architecture.** Build images and Python packages for `arm64`. The AWS provider cannot
  select `x86_64` yet
  ([#51424](https://github.com/hashicorp/terraform-provider-aws/issues/51424)).
- **Platform version.** AWS uses `V2` for new runtimes in most Regions. `V2` starts an agent from a
  snapshot, and a create or update can take some minutes. Set `platform_version = "V1"` to go back.
- **Slow changes.** In our test, one endpoint took 4 minutes to create, and a runtime and its endpoint
  took about 7 minutes to delete. Use credentials that stay valid for long enough.
- **Secrets.** `environment_variables` are not secret. Read secrets from AWS Secrets Manager or use
  AgentCore Identity.
- **Logs.** AWS creates a log group for each endpoint when the runtime starts, and the logs never
  expire. Terraform cannot create the log group first, because its name contains the runtime ID
  ([#47629](https://github.com/hashicorp/terraform-provider-aws/issues/47629)). Use the
  `log_group_name` output to set the retention. `terraform destroy` does not delete the log group.
- **Two or more endpoints.** AWS can reject endpoints that are created at the same time with
  `ConflictException` ([#50352](https://github.com/hashicorp/terraform-provider-aws/issues/50352)).
  Run the apply again, or use `-parallelism=1`.
- **Old versions.** The role has the permissions of the current configuration only. If an endpoint
  still serves an older version that uses a different ECR repository or file system, keep those
  permissions in `source_iam_role_policy_documents`.
- **Resource policy.** For a call from a different account, the runtime and the endpoint must both
  allow it. The module attaches the statements to the runtime and to each endpoint in `endpoints`,
  but not to `DEFAULT`. Give cross-account callers a named endpoint.
- **Resource policy, same account.** The
  [AWS page](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/resource-based-policies.html)
  does not say clearly if a policy that does not name a caller blocks that caller. Allow each caller
  that you need, also in your own account. In our test of a gateway, such a policy did not block a
  different role in the same account. To block all others, add a `Deny` statement with an
  `aws:PrincipalArn` condition.
- **User IDs.** The role cannot call `GetWorkloadAccessTokenForUserId`, because AWS does not verify
  the user ID. If your agent code needs it, add it to `iam_role_workload_access_token_actions`.
- **VPC mode.** Users report that AWS can keep the network interfaces for hours after the runtime is
  deleted. The subnets and security groups cannot be deleted during that time
  ([#47399](https://github.com/hashicorp/terraform-provider-aws/issues/47399)).
- **File systems.** If the file system has a resource policy, it must also allow the role.
- **Tested on real AWS.** Calls with IAM to agents from a ZIP file. A named endpoint was created, but
  not called. Other settings, such as containers, VPC mode, file systems, JWT authorization and
  resource policies, were tested only with a mocked provider.
- **Not supported.** Capacity providers (Instances), S3 bucket mounts and other features that the AWS
  provider does not have yet.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.68 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.68 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrockagentcore_agent_runtime.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_agent_runtime) | resource |
| [aws_bedrockagentcore_agent_runtime_endpoint.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_agent_runtime_endpoint) | resource |
| [aws_bedrockagentcore_resource_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_resource_policy) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_authorizer_configuration"></a> [authorizer\_configuration](#input\_authorizer\_configuration) | JWT authorization for callers. When this is not set, callers use IAM (SigV4). Tokens must match every rule that you set | <pre>object({<br/>    custom_jwt_authorizer = object({<br/>      discovery_url    = string<br/>      allowed_audience = optional(set(string))<br/>      allowed_clients  = optional(set(string))<br/>      allowed_scopes   = optional(set(string))<br/>      allowed_workload_configuration = optional(object({<br/>        hosting_environments = optional(list(string), [])<br/>        workload_identities  = optional(list(string))<br/>      }))<br/>      custom_claims = optional(list(object({<br/>        inbound_token_claim_name       = string<br/>        inbound_token_claim_value_type = string<br/>        claim_match_operator           = string<br/>        match_value_string             = optional(string)<br/>        match_value_string_list        = optional(set(string))<br/>      })), [])<br/>      private_endpoint = optional(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      }))<br/>      private_endpoint_overrides = optional(map(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      })), {})<br/>    })<br/>  })</pre> | `null` | no |
| <a name="input_code_configuration"></a> [code\_configuration](#input\_code\_configuration) | Code in a ZIP file in Amazon S3 that runs the agent. `prefix` is the key of the ZIP file. Set `version_id` so that Terraform deploys each new upload. Set this or `container_configuration` | <pre>object({<br/>    entry_point = list(string)<br/>    runtime     = string<br/>    s3 = object({<br/>      bucket     = string<br/>      prefix     = string<br/>      version_id = optional(string)<br/>    })<br/>  })</pre> | `null` | no |
| <a name="input_container_configuration"></a> [container\_configuration](#input\_container\_configuration) | Container image that runs the agent. `container_uri` is an image in a private Amazon ECR repository. Set this or `code_configuration` | <pre>object({<br/>    container_uri = string<br/>  })</pre> | `null` | no |
| <a name="input_create"></a> [create](#input\_create) | Determines whether resources will be created (affects all resources) | `bool` | `true` | no |
| <a name="input_create_iam_role"></a> [create\_iam\_role](#input\_create\_iam\_role) | Determines whether the IAM role that the agent runs with is created | `bool` | `true` | no |
| <a name="input_create_resource_policy"></a> [create\_resource\_policy](#input\_create\_resource\_policy) | Determines whether a resource-based policy is attached to the agent runtime and to each endpoint in `endpoints`. Cross-account callers need an endpoint in `endpoints` | `bool` | `false` | no |
| <a name="input_description"></a> [description](#input\_description) | Description of the agent runtime | `string` | `null` | no |
| <a name="input_endpoints"></a> [endpoints](#input\_endpoints) | A map of endpoints to create. The key is the default `name`. Set `agent_runtime_version` to choose the version that the endpoint serves. AWS also creates a `DEFAULT` endpoint, which always serves the latest version | <pre>map(object({<br/>    name                  = optional(string)<br/>    description           = optional(string)<br/>    agent_runtime_version = optional(string)<br/>    tags                  = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_environment_variables"></a> [environment\_variables](#input\_environment\_variables) | Environment variables for the agent. Do not put secrets here, because they are readable in the runtime configuration and in the Terraform state | `map(string)` | `null` | no |
| <a name="input_filesystem_configuration"></a> [filesystem\_configuration](#input\_filesystem\_configuration) | File systems to mount, at most 5. Each entry sets exactly one of `session_storage`, `s3_files_access_point` and `efs_access_point`. Each `mount_path` is one directory below `/mnt`. `file_system_arn` and `read_only` only set the permissions of the IAM role | <pre>list(object({<br/>    session_storage = optional(object({<br/>      mount_path = string<br/>    }))<br/>    s3_files_access_point = optional(object({<br/>      access_point_arn = string<br/>      mount_path       = string<br/>      read_only        = optional(bool, false)<br/>    }))<br/>    efs_access_point = optional(object({<br/>      access_point_arn = string<br/>      file_system_arn  = string<br/>      mount_path       = string<br/>      read_only        = optional(bool, false)<br/>    }))<br/>  }))</pre> | `[]` | no |
| <a name="input_iam_role_arn"></a> [iam\_role\_arn](#input\_iam\_role\_arn) | ARN of an existing IAM role for the agent. Required when `create_iam_role` is `false` | `string` | `null` | no |
| <a name="input_iam_role_description"></a> [iam\_role\_description](#input\_iam\_role\_description) | Description of the IAM role | `string` | `"Allows an Amazon Bedrock AgentCore runtime to run an agent"` | no |
| <a name="input_iam_role_model_arns"></a> [iam\_role\_model\_arns](#input\_iam\_role\_model\_arns) | ARNs of the Bedrock models and inference profiles that the agent can invoke. For an inference profile, also add the foundation model ARN of each Region that it routes to | `list(string)` | `[]` | no |
| <a name="input_iam_role_name"></a> [iam\_role\_name](#input\_iam\_role\_name) | Name to use on the IAM role | `string` | `"agentcore-runtime"` | no |
| <a name="input_iam_role_path"></a> [iam\_role\_path](#input\_iam\_role\_path) | Path of the IAM role | `string` | `null` | no |
| <a name="input_iam_role_permissions_boundary"></a> [iam\_role\_permissions\_boundary](#input\_iam\_role\_permissions\_boundary) | ARN of the policy that is used to set the permissions boundary for the IAM role | `string` | `null` | no |
| <a name="input_iam_role_tags"></a> [iam\_role\_tags](#input\_iam\_role\_tags) | A map of additional tags to add to the IAM role | `map(string)` | `{}` | no |
| <a name="input_iam_role_use_name_prefix"></a> [iam\_role\_use\_name\_prefix](#input\_iam\_role\_use\_name\_prefix) | Determines whether the IAM role name (`iam_role_name`) is used as a prefix | `bool` | `true` | no |
| <a name="input_iam_role_workload_access_token_actions"></a> [iam\_role\_workload\_access\_token\_actions](#input\_iam\_role\_workload\_access\_token\_actions) | Actions that let agent code request workload access tokens for its own identity. `GetWorkloadAccessTokenForUserId` is left out, because AWS cannot verify the user ID that the caller sends | `list(string)` | <pre>[<br/>  "bedrock-agentcore:GetWorkloadAccessToken",<br/>  "bedrock-agentcore:GetWorkloadAccessTokenForJWT"<br/>]</pre> | no |
| <a name="input_lifecycle_configuration"></a> [lifecycle\_configuration](#input\_lifecycle\_configuration) | Session limits in seconds. `idle_runtime_session_timeout` defaults to 900, or to `max_lifetime` if that is lower. `max_lifetime` defaults to 28800. After you set this, removing it keeps the last values | <pre>object({<br/>    idle_runtime_session_timeout = optional(number)<br/>    max_lifetime                 = optional(number, 28800)<br/>  })</pre> | `null` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the agent runtime. Use letters, numbers and underscores only. Changing this forces a new runtime | `string` | `""` | no |
| <a name="input_network_configuration"></a> [network\_configuration](#input\_network\_configuration) | Network of the agent. `PUBLIC` gives the agent internet access. `VPC` connects it to your subnets and requires `network_mode_config` | <pre>object({<br/>    network_mode = optional(string, "PUBLIC")<br/>    network_mode_config = optional(object({<br/>      security_groups = set(string)<br/>      subnets         = set(string)<br/>    }))<br/>  })</pre> | `{}` | no |
| <a name="input_platform_version"></a> [platform\_version](#input\_platform\_version) | Platform version that starts the agent, `V1` or `V2`. When this is not set, AWS selects the version for a new runtime, and an existing runtime keeps its version | `string` | `null` | no |
| <a name="input_protocol_configuration"></a> [protocol\_configuration](#input\_protocol\_configuration) | Protocol that the agent serves: `HTTP`, `MCP`, `A2A` or `AGUI` | <pre>object({<br/>    server_protocol = string<br/>  })</pre> | `null` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_request_header_allowlist"></a> [request\_header\_allowlist](#input\_request\_header\_allowlist) | HTTP request headers that are passed to the agent, at most 20. `Authorization` requires `authorizer_configuration` | `set(string)` | `[]` | no |
| <a name="input_resource_policy_statements"></a> [resource\_policy\_statements](#input\_resource\_policy\_statements) | A map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the resource policies. The key is the default `sid`, so use only letters and numbers. The resource is always the runtime or endpoint that the policy is attached to. Include the callers in your own account. With `authorizer_configuration`, the principal must be `*` | <pre>map(object({<br/>    sid     = optional(string)<br/>    actions = optional(list(string), ["bedrock-agentcore:InvokeAgentRuntime"])<br/>    effect  = optional(string, "Allow")<br/>    principals = list(object({<br/>      type        = string<br/>      identifiers = list(string)<br/>    }))<br/>    condition = optional(list(object({<br/>      test     = string<br/>      variable = string<br/>      values   = list(string)<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_source_iam_role_policy_documents"></a> [source\_iam\_role\_policy\_documents](#input\_source\_iam\_role\_policy\_documents) | List of IAM policy documents merged into the IAM role policy. Use it for everything else that the agent calls, such as a gateway, a memory or a table. Each `sid` must be unique and must not start with `AgentCore` | `list(string)` | `[]` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to add to all resources | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Create, update and delete timeouts of the agent runtime | <pre>object({<br/>    create = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_agent_runtime_arn"></a> [agent\_runtime\_arn](#output\_agent\_runtime\_arn) | ARN of the agent runtime |
| <a name="output_agent_runtime_id"></a> [agent\_runtime\_id](#output\_agent\_runtime\_id) | ID of the agent runtime |
| <a name="output_agent_runtime_version"></a> [agent\_runtime\_version](#output\_agent\_runtime\_version) | Latest version of the agent runtime |
| <a name="output_endpoints"></a> [endpoints](#output\_endpoints) | Map of endpoint keys to the `name`, `arn`, `agent_runtime_version` and `log_group_name` of each endpoint |
| <a name="output_iam_role_arn"></a> [iam\_role\_arn](#output\_iam\_role\_arn) | ARN of the IAM role that the agent runs with |
| <a name="output_iam_role_name"></a> [iam\_role\_name](#output\_iam\_role\_name) | Name of the IAM role that the agent runs with |
| <a name="output_iam_role_unique_id"></a> [iam\_role\_unique\_id](#output\_iam\_role\_unique\_id) | Stable and unique string identifying the IAM role |
| <a name="output_invocation_url"></a> [invocation\_url](#output\_invocation\_url) | HTTPS URL that invokes the `DEFAULT` endpoint. Add `?qualifier=<name>` to invoke a different endpoint |
| <a name="output_log_group_name"></a> [log\_group\_name](#output\_log\_group\_name) | Name of the CloudWatch log group that AWS creates for the `DEFAULT` endpoint. The module does not manage it |
| <a name="output_workload_identity_arn"></a> [workload\_identity\_arn](#output\_workload\_identity\_arn) | ARN of the workload identity that AWS creates for the agent runtime |
<!-- END_TF_DOCS -->
