# Amazon Bedrock AgentCore Policy

Creates a policy engine and its [Cedar](https://www.cedarpolicy.com/) policies. A gateway asks the engine
if a caller can use a tool, and with which input.

## Usage

Connect the module to the [gateway](../gateway) module in both directions. Terraform creates the engine,
then the gateway, then the policies:

```hcl
module "policy" {
  source  = "hansohn/agentcore/aws//modules/policy"
  version = "~> 0.2.0"

  name = "support"

  policies = {
    small_refunds = {
      definition = {
        cedar = {
          statement = <<-EOT
            permit(
              principal is AgentCore::IamEntity,
              action == AgentCore::Action::"${module.gateway.targets["orders"].name}___refund_order",
              resource == AgentCore::Gateway::"${module.gateway.gateway_arn}"
            )
            when { context.input.amount <= 5000 };
          EOT
        }
      }
    }
  }
}

module "gateway" {
  source  = "hansohn/agentcore/aws//modules/gateway"
  version = "~> 0.2.0"

  name = "support-tools"

  policy_engine_configuration = {
    arn  = module.policy.policy_engine_arn
    mode = "ENFORCE"
  }

  targets = {
    orders = {
      # ...
    }
  }
}
```

Use the `targets` output for the name of the target, as above. AWS rejects a policy for a tool that does
not exist, and this reference makes Terraform create the target first. Do not add `depends_on` between
the two modules, because that causes a cycle.

See [examples/policy](../../examples/policy).

### Write a Policy

| Part | Value |
| ---- | ----- |
| `principal` | `AgentCore::IamEntity` for a gateway with `AWS_IAM`. `AgentCore::OAuthUser` for a gateway with `CUSTOM_JWT` |
| `action` | `"<target>___<tool>"` for one tool. `action in AgentCore::Action::"<target>"` for all tools of a target |
| `resource` | The ARN of the gateway. AWS requires it when the policy names an action |
| `context.input` | The input of the tool. An `integer` is a Cedar `Long`. A `number` is a `decimal`, which needs `.lessThanOrEqual(decimal("50.0"))` |

Use `has` before you read an input that the tool does not require:
`context.input has amount && context.input.amount <= 5000`.

### Existing Policy Engine

To manage policies apart from the engine, for example with one state for each team:

```hcl
create_policy_engine = false
policy_engine_id     = "support-a1b2c3d4e5"

policies = { ... }
```

AWS requires policy names that are unique in the account, so use a prefix for each team.

## Notes

- **Access is denied by default.** With `mode = "ENFORCE"`, a caller can use only the tools that a policy
  permits. A `forbid` policy overrides each `permit` policy. To see the decisions before you enforce
  them, set the `mode` of the gateway to `LOG_ONLY`.
- **Policies without a condition.** By default, AWS rejects a policy that is too permissive, too
  restrictive or has no effect. A `permit` policy without a `when` block allows all requests for its
  tool, so AWS can reject it. Add a condition. `validation_mode = "IGNORE_ALL_FINDINGS"` turns off this
  check, but AWS does not recommend it for production.
- **Order of creation.** AWS compares a new policy with the policies that the engine has. Terraform
  creates policies at the same time, so the result of this check can depend on the order.
- **Changes that replace.** A change to `name` creates a new engine, moves the gateway to it, and creates
  the policies again. An enforced gateway denies calls until the apply ends. The first apply can fail
  with `Access denied while calling GetPolicyEngine`, because the new permission of the gateway role is
  not active yet. Run the apply again.
- **Change the encryption key.** Change `name` in the same apply. AWS does not allow two engines with the
  same name, so a change to only `encryption_key_arn` deletes the policies and then fails. An enforced
  gateway then denies all calls. To recover, undo the change and apply again.
- **Delete.** AWS does not delete an engine that has policies or that a gateway uses. Terraform deletes
  them in the correct order if the modules are connected as above.
- **Permissions of the gateway.** The role that the gateway module creates can use the engine. If you
  set `encryption_key_arn`, the role can also need that key. Allow it in the key policy, or in
  `source_iam_role_policy_documents` of the gateway. If you bring your own role, see the
  [AWS page](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-permissions.html).
- **Permissions to deploy.** The identity that runs Terraform also needs
  `bedrock-agentcore:InvokeGateway` and `bedrock-agentcore:ManageResourceScopedPolicy` on the gateway. A
  policy for all gateways needs `bedrock-agentcore:ManageAdminPolicy`.
- **Protect the mode.** An identity with `bedrock-agentcore:UpdateGateway` can change `ENFORCE` to
  `LOG_ONLY` or remove the engine. Give this permission only to identities that you trust.
- **Encryption.** The key policy must let the identities that manage and use the engine use the key. See
  the [AWS page](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-encryption.html).
  Do not delete the key before the engine, because AWS cannot delete the policies without it.
- **Limits.** An engine can have 1,000 policies, and at most 200 KB of policies for each gateway. A
  policy can have 10,000 characters.
- **Turn off the module.** With `create = false`, `policy_engine_arn` is `null`. Also set
  `policy_engine_configuration = null` in the gateway.
- **Tested on real AWS.** A gateway with `AWS_IAM` in `ENFORCE` mode, two `permit` policies for the tools
  of a Lambda function, and a change of the engine name. Other settings, such as `LOG_ONLY`,
  `encryption_key_arn`, `forbid` policies and an existing engine, were tested only with a mocked provider.
- **Not supported.** `LOG_ONLY` for one policy, policies with guardrails or temporal conditions, which use
  the history of a session ([#48648](https://github.com/hashicorp/terraform-provider-aws/issues/48648)), and third-party
  information providers ([#51522](https://github.com/hashicorp/terraform-provider-aws/issues/51522)),
  because the AWS provider does not have them yet.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.50 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.50 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrockagentcore_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_policy) | resource |
| [aws_bedrockagentcore_policy_engine.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_policy_engine) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_create"></a> [create](#input\_create) | Determines whether resources will be created (affects all resources) | `bool` | `true` | no |
| <a name="input_create_policy_engine"></a> [create\_policy\_engine](#input\_create\_policy\_engine) | Determines whether a policy engine is created. Set to `false` to add policies to the engine in `policy_engine_id` | `bool` | `true` | no |
| <a name="input_description"></a> [description](#input\_description) | Description of the policy engine | `string` | `null` | no |
| <a name="input_encryption_key_arn"></a> [encryption\_key\_arn](#input\_encryption\_key\_arn) | ARN of a symmetric KMS key that encrypts the policies. AWS uses its own key by default. If you change it, also change `name` | `string` | `null` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the policy engine. Required when the module creates it. A change replaces the engine and its policies | `string` | `""` | no |
| <a name="input_policies"></a> [policies](#input\_policies) | A map of Cedar policies. The key is the default `name`, which must be unique in the account. `validation_mode` is `FAIL_ON_ANY_FINDINGS`, the default of AWS, or `IGNORE_ALL_FINDINGS` | <pre>map(object({<br/>    name        = optional(string)<br/>    description = optional(string)<br/>    definition = object({<br/>      cedar = object({<br/>        statement = string<br/>      })<br/>    })<br/>    validation_mode = optional(string)<br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_policy_engine_id"></a> [policy\_engine\_id](#input\_policy\_engine\_id) | ID of an existing policy engine. Required when `create_policy_engine` is `false` | `string` | `null` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to add to the policy engine. AWS does not support tags on policies | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Create, update and delete timeouts of the policy engine | <pre>object({<br/>    create = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_policies"></a> [policies](#output\_policies) | A map of the policies, with the name, ID and ARN of each |
| <a name="output_policy_engine_arn"></a> [policy\_engine\_arn](#output\_policy\_engine\_arn) | ARN of the policy engine that the module creates. Give it to `policy_engine_configuration` of the gateway |
| <a name="output_policy_engine_id"></a> [policy\_engine\_id](#output\_policy\_engine\_id) | ID of the policy engine |
<!-- END_TF_DOCS -->
