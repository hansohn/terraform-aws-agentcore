# Policy

Configuration in this directory creates an MCP server with rules for its tools. It uses the
[policy](../../modules/policy) and [gateway](../../modules/gateway) modules:

- A gateway with two tools, `get_order` and `refund_order`. A small Lambda function with sample data runs
  both.
- A policy engine that denies each call that no policy permits.
- Two policies: callers in your account can read orders, and can refund at most 50 dollars.

> [!NOTE]
> This example creates resources that cost money. See
> [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/).

## Usage

```bash
terraform init
terraform plan
terraform apply
```

Define a command that calls a tool. Replace `us-east-1` with your Region if it is different:

```bash
eval "$(aws configure export-credentials --format env)"

call_tool() {
  curl -s "$(terraform output -raw gateway_url)" \
    --aws-sigv4 "aws:amz:us-east-1:bedrock-agentcore" \
    --user "$AWS_ACCESS_KEY_ID:$AWS_SECRET_ACCESS_KEY" \
    -H "x-amz-security-token: $AWS_SESSION_TOKEN" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json, text/event-stream" \
    -H "MCP-Protocol-Version: 2025-11-25" \
    -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"$1\",\"arguments\":$2}}"
  echo
}
```

If your credentials are not temporary, remove the `x-amz-security-token` line.

The policies permit the first two calls. The engine denies the third call, because the amount is more
than 5000 cents:

```bash
call_tool orders___get_order '{"order_id":"1001"}'
call_tool orders___refund_order '{"order_id":"1001","amount_cents":2500}'
call_tool orders___refund_order '{"order_id":"1001","amount_cents":9900}'
```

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
| <a name="module_policy"></a> [policy](#module\_policy) | ../../modules/policy | n/a |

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
| <a name="output_gateway_url"></a> [gateway\_url](#output\_gateway\_url) | URL of the gateway. Give it to an MCP client |
| <a name="output_policies"></a> [policies](#output\_policies) | Policies of the engine |
| <a name="output_policy_engine_arn"></a> [policy\_engine\_arn](#output\_policy\_engine\_arn) | ARN of the policy engine |
<!-- END_TF_DOCS -->
