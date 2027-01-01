################################################################################
# Harness
################################################################################

output "harness_arn" {
  description = "ARN of the harness. Use it to invoke the agent"
  value       = module.harness.harness_arn
}

output "memory_arn" {
  description = "ARN of the memory that AWS manages for the harness"
  value       = module.harness.memory_arn
}

output "log_group_name" {
  description = "Name of the CloudWatch log group that AWS creates for the harness"
  value       = module.harness.log_group_name
}
