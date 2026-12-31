################################################################################
# Gateway
################################################################################

output "gateway_url" {
  description = "URL of the gateway. Give it to an MCP client"
  value       = module.gateway.gateway_url
}

output "gateway_arn" {
  description = "ARN of the gateway"
  value       = module.gateway.gateway_arn
}

output "targets" {
  description = "Targets of the gateway"
  value       = module.gateway.targets
}
