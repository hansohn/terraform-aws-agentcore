# Amazon Bedrock AgentCore Identity

Creates the credentials that agents use to call other services: API keys and OAuth clients. It also
creates workload identities for agents that run outside AgentCore.

## Usage

### API Key

Store the key in AWS Secrets Manager as JSON, for example `{"api_key":"..."}`. The module only gets a
reference, so it does not put the key in the Terraform state. Set the value of the secret outside
Terraform, or with the write-only argument `secret_string_wo`:

```hcl
module "identity" {
  source  = "hansohn/agentcore/aws//modules/identity"
  version = "~> 0.1.0"

  api_key_credential_providers = {
    search = {
      api_key_secret_config = {
        secret_id = aws_secretsmanager_secret.search.arn
        json_key  = "api_key"
      }
    }
  }
}
```

### OAuth Client

After the apply, register the `callback_url` output with the vendor:

```hcl
oauth2_credential_providers = {
  github = {
    credential_provider_vendor = "GithubOauth2"
    client_id                  = "my-client-id"
    client_secret_config = {
      secret_id = aws_secretsmanager_secret.github.arn
      json_key  = "client_secret"
    }
  }
}
```

### Your Own Identity Provider

```hcl
oauth2_credential_providers = {
  company = {
    credential_provider_vendor = "CustomOauth2"
    client_id                  = "my-client-id"
    client_secret_config = {
      secret_id = aws_secretsmanager_secret.company.arn
      json_key  = "client_secret"
    }
    custom_oauth2_provider_config = {
      oauth_discovery = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }
    }
  }
}
```

### Agent Outside AgentCore

AgentCore creates the identity of a runtime or gateway itself. Create one here only for an agent that
runs somewhere else:

```hcl
workload_identities = {
  billing_agent = { allowed_resource_oauth2_return_urls = ["https://app.example.com/oauth/callback"] }
}
```

### Agent Access

The module does not give your agent access. Add a policy such as this one to the role of the agent:

```hcl
data "aws_iam_policy_document" "agent" {
  statement {
    actions = ["bedrock-agentcore:GetResourceApiKey"]
    resources = [
      module.identity.workload_identity_directory_arn,
      "${module.identity.workload_identity_directory_arn}/workload-identity/support-*",
      module.identity.token_vault_arn,
      module.identity.api_key_credential_providers["search"].arn,
    ]
  }

  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.search.arn]
  }
}
```

For other setups, change the policy:

- **OAuth client.** Use `bedrock-agentcore:GetResourceOauth2Token` and the ARN from
  `oauth2_credential_providers`.
- **Agent outside AgentCore.** Use the ARN from `workload_identities` as the workload identity. Also
  allow `bedrock-agentcore:GetWorkloadAccessToken` on the directory and that identity. If you know the
  user, use `GetWorkloadAccessTokenForJWT`. The role of the [runtime](../runtime) module already has
  both actions.
- **`PRIVATE_KEY_JWT` method.** Replace the secret with `kms:Sign` and `kms:DescribeKey` on the key.
- **`AWS_IAM_ID_TOKEN_JWT` method.** Replace the secret with `sts:GetWebIdentityToken`, and enable
  outbound web identity federation in the account.

See [examples/identity](../../examples/identity).

## Notes

- **Secrets.** The module does not accept an API key or a client secret as a value. Give
  the secret a value before you create the provider.
- **Client IDs.** `client_id` and `tenant_id` are not secret, but the AWS provider hides them in the
  plan. They are in the Terraform state.
- **Who can use a credential.** AWS checks only the IAM role of the agent. Any role in the account
  that can use `*` can use each credential, so list the ARNs.
- **Name changes.** A change to the name or vendor of a credential provider replaces it. Register the
  new `callback_url` with the vendor.
- **Encryption.** Each account has one token vault in each Region. The [token-vault](../token-vault)
  module sets its KMS key, because it applies to all agents in the account.
- **Tested on real AWS.** Workload identities, and an API key that a gateway used. `GithubOauth2` and
  `CustomOauth2` providers were created, but not used to get a token. Other vendors were tested only
  with a mocked provider.
- **Not supported.** Private certificate authorities and the token refresh configuration
  ([#51928](https://github.com/hashicorp/terraform-provider-aws/issues/51928)), because the AWS
  provider does not have them yet.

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

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrockagentcore_api_key_credential_provider.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_api_key_credential_provider) | resource |
| [aws_bedrockagentcore_oauth2_credential_provider.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_oauth2_credential_provider) | resource |
| [aws_bedrockagentcore_workload_identity.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_workload_identity) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_key_credential_providers"></a> [api\_key\_credential\_providers](#input\_api\_key\_credential\_providers) | A map of API keys that agents can use. The key is the default `name`. The API key is read from the `json_key` of an AWS Secrets Manager secret, so this module does not put it in the Terraform state | <pre>map(object({<br/>    name = optional(string)<br/>    api_key_secret_config = object({<br/>      secret_id = string<br/>      json_key  = string<br/>    })<br/>    tags = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_create"></a> [create](#input\_create) | Determines whether resources will be created (affects all resources) | `bool` | `true` | no |
| <a name="input_oauth2_credential_providers"></a> [oauth2\_credential\_providers](#input\_oauth2\_credential\_providers) | A map of OAuth clients that agents can use. The key is the default `name`. `credential_provider_vendor` is a value from the [AWS API](https://docs.aws.amazon.com/bedrock-agentcore-control/latest/APIReference/API_CreateOauth2CredentialProvider.html), such as `GoogleOauth2` or `CustomOauth2`. The client secret is read from the `json_key` of an AWS Secrets Manager secret. `tenant_id` is for `MicrosoftOauth2`. `issuer`, `authorization_endpoint` and `token_endpoint` are for vendors where each customer has their own address, such as `OktaOauth2` | <pre>map(object({<br/>    name                       = optional(string)<br/>    credential_provider_vendor = string<br/>    client_id                  = optional(string)<br/>    client_secret_config = optional(object({<br/>      secret_id = string<br/>      json_key  = string<br/>    }))<br/>    tenant_id              = optional(string)<br/>    issuer                 = optional(string)<br/>    authorization_endpoint = optional(string)<br/>    token_endpoint         = optional(string)<br/><br/>    custom_oauth2_provider_config = optional(object({<br/>      client_authentication_method = optional(string)<br/>      oauth_discovery = object({<br/>        discovery_url = optional(string)<br/>        authorization_server_metadata = optional(object({<br/>          issuer                      = string<br/>          authorization_endpoint      = string<br/>          token_endpoint              = string<br/>          response_types              = optional(set(string))<br/>          token_endpoint_auth_methods = optional(list(string))<br/>        }))<br/>      })<br/>      on_behalf_of_token_exchange_config = optional(object({<br/>        grant_type = string<br/>        token_exchange_grant_type_config = optional(object({<br/>          actor_token_content = string<br/>          actor_token_scopes  = optional(set(string))<br/>        }))<br/>      }))<br/>      private_endpoint = optional(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      }))<br/>      private_endpoint_overrides = optional(map(object({<br/>        managed_vpc_resource = optional(object({<br/>          endpoint_ip_address_type = optional(string, "IPV4")<br/>          routing_domain           = optional(string)<br/>          security_group_ids       = optional(set(string))<br/>          subnet_ids               = set(string)<br/>          tags                     = optional(map(string))<br/>          vpc_identifier           = string<br/>        }))<br/>        self_managed_lattice_resource = optional(object({<br/>          resource_configuration_identifier = string<br/>        }))<br/>      })), {})<br/>      private_key_jwt_config = optional(object({<br/>        kms_key_arn               = string<br/>        signing_algorithm         = optional(string)<br/>        additional_header_claims  = optional(map(string))<br/>        additional_payload_claims = optional(map(string))<br/>      }))<br/>    }))<br/><br/>    tags = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to add to all resources | `map(string)` | `{}` | no |
| <a name="input_workload_identities"></a> [workload\_identities](#input\_workload\_identities) | A map of workload identities for agents that run outside AgentCore Runtime. AgentCore creates the identity of a runtime or gateway itself. The key is the default `name`. `allowed_resource_oauth2_return_urls` lists the pages of your application that a user can return to after they give consent | <pre>map(object({<br/>    name                                = optional(string)<br/>    allowed_resource_oauth2_return_urls = optional(set(string))<br/>    tags                                = optional(map(string), {})<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_api_key_credential_providers"></a> [api\_key\_credential\_providers](#output\_api\_key\_credential\_providers) | A map of the API key credential providers, with the name and ARN of each |
| <a name="output_oauth2_credential_providers"></a> [oauth2\_credential\_providers](#output\_oauth2\_credential\_providers) | A map of the OAuth2 credential providers, with the name, ARN and callback URL of each. Register the callback URL with the vendor |
| <a name="output_token_vault_arn"></a> [token\_vault\_arn](#output\_token\_vault\_arn) | ARN of the account's token vault. An IAM policy that lets an agent get credentials must include it |
| <a name="output_workload_identities"></a> [workload\_identities](#output\_workload\_identities) | A map of the workload identities, with the name and ARN of each |
| <a name="output_workload_identity_directory_arn"></a> [workload\_identity\_directory\_arn](#output\_workload\_identity\_directory\_arn) | ARN of the account's workload identity directory. An IAM policy that lets an agent get credentials must include it |
<!-- END_TF_DOCS -->
