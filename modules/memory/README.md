# Amazon Bedrock AgentCore Memory

Creates a memory, the strategies that turn conversations into long-term memory, and the IAM role if
the memory needs one.

## Usage

### Short-Term Memory

Without strategies, the memory keeps the events of each session until they expire:

```hcl
module "memory" {
  source  = "hansohn/agentcore/aws//modules/memory"
  version = "~> 0.2.0"

  name                  = "support"
  event_expiry_duration = 30
}
```

### Long-Term Memory

Each strategy extracts one kind of information. AWS runs the built-in types, so they need no IAM
role or model access:

```hcl
module "memory" {
  source  = "hansohn/agentcore/aws//modules/memory"
  version = "~> 0.2.0"

  name = "support"

  strategies = {
    facts       = { type = "SEMANTIC" }
    preferences = { type = "USER_PREFERENCE" }
    summaries   = { type = "SUMMARIZATION" }
    episodes    = { type = "EPISODIC" }
  }
}
```

### Your Own Model and Instructions

`append_to_prompt` replaces the default instructions of the step, despite its name. Start from the
[AWS prompts](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/memory-custom-strategy.html):

```hcl
strategies = {
  travel = {
    type = "CUSTOM"
    configuration = {
      type = "SEMANTIC_OVERRIDE"
      extraction = {
        append_to_prompt = file("${path.module}/prompts/extract-travel.txt")
        model_id         = "amazon.nova-micro-v1:0"
      }
    }
  }
}

iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"]
```

### Your Own Pipeline

A `SELF_MANAGED` strategy sends the events to your bucket and topic. Your code writes the records:

```hcl
strategies = {
  pipeline = {
    type = "CUSTOM"
    configuration = {
      type = "SELF_MANAGED"
      self_managed_configuration = {
        invocation_configuration = {
          payload_delivery_bucket_name = module.payloads.s3_bucket_id
          topic_arn                    = aws_sns_topic.jobs.arn
        }
        trigger_conditions = { message_count = 6 }
      }
    }
  }
}
```

### Agent Access

The memory does not give your agent access. Add a policy such as this one to the role of the agent:

```hcl
data "aws_iam_policy_document" "agent" {
  statement {
    actions   = ["bedrock-agentcore:CreateEvent", "bedrock-agentcore:ListEvents"]
    resources = [module.memory.memory_arn]
  }

  statement {
    actions   = ["bedrock-agentcore:RetrieveMemoryRecords"]
    resources = [module.memory.memory_arn]
  }
}
```

To limit a caller to some actors, add a condition to both statements. Events use the
`bedrock-agentcore:actorId` key, and records use the `bedrock-agentcore:namespace` key.

See [examples/memory](../../examples/memory).

## Notes

- **Data loss.** A change to `name`, `encryption_key_arn` or an existing key in `indexed_keys`
  replaces the memory and deletes its contents. A change to the name or type of a strategy replaces
  the strategy.
- **Rename a key in `strategies`.** Terraform sees a new strategy, and AWS can reject a second one of
  the same type. Set `name` to the old name, and add a `moved` block:

  ```hcl
  moved {
    from = module.memory.aws_bedrockagentcore_memory_strategy.this["facts"]
    to   = module.memory.aws_bedrockagentcore_memory_strategy.this["knowledge"]
  }
  ```
- **Stop the stream.** If you remove `stream_delivery_resources`, Terraform reports success, but AWS
  keeps the stream, and each plan shows the same change. Stop the stream with the AWS CLI first:

  ```bash
  aws bedrock-agentcore-control update-memory --memory-id <memory-id> \
    --stream-delivery-resources '{"resources":[]}'
  ```
- **Remove the role.** When you remove the last `CUSTOM` strategy or the stream, the module deletes
  its role. The memory keeps the ARN of the deleted role and shows a difference in each plan. To
  prevent this, pass your own role in `iam_role_arn`.
- **Slow changes.** In our test, AWS deleted strategies one at a time, in about 2.5 minutes each. A
  memory with three strategies took 7 minutes to create and almost 10 minutes to delete. Use
  credentials that stay valid for long enough.
- **Namespaces.** A namespace decides which records a search can return. The defaults keep actors
  apart: `/strategy/{memoryStrategyId}/actor/{actorId}/`, and one level more for the session of a
  summary. Start and end your own templates with `/`.
- **Reflections.** The reflections of an `EPISODIC` strategy use the namespace of its episodes. If that
  namespace has no `{actorId}`, they combine the data of several actors. `EPISODIC_OVERRIDE` has no
  default: set the namespace in `configuration.reflection`. It must be the same as the namespace of
  the episodes, or a shorter part of it.
- **Access to actors.** A namespace is not a permission. See [Agent Access](#agent-access).
- **IAM role.** The module creates a role only for a `CUSTOM` strategy or `stream_delivery_resources`.
  The identity that runs Terraform then needs `iam:PassRole` on it.
- **Encrypted destinations.** If your stream, bucket or topic uses a KMS key, add the key to
  `iam_role_kms_key_arns`. This is not for `encryption_key_arn`.
- **Record content.** With `level = "FULL_CONTENT"`, the stream contains what users said. The default
  sends only metadata.
- **Resource policy.** The
  [AWS page](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/resource-based-policies.html)
  does not say clearly if a policy that does not name a caller blocks that caller. Allow each caller
  that you need, also in your own account. In our test of a gateway, such a policy did not block a
  different role in the same account. To block other callers, add a `Deny` statement with an
  `aws:PrincipalArn` condition.
- **Tested on real AWS.** Events, and the records of a `USER_PREFERENCE` strategy. These were created,
  but we did not check their records: `SEMANTIC`, `SUMMARIZATION` and `SEMANTIC_OVERRIDE` strategies,
  and a stream. The command that stops the stream works. Other strategies and settings were tested
  only with a mocked provider.
- **Not supported.** Custom namespace variables, because the AWS provider does not have them yet
  ([#50768](https://github.com/hashicorp/terraform-provider-aws/issues/50768)).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.62 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.62 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrockagentcore_memory.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_memory) | resource |
| [aws_bedrockagentcore_memory_strategy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_memory_strategy) | resource |
| [aws_bedrockagentcore_resource_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_resource_policy) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_create"></a> [create](#input\_create) | Determines whether resources will be created (affects all resources) | `bool` | `true` | no |
| <a name="input_create_iam_role"></a> [create\_iam\_role](#input\_create\_iam\_role) | Determines whether the IAM role that the memory uses is created. The module creates it only if a `CUSTOM` strategy or `stream_delivery_resources` needs it | `bool` | `true` | no |
| <a name="input_create_resource_policy"></a> [create\_resource\_policy](#input\_create\_resource\_policy) | Determines whether a resource-based policy is attached to the memory | `bool` | `false` | no |
| <a name="input_description"></a> [description](#input\_description) | Description of the memory | `string` | `null` | no |
| <a name="input_encryption_key_arn"></a> [encryption\_key\_arn](#input\_encryption\_key\_arn) | ARN of the KMS key that encrypts the memory. AWS uses its own key by default. Changing it replaces the memory and deletes its contents | `string` | `null` | no |
| <a name="input_event_expiry_duration"></a> [event\_expiry\_duration](#input\_event\_expiry\_duration) | Number of days to keep the events of short-term memory, from 7 to 365 | `number` | `90` | no |
| <a name="input_iam_role_arn"></a> [iam\_role\_arn](#input\_iam\_role\_arn) | ARN of an existing IAM role for the memory. Required when `create_iam_role` is `false` and a `CUSTOM` strategy or `stream_delivery_resources` is set | `string` | `null` | no |
| <a name="input_iam_role_description"></a> [iam\_role\_description](#input\_iam\_role\_description) | Description of the IAM role | `string` | `"Allows an Amazon Bedrock AgentCore memory to use its models and destinations"` | no |
| <a name="input_iam_role_kms_key_arns"></a> [iam\_role\_kms\_key\_arns](#input\_iam\_role\_kms\_key\_arns) | ARNs of the KMS keys that encrypt the stream in `stream_delivery_resources`, or the bucket and topic of a `SELF_MANAGED` strategy | `list(string)` | `[]` | no |
| <a name="input_iam_role_model_arns"></a> [iam\_role\_model\_arns](#input\_iam\_role\_model\_arns) | ARNs of the Bedrock models and inference profiles that `CUSTOM` strategies can invoke. For an inference profile, also add the foundation model ARN of each Region that it routes to | `list(string)` | `[]` | no |
| <a name="input_iam_role_name"></a> [iam\_role\_name](#input\_iam\_role\_name) | Name to use on the IAM role | `string` | `"agentcore-memory"` | no |
| <a name="input_iam_role_path"></a> [iam\_role\_path](#input\_iam\_role\_path) | Path of the IAM role | `string` | `null` | no |
| <a name="input_iam_role_permissions_boundary"></a> [iam\_role\_permissions\_boundary](#input\_iam\_role\_permissions\_boundary) | ARN of the policy that is used to set the permissions boundary for the IAM role | `string` | `null` | no |
| <a name="input_iam_role_tags"></a> [iam\_role\_tags](#input\_iam\_role\_tags) | A map of additional tags to add to the IAM role | `map(string)` | `{}` | no |
| <a name="input_iam_role_use_name_prefix"></a> [iam\_role\_use\_name\_prefix](#input\_iam\_role\_use\_name\_prefix) | Determines whether the IAM role name (`iam_role_name`) is used as a prefix | `bool` | `true` | no |
| <a name="input_indexed_keys"></a> [indexed\_keys](#input\_indexed\_keys) | A map of metadata keys that you can filter memory records by, at most 10. The value is the type: `STRING`, `STRINGLIST` or `NUMBER`. You can add a key later, but changing or removing one replaces the memory and deletes its contents | `map(string)` | `{}` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the memory. Changing it replaces the memory and deletes its contents | `string` | `""` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_resource_policy_statements"></a> [resource\_policy\_statements](#input\_resource\_policy\_statements) | A map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the resource policy. The key is the default `sid`, so use only letters and numbers. The resource is always the memory | <pre>map(object({<br/>    sid     = optional(string)<br/>    actions = list(string)<br/>    effect  = optional(string, "Allow")<br/>    principals = list(object({<br/>      type        = string<br/>      identifiers = list(string)<br/>    }))<br/>    condition = optional(list(object({<br/>      test     = string<br/>      variable = string<br/>      values   = list(string)<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_source_iam_role_policy_documents"></a> [source\_iam\_role\_policy\_documents](#input\_source\_iam\_role\_policy\_documents) | List of IAM policy documents merged into the IAM role policy. Each `sid` must be unique and must not start with `AgentCore` | `list(string)` | `[]` | no |
| <a name="input_strategies"></a> [strategies](#input\_strategies) | A map of strategies that turn events into long-term memory. The key is the default `name`. `type` is `SEMANTIC`, `SUMMARIZATION`, `USER_PREFERENCE`, `EPISODIC` or `CUSTOM`, with at most one of each built-in type. By default, a `SUMMARIZATION` strategy stores records for each session, and the other types for each actor. The reflections of an `EPISODIC` strategy use its `namespace_templates` by default. To rename a key, use a `moved` block | <pre>map(object({<br/>    name                = optional(string)<br/>    description         = optional(string)<br/>    type                = string<br/>    namespace_templates = optional(set(string))<br/><br/>    configuration = optional(object({<br/>      type = string<br/>      consolidation = optional(object({<br/>        append_to_prompt = string<br/>        model_id         = string<br/>      }))<br/>      extraction = optional(object({<br/>        append_to_prompt = string<br/>        model_id         = string<br/>      }))<br/>      reflection = optional(object({<br/>        append_to_prompt    = string<br/>        model_id            = string<br/>        namespace_templates = set(string)<br/>      }))<br/>      self_managed_configuration = optional(object({<br/>        historical_context_window_size = optional(number)<br/>        invocation_configuration = object({<br/>          payload_delivery_bucket_name = string<br/>          topic_arn                    = string<br/>        })<br/>        trigger_conditions = optional(object({<br/>          message_count        = optional(number)<br/>          idle_session_timeout = optional(number)<br/>          token_count          = optional(number)<br/>        }))<br/>      }))<br/>    }))<br/><br/>    reflection_configuration = optional(object({<br/>      namespace_templates = set(string)<br/>    }))<br/><br/>    metadata_schema = optional(list(object({<br/>      key             = string<br/>      type            = optional(string)<br/>      extraction_type = optional(string)<br/>      llm_extraction_config = optional(object({<br/>        definition                 = string<br/>        llm_extraction_instruction = optional(string)<br/>        validation = optional(object({<br/>          number_validation = optional(object({<br/>            min_value = optional(number)<br/>            max_value = optional(number)<br/>          }))<br/>          string_list_validation = optional(object({<br/>            allowed_values = optional(list(string))<br/>            max_items      = optional(number)<br/>          }))<br/>          string_validation = optional(object({<br/>            allowed_values = list(string)<br/>          }))<br/>        }))<br/>      }))<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_stream_delivery_resources"></a> [stream\_delivery\_resources](#input\_stream\_delivery\_resources) | Kinesis data stream that gets an event when a long-term memory record changes. `level` is `METADATA_ONLY` or `FULL_CONTENT`. If you remove this input, AWS can continue to send records. See the module README | <pre>object({<br/>    kinesis = object({<br/>      data_stream_arn = string<br/>      level           = optional(string, "METADATA_ONLY")<br/>    })<br/>  })</pre> | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to add to all resources | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Create, update and delete timeouts of the memory and its strategies | <pre>object({<br/>    create = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_iam_role_arn"></a> [iam\_role\_arn](#output\_iam\_role\_arn) | ARN of the IAM role that the memory uses |
| <a name="output_iam_role_name"></a> [iam\_role\_name](#output\_iam\_role\_name) | Name of the IAM role that the memory uses |
| <a name="output_iam_role_unique_id"></a> [iam\_role\_unique\_id](#output\_iam\_role\_unique\_id) | Stable and unique string identifying the IAM role |
| <a name="output_memory_arn"></a> [memory\_arn](#output\_memory\_arn) | ARN of the memory |
| <a name="output_memory_id"></a> [memory\_id](#output\_memory\_id) | ID of the memory |
| <a name="output_strategies"></a> [strategies](#output\_strategies) | A map of the strategies, with the ID, name and namespace templates of each |
<!-- END_TF_DOCS -->
