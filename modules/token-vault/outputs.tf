################################################################################
# Token Vault
################################################################################

output "token_vault_arn" {
  description = "ARN of the account's token vault"
  value       = local.token_vault_arn
}

output "key_type" {
  description = "Type of the key that encrypts the token vault: `CustomerManagedKey`, or `ServiceManagedKey` for a key that AWS owns"
  value       = try(aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].key_type, null)
}

################################################################################
# Key Policy
################################################################################

output "kms_key_policy_json" {
  description = "Key policy statements that let AgentCore use the key for the token vault. Add them to the policy of the key, together with a statement for the administrators of the key"
  value       = try(data.aws_iam_policy_document.kms_key[0].json, null)
}
