# Amazon Bedrock AgentCore Token Vault

Sets the KMS key that encrypts the token vault. AgentCore Identity keeps the OAuth tokens of your agents
in the token vault. Each account has one token vault in each Region, so this setting applies to all the
agents there.

## Usage

### Your Own Key

The `kms_key_policy_json` output has the statements that AgentCore needs. Add a statement for the
administrators of the key:

```hcl
module "token_vault" {
  source  = "hansohn/agentcore/aws//modules/token-vault"
  version = "~> 0.2.0"

  kms_key_arn = aws_kms_key.token_vault.arn
}

resource "aws_kms_key" "token_vault" {
  description         = "AgentCore token vault"
  enable_key_rotation = true
  policy              = data.aws_iam_policy_document.key.json

  # If the key is replaced, the token vault gets the new key before the old key is deleted.
  lifecycle {
    create_before_destroy = true
  }
}

data "aws_iam_policy_document" "key" {
  source_policy_documents = compact([module.token_vault.kms_key_policy_json])

  statement {
    sid       = "Administration"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::123456789012:root"]
    }
  }
}
```

### Go Back to the AWS Owned Key

Remove `kms_key_arn` and apply. Do this before you remove the module. Keep the key while you need the
tokens that are already stored:

```hcl
module "token_vault" {
  source  = "hansohn/agentcore/aws//modules/token-vault"
  version = "~> 0.2.0"
}
```

See [examples/token-vault](../../examples/token-vault).

## Notes

- **Destroy does not change the token vault.** The token vault continues to use your key after
  `terraform destroy`, or if you set `create` to `false`. If the key is then deleted, AgentCore cannot read
  the stored tokens. Go back to the AWS owned key first.
- **Keep the old key for a time.** In our test, a stored token still worked after the key changed and the old
  key was disabled. AWS does not document this, so keep the old key until you know that your agents do not
  need it. If a token is lost, the agent must get a new one, and a user may have to give access again.
- **If the key is scheduled for deletion.** Cancel the deletion and enable the key. If the key is already
  deleted, the only solution is the
  [`ResetTokenVaultKeyMaterial`](https://docs.aws.amazon.com/bedrock-agentcore-control/latest/APIReference/API_ResetTokenVaultKeyMaterial.html)
  API operation, which permanently deletes the OAuth tokens.
- **Change the key.** The token vault changes in place. Do not remove the old key in the same apply, because
  Terraform can delete it before the token vault changes.
- **Key policy.** Use the `policy` argument of `aws_kms_key`. With a separate `aws_kms_key_policy`, the token
  vault can change before the policy is active.
- **Use the module once.** Use it one time for each account and Region. It replaces the key that the token
  vault has now, also if a person or another tool set it.
- **Who can use the key.** The key policy statements allow any caller in the account to use the key, but
  only through AgentCore Identity and only for the token vault. IAM still controls who can get a token.
- **Secrets are separate.** API keys and client secrets are in AWS Secrets Manager. To use your own key for
  them, set `kms_key_id` on the secret.
- **Permissions to deploy.** You need `bedrock-agentcore:SetTokenVaultCMK` and
  `bedrock-agentcore:GetTokenVault`.
- **Tested on real AWS.** A new key with the policy from this module, and the change back to the AWS owned key.
  A role without KMS permissions stored and read an OAuth token of an application (`M2M`) with each key.
  Tokens that a user gave access to, and a change from one customer managed key to another, were not tested.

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

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrockagentcore_token_vault_cmk.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_token_vault_cmk) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_create"></a> [create](#input\_create) | Determines whether resources will be created (affects all resources) | `bool` | `true` | no |
| <a name="input_kms_key_arn"></a> [kms\_key\_arn](#input\_kms\_key\_arn) | ARN of the KMS key that encrypts the token vault. It must be a symmetric, single-Region key in the same Region. If `null`, the token vault uses a key that AWS owns. Before you delete the key or remove this module, set it to `null` and apply. Tokens that are already stored can still need the key | `string` | `null` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_key_type"></a> [key\_type](#output\_key\_type) | Type of the key that encrypts the token vault: `CustomerManagedKey`, or `ServiceManagedKey` for a key that AWS owns |
| <a name="output_kms_key_policy_json"></a> [kms\_key\_policy\_json](#output\_kms\_key\_policy\_json) | Key policy statements that let AgentCore use the key for the token vault. Add them to the policy of the key, together with a statement for the administrators of the key |
| <a name="output_token_vault_arn"></a> [token\_vault\_arn](#output\_token\_vault\_arn) | ARN of the account's token vault |
<!-- END_TF_DOCS -->
