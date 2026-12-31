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
<!-- END_TF_DOCS -->
