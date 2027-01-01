################################################################################
# Gateway
################################################################################

output "gateway_url" {
  description = "URL of the gateway. Give it to an MCP client"
  value       = module.gateway.gateway_url
}

################################################################################
# Policy
################################################################################

output "policy_engine_arn" {
  description = "ARN of the policy engine"
  value       = module.policy.policy_engine_arn
}

output "policies" {
  description = "Policies of the engine"
  value       = module.policy.policies
}
