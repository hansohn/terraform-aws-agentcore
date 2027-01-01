# Harness

Configuration in this directory creates an agent with the [harness](../../modules/harness) module. AWS
runs the agent, so there is no agent code:

- A data analyst that uses the gpt-oss-120b model from OpenAI and the code interpreter that AWS manages.
- Access to that one tool only. The built-in tools, such as the shell, are off.
- A managed memory that keeps events for 7 days and remembers facts.

> [!NOTE]
> This example creates resources that cost money. See
> [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/).

## Usage

```bash
terraform init
terraform plan
terraform apply
```

Ask a question with [uv](https://docs.astral.sh/uv/) and the AWS SDK for Python. The session ID must have
33 to 100 letters, digits, hyphens or underscores:

```bash
SESSION="example-$(uuidgen)"
uv run --with boto3 ask.py "$(terraform output -raw harness_arn)" "$SESSION" "What is the sum of the first 50 prime numbers?"
uv run --with boto3 ask.py "$(terraform output -raw harness_arn)" "$SESSION" "Divide that by 7."
```

The second answer uses the conversation in the memory.

The model must be available in your Region. To use a different one, change `model_id` in `main.tf`.

Run `terraform destroy` when you are done. It deletes the harness and its managed memory. AWS creates
the log group, so Terraform does not delete it. The `log_group_name` output has its name.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.67 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_harness"></a> [harness](#module\_harness) | ../../modules/harness | n/a |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region to deploy into. Defaults to the Region set in the provider configuration | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_harness_arn"></a> [harness\_arn](#output\_harness\_arn) | ARN of the harness. Use it to invoke the agent |
| <a name="output_log_group_name"></a> [log\_group\_name](#output\_log\_group\_name) | Name of the CloudWatch log group that AWS creates for the harness |
| <a name="output_memory_arn"></a> [memory\_arn](#output\_memory\_arn) | ARN of the memory that AWS manages for the harness |
<!-- END_TF_DOCS -->
