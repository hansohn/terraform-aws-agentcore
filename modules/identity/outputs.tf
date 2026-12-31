################################################################################
# Workload Identity
################################################################################

output "workload_identities" {
  description = "A map of the workload identities, with the name and ARN of each"
  value = {
    for k, v in aws_bedrockagentcore_workload_identity.this : k => {
      name = v.name
      arn  = v.workload_identity_arn
    }
  }
}

output "workload_identity_directory_arn" {
  description = "ARN of the account's workload identity directory. An IAM policy that lets an agent get credentials must include it"
  value       = var.create ? "${local.agentcore_arn}:workload-identity-directory/default" : null
}

################################################################################
# Credential Providers
################################################################################

output "api_key_credential_providers" {
  description = "A map of the API key credential providers, with the name and ARN of each"
  value = {
    for k, v in aws_bedrockagentcore_api_key_credential_provider.this : k => {
      name = v.name
      arn  = v.credential_provider_arn
    }
  }
}

output "oauth2_credential_providers" {
  description = "A map of the OAuth2 credential providers, with the name, ARN and callback URL of each. Register the callback URL with the vendor"
  value = {
    for k, v in aws_bedrockagentcore_oauth2_credential_provider.this : k => {
      name         = v.name
      arn          = v.credential_provider_arn
      callback_url = v.callback_url
    }
  }
}

output "token_vault_arn" {
  description = "ARN of the account's token vault. An IAM policy that lets an agent get credentials must include it"
  value       = var.create ? "${local.agentcore_arn}:token-vault/default" : null
}
