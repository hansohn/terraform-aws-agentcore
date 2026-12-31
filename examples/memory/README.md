# Memory

Configuration in this directory creates a memory with the [memory](../../modules/memory) module:

- Short-term memory that keeps events for 7 days.
- Three built-in strategies, for facts, preferences and summaries.
- A `priority` key that you can filter the facts by.

> [!NOTE]
> This example creates resources that cost money. See
> [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/).

## Usage

```bash
terraform init
terraform plan
terraform apply
```

Write an event:

```bash
aws bedrock-agentcore create-event \
  --memory-id "$(terraform output -raw memory_id)" \
  --actor-id customer-1 \
  --session-id session-1 \
  --event-timestamp "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --payload '[{"conversational":{"role":"USER","content":{"text":"Please email me, I do not like calls."}}}]'
```

AWS extracts the records in the background. After some minutes, search the preferences:

```bash
aws bedrock-agentcore retrieve-memory-records \
  --memory-id "$(terraform output -raw memory_id)" \
  --namespace "/strategy/$(terraform output -json strategies | jq -r .preferences.id)/actor/customer-1/" \
  --search-criteria '{"searchQuery":"How does the customer want to be contacted?"}'
```

Run `terraform destroy` when you are done. It deletes everything in the memory.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.62 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_memory"></a> [memory](#module\_memory) | ../../modules/memory | n/a |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region to deploy into. Defaults to the Region set in the provider configuration | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_memory_arn"></a> [memory\_arn](#output\_memory\_arn) | ARN of the memory |
| <a name="output_memory_id"></a> [memory\_id](#output\_memory\_id) | ID of the memory. Use it to write events and search records |
| <a name="output_strategies"></a> [strategies](#output\_strategies) | Strategies of the memory |
<!-- END_TF_DOCS -->
