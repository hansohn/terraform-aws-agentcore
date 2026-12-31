################################################################################
# Identity
################################################################################

output "workload_identities" {
  description = "Workload identities"
  value       = module.identity.workload_identities
}

output "api_key_credential_providers" {
  description = "API key credential providers"
  value       = module.identity.api_key_credential_providers
}

output "oauth2_credential_providers" {
  description = "OAuth2 credential providers, with the callback URL to register with the vendor"
  value       = module.identity.oauth2_credential_providers
}

################################################################################
# Secret
################################################################################

output "secret_arn" {
  description = "ARN of the secret. Replace the placeholders in it with your credentials"
  value       = aws_secretsmanager_secret.this.arn
}
