# Identity

Configuration in this directory creates credentials for agents with the
[identity](../../modules/identity) module:

- A workload identity for an agent that runs outside AgentCore.
- An API key and a GitHub OAuth client, which read their secrets from AWS Secrets Manager.
- A secret with placeholders. It works as an example, but not as a real login.

> [!NOTE]
> This example creates resources that cost money. See
> [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/).

## Usage

```bash
terraform init
terraform plan
terraform apply
```

To use your own credentials, edit the secret in the AWS console. Do not put them in the Terraform
code. Then register the `callback_url` output with GitHub.

Run `terraform destroy` when you are done.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.67 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.67 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_identity"></a> [identity](#module\_identity) | ../../modules/identity | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_secretsmanager_secret.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/secretsmanager_secret) | resource |
| [aws_secretsmanager_secret_version.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/secretsmanager_secret_version) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region to deploy into. Defaults to the Region set in the provider configuration | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_api_key_credential_providers"></a> [api\_key\_credential\_providers](#output\_api\_key\_credential\_providers) | API key credential providers |
| <a name="output_oauth2_credential_providers"></a> [oauth2\_credential\_providers](#output\_oauth2\_credential\_providers) | OAuth2 credential providers, with the callback URL to register with the vendor |
| <a name="output_secret_arn"></a> [secret\_arn](#output\_secret\_arn) | ARN of the secret. Replace the placeholders in it with your credentials |
| <a name="output_workload_identities"></a> [workload\_identities](#output\_workload\_identities) | Workload identities |
<!-- END_TF_DOCS -->
