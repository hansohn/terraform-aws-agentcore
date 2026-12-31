################################################################################
# Memory
################################################################################

output "memory_id" {
  description = "ID of the memory. Use it to write events and search records"
  value       = module.memory.memory_id
}

output "memory_arn" {
  description = "ARN of the memory"
  value       = module.memory.memory_arn
}

output "strategies" {
  description = "Strategies of the memory"
  value       = module.memory.strategies
}
