################################################################################
# Token Vault
################################################################################

output "token_vault_arn" {
  description = "ARN of the token vault"
  value       = module.token_vault.token_vault_arn
}

output "key_type" {
  description = "Type of the key that encrypts the token vault"
  value       = module.token_vault.key_type
}

output "kms_key_arn" {
  description = "ARN of the KMS key of this example"
  value       = aws_kms_key.this.arn
}
