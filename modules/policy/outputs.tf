################################################################################
# Policy Engine
################################################################################

output "policy_engine_id" {
  description = "ID of the policy engine"
  value       = var.create ? local.policy_engine_id : null
}

output "policy_engine_arn" {
  description = "ARN of the policy engine that the module creates. Give it to `policy_engine_configuration` of the gateway"
  value       = try(aws_bedrockagentcore_policy_engine.this[0].policy_engine_arn, null)
}

################################################################################
# Policy
################################################################################

output "policies" {
  description = "A map of the policies, with the name, ID and ARN of each"
  value = {
    for k, v in aws_bedrockagentcore_policy.this : k => {
      name      = v.name
      policy_id = v.policy_id
      arn       = v.policy_arn
    }
  }
}
