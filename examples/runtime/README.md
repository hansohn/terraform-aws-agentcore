# Agent Runtime

Configuration in this directory creates an agent with the [runtime](../../modules/runtime) module:

- A small Python agent that returns the prompt that it receives. It does not call a model.
- A versioned S3 bucket for the code. A change to `app/main.py` deploys a new version.
- A `preview` endpoint next to the `DEFAULT` endpoint that AWS creates.

> [!NOTE]
> This example creates resources that cost money. See
> [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/).

## Usage

```bash
terraform init
terraform plan
terraform apply
```

Invoke the agent:

```bash
aws bedrock-agentcore invoke-agent-runtime \
  --agent-runtime-arn "$(terraform output -raw agent_runtime_arn)" \
  --cli-binary-format raw-in-base64-out \
  --payload '{"prompt":"Hello"}' \
  /dev/stdout
```

Run `terraform destroy` when you are done. AWS creates the log groups, so Terraform does not delete
them. The `log_group_name` output has the name of the main one.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_archive"></a> [archive](#requirement\_archive) | >= 2.4 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.68 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_archive"></a> [archive](#provider\_archive) | >= 2.4 |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.68 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_code_bucket"></a> [code\_bucket](#module\_code\_bucket) | terraform-aws-modules/s3-bucket/aws | ~> 5.18 |
| <a name="module_runtime"></a> [runtime](#module\_runtime) | ../../modules/runtime | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_s3_object.agent](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_object) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region to deploy into. Defaults to the Region set in the provider configuration | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_agent_runtime_arn"></a> [agent\_runtime\_arn](#output\_agent\_runtime\_arn) | ARN of the agent runtime. Use it to invoke the agent |
| <a name="output_agent_runtime_version"></a> [agent\_runtime\_version](#output\_agent\_runtime\_version) | Latest version of the agent runtime |
| <a name="output_endpoints"></a> [endpoints](#output\_endpoints) | Endpoints of the agent runtime |
| <a name="output_log_group_name"></a> [log\_group\_name](#output\_log\_group\_name) | Name of the CloudWatch log group that AWS creates for the agent |
<!-- END_TF_DOCS -->
