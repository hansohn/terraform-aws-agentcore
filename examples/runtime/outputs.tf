################################################################################
# Agent Runtime
################################################################################

output "agent_runtime_arn" {
  description = "ARN of the agent runtime. Use it to invoke the agent"
  value       = module.runtime.agent_runtime_arn
}

output "agent_runtime_version" {
  description = "Latest version of the agent runtime"
  value       = module.runtime.agent_runtime_version
}

output "endpoints" {
  description = "Endpoints of the agent runtime"
  value       = module.runtime.endpoints
}

output "log_group_name" {
  description = "Name of the CloudWatch log group that AWS creates for the agent"
  value       = module.runtime.log_group_name
}
