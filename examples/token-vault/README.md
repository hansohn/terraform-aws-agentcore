# Token Vault

Configuration in this directory encrypts the token vault of your account with your own KMS key. It uses
the [token-vault](../../modules/token-vault) module.

> [!WARNING]
> Each account has one token vault in each Region. This example changes the key for all the agents in that
> account and Region. Do not use it where the token vault already has a key of its own.

> [!NOTE]
> This example creates a KMS key, which costs money. See
> [AWS KMS pricing](https://aws.amazon.com/kms/pricing/).

## Usage

```bash
terraform init
terraform plan
terraform apply
```

Look at the key of the token vault:

```bash
aws bedrock-agentcore-control get-token-vault
```

## Clean Up

Terraform does not change the token vault on destroy. First go back to the key that AWS owns, and then
destroy the example:

```bash
terraform apply -var use_customer_managed_key=false
terraform destroy
```

If you do only the second step, the token vault continues to use a key that AWS KMS will delete. AgentCore
then cannot use the token vault. Tokens that agents stored while they used this example can still need its
key, so do not store tokens that you want to keep.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.18 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.18 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_token_vault"></a> [token\_vault](#module\_token\_vault) | ../../modules/token-vault | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_kms_key.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region to deploy into. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_use_customer_managed_key"></a> [use\_customer\_managed\_key](#input\_use\_customer\_managed\_key) | Determines whether the token vault uses the key of this example. Set it to `false` and apply before you destroy the example | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_key_type"></a> [key\_type](#output\_key\_type) | Type of the key that encrypts the token vault |
| <a name="output_kms_key_arn"></a> [kms\_key\_arn](#output\_kms\_key\_arn) | ARN of the KMS key of this example |
| <a name="output_token_vault_arn"></a> [token\_vault\_arn](#output\_token\_vault\_arn) | ARN of the token vault |
<!-- END_TF_DOCS -->
