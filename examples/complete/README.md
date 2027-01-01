# Complete

Configuration in this directory creates a support agent with all the v0.1 modules:

- [runtime](../../modules/runtime) hosts a small Python agent that calls Amazon Nova 2 Lite.
- [memory](../../modules/memory) keeps the conversation, and learns the preferences of each customer.
- [gateway](../../modules/gateway) gives the agent a `get_order` tool.
- [identity](../../modules/identity) holds the API key that the gateway sends to the API behind the tool.

The API is a sample REST API in Amazon API Gateway. The agent never sees its key.

> [!NOTE]
> This example creates resources that cost money. See
> [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/) and
> [Amazon Bedrock pricing](https://aws.amazon.com/bedrock/pricing/).

## Usage

Build the agent with [uv](https://docs.astral.sh/uv/). AgentCore runs it on `arm64`, so download the
packages for that architecture. Run both commands again after you change `app/`:

```bash
uv pip install --python-version 3.13 --python-platform aarch64-manylinux2014 \
  --only-binary=:all: --target build -r app/requirements.txt
cp app/main.py build/
```

Create the resources. This took 7 minutes in our test:

```bash
terraform init
terraform plan
terraform apply
```

Ask about an order. The session ID must have 33 to 100 letters, digits, hyphens or underscores:

```bash
ask() {
  aws bedrock-agentcore invoke-agent-runtime \
    --agent-runtime-arn "$(terraform output -raw agent_runtime_arn)" \
    --runtime-session-id "$1" \
    --cli-binary-format raw-in-base64-out \
    --payload "$(jq -n --arg prompt "$2" '{customer: "customer-1", prompt: $prompt}')" \
    /dev/stdout
}

SESSION="example-$(uuidgen)"
ask "$SESSION" "Where is order 1001? Please always answer me in French."
ask "$SESSION" "Which order did I ask about?"
```

The second answer uses the conversation in the memory. AWS extracts the preferences in the
background. After some minutes, ask in a new session. The agent should then
answer in French:

```bash
ask "example-$(uuidgen)" "Where is order 1001?"
```

A new API key can need some time before API Gateway accepts it. If the tool fails right after the apply,
try again. For other errors, look in the log group from the `log_group_name` output.

Run `terraform destroy` when you are done. It deletes everything in the memory. AWS creates the log
groups, so Terraform does not delete them.

## Before You Use This in Production

- **Customer.** The agent trusts the `customer` in the request, so any caller can read the memory of
  any customer. Take the customer from a verified token instead. See
  [JWT Authorization](../../modules/runtime/README.md#jwt-authorization).
- **Orders.** The sample API returns an order to any customer. Your API must check that the order
  belongs to the verified customer. Do not let the model choose the customer.
- **API key.** Terraform creates the key of the sample API, so the key is in the state. Set the value
  of a real key outside Terraform.
- **Changes to the API.** AgentCore reads the API only when it creates or updates the target. After you
  change a method, replace the target:

  ```bash
  terraform apply -replace='module.gateway.aws_bedrockagentcore_gateway_target.this["orders"]'
  ```
- **Errors of the API.** In our test, the gateway answered "An internal error occurred" for an unknown
  order, for which the API returns status 404. To tell the agent that an order does not exist, return
  status 200 with a message.
- **Regions.** The `global.` inference profile can send requests to any commercial Region. To keep them in
  one geography, replace `global.` in `main.tf` with a prefix such as `us.`. In `model_arns`, replace the
  ARN without a Region with the ARN of the model in each Region of that profile.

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
| <a name="module_gateway"></a> [gateway](#module\_gateway) | ../../modules/gateway | n/a |
| <a name="module_identity"></a> [identity](#module\_identity) | ../../modules/identity | n/a |
| <a name="module_memory"></a> [memory](#module\_memory) | ../../modules/memory | n/a |
| <a name="module_runtime"></a> [runtime](#module\_runtime) | ../../modules/runtime | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_api_gateway_api_key.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_api_key) | resource |
| [aws_api_gateway_deployment.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_deployment) | resource |
| [aws_api_gateway_integration.get_order](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_integration) | resource |
| [aws_api_gateway_integration_response.get_order](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_integration_response) | resource |
| [aws_api_gateway_method.get_order](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_method) | resource |
| [aws_api_gateway_method_response.get_order](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_method_response) | resource |
| [aws_api_gateway_method_settings.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_method_settings) | resource |
| [aws_api_gateway_resource.order](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_resource) | resource |
| [aws_api_gateway_resource.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_resource) | resource |
| [aws_api_gateway_rest_api.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_rest_api) | resource |
| [aws_api_gateway_stage.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_stage) | resource |
| [aws_api_gateway_usage_plan.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_usage_plan) | resource |
| [aws_api_gateway_usage_plan_key.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_usage_plan_key) | resource |
| [aws_s3_object.agent](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_object) | resource |
| [aws_secretsmanager_secret.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/secretsmanager_secret) | resource |
| [aws_secretsmanager_secret_version.orders](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/secretsmanager_secret_version) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region to deploy into. Defaults to the Region set in the provider configuration | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_agent_runtime_arn"></a> [agent\_runtime\_arn](#output\_agent\_runtime\_arn) | ARN of the agent runtime. Use it to invoke the agent |
| <a name="output_gateway_url"></a> [gateway\_url](#output\_gateway\_url) | URL of the MCP server that the agent uses |
| <a name="output_log_group_name"></a> [log\_group\_name](#output\_log\_group\_name) | Name of the CloudWatch log group that AWS creates for the agent |
| <a name="output_memory_id"></a> [memory\_id](#output\_memory\_id) | ID of the memory |
| <a name="output_preferences_strategy_id"></a> [preferences\_strategy\_id](#output\_preferences\_strategy\_id) | ID of the memory strategy that extracts the preferences |
<!-- END_TF_DOCS -->
