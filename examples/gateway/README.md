# Gateway

Configuration in this directory creates an MCP server with the [gateway](../../modules/gateway) module:

- A gateway that accepts callers with IAM credentials.
- A `get_order` tool that calls a small Lambda function with sample data.

> [!NOTE]
> This example creates resources that cost money. See
> [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/).

## Usage

```bash
terraform init
terraform plan
terraform apply
```

Call the tool. Replace `us-east-1` with your Region if it is different:

```bash
eval "$(aws configure export-credentials --format env)"

curl -s "$(terraform output -raw gateway_url)" \
  --aws-sigv4 "aws:amz:us-east-1:bedrock-agentcore" \
  --user "$AWS_ACCESS_KEY_ID:$AWS_SECRET_ACCESS_KEY" \
  -H "x-amz-security-token: $AWS_SESSION_TOKEN" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "MCP-Protocol-Version: 2025-11-25" \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"orders___get_order","arguments":{"order_id":"1001"}}}'
```

If your credentials are not temporary, remove the `x-amz-security-token` line.

Run `terraform destroy` when you are done.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_archive"></a> [archive](#requirement\_archive) | >= 2.4 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.63 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_archive"></a> [archive](#provider\_archive) | >= 2.4 |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.63 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_gateway"></a> [gateway](#module\_gateway) | ../../modules/gateway | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_role.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_lambda_function.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_function) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region to deploy into. Defaults to the Region set in the provider configuration | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_gateway_arn"></a> [gateway\_arn](#output\_gateway\_arn) | ARN of the gateway |
| <a name="output_gateway_url"></a> [gateway\_url](#output\_gateway\_url) | URL of the gateway. Give it to an MCP client |
| <a name="output_targets"></a> [targets](#output\_targets) | Targets of the gateway |
<!-- END_TF_DOCS -->
