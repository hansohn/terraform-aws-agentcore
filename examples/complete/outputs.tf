output "agent_runtime_arn" {
  description = "ARN of the agent runtime. Use it to invoke the agent"
  value       = module.runtime.agent_runtime_arn
}

output "gateway_url" {
  description = "URL of the MCP server that the agent uses"
  value       = module.gateway.gateway_url
}

output "log_group_name" {
  description = "Name of the CloudWatch log group that AWS creates for the agent"
  value       = module.runtime.log_group_name
}

output "memory_id" {
  description = "ID of the memory"
  value       = module.memory.memory_id
}

output "preferences_strategy_id" {
  description = "ID of the memory strategy that extracts the preferences"
  value       = module.memory.strategies["preferences"].id
}
