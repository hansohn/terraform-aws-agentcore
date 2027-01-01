mock_provider "aws" {
  mock_resource "aws_bedrockagentcore_policy_engine" {
    defaults = {
      policy_engine_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:policy-engine/support-abcde12345"
      policy_engine_id  = "support-abcde12345"
    }
  }

  mock_resource "aws_bedrockagentcore_policy" {
    defaults = {
      policy_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:policy-engine/support-abcde12345/policy/read-abcde12345"
      policy_id  = "read-abcde12345"
    }
  }
}

variables {
  name = "support"
  tags = {
    Environment = "test"
  }
}

run "disabled" {
  command = plan

  variables {
    create   = false
    name     = ""
    policies = { read = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } } } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_policy_engine.this) + length(aws_bedrockagentcore_policy.this) == 0
    error_message = "No resources should be planned when create is false."
  }

  assert {
    condition     = output.policy_engine_id == null && output.policy_engine_arn == null && length(output.policies) == 0
    error_message = "Outputs should be empty when create is false."
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_bedrockagentcore_policy_engine.this[0].name == "support" && aws_bedrockagentcore_policy_engine.this[0].tags["Environment"] == "test"
    error_message = "The engine should have the name and the tags."
  }

  assert {
    condition     = length(aws_bedrockagentcore_policy.this) == 0 && output.policy_engine_id == "support-abcde12345" && endswith(output.policy_engine_arn, "policy-engine/support-abcde12345")
    error_message = "The module should create only the engine by default."
  }
}

run "policies" {
  command = apply

  variables {
    description        = "Rules for support tools"
    region             = "us-west-2"
    encryption_key_arn = "arn:aws:kms:us-east-1:123456789012:key/11111111-2222-3333-4444-555555555555"
    timeouts           = { create = "10m" }
    policies = {
      read  = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } } }
      write = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } }, name = "write_orders", description = "Writes", validation_mode = "IGNORE_ALL_FINDINGS", timeouts = { create = "8m" } }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_policy_engine.this[0].encryption_key_arn == var.encryption_key_arn && aws_bedrockagentcore_policy_engine.this[0].timeouts.create == "10m"
    error_message = "The engine should have the key and the timeout."
  }

  assert {
    condition     = aws_bedrockagentcore_policy_engine.this[0].description == "Rules for support tools" && aws_bedrockagentcore_policy.this["write"].description == "Writes" && aws_bedrockagentcore_policy.this["read"].description == null
    error_message = "The engine and the policies should have their descriptions."
  }

  assert {
    condition     = alltrue([for v in concat(aws_bedrockagentcore_policy_engine.this[*], values(aws_bedrockagentcore_policy.this)) : v.region == "us-west-2"])
    error_message = "All resources should be in the Region."
  }

  assert {
    condition     = alltrue([for v in aws_bedrockagentcore_policy.this : v.policy_engine_id == "support-abcde12345"])
    error_message = "The policies should be in the new engine."
  }

  assert {
    condition     = aws_bedrockagentcore_policy.this["read"].name == "read" && aws_bedrockagentcore_policy.this["read"].validation_mode == null && aws_bedrockagentcore_policy.this["read"].definition[0].cedar[0].statement == var.policies["read"].definition.cedar.statement
    error_message = "The key should be the name, and the statement should not change."
  }

  assert {
    condition     = aws_bedrockagentcore_policy.this["write"].name == "write_orders" && aws_bedrockagentcore_policy.this["write"].validation_mode == "IGNORE_ALL_FINDINGS" && aws_bedrockagentcore_policy.this["write"].timeouts.create == "8m"
    error_message = "The settings of the policy should be used."
  }

  assert {
    condition     = output.policies["write"].name == "write_orders" && output.policies["write"].policy_id == "read-abcde12345" && endswith(output.policies["write"].arn, "/policy/read-abcde12345")
    error_message = "The output should have the policies."
  }
}

run "existing_policy_engine" {
  command = apply

  variables {
    create_policy_engine = false
    policy_engine_id     = "other-abcde12345"
    name                 = ""
    policies             = { read = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } } } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_policy_engine.this) == 0 && aws_bedrockagentcore_policy.this["read"].policy_engine_id == "other-abcde12345"
    error_message = "The policy should be in the existing engine."
  }

  assert {
    condition     = output.policy_engine_id == "other-abcde12345" && output.policy_engine_arn == null
    error_message = "The output should have the ID of the existing engine."
  }
}

run "rejects_missing_name" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "rejects_name_with_hyphen" {
  command = plan

  variables {
    name = "support-tools"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    name = "abbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  }

  expect_failures = [var.name]
}

run "rejects_missing_policy_engine_id" {
  command = plan

  variables {
    create_policy_engine = false
  }

  expect_failures = [var.policy_engine_id]
}

run "rejects_unused_policy_engine_id" {
  command = plan

  variables {
    policy_engine_id = "other-abcde12345"
  }

  expect_failures = [var.policy_engine_id]
}

run "rejects_key_alias" {
  command = plan

  variables {
    encryption_key_arn = "arn:aws:kms:us-east-1:123456789012:alias/agents"
  }

  expect_failures = [var.encryption_key_arn]
}

run "rejects_policy_name_with_hyphen" {
  command = plan

  variables {
    policies = { read-orders = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } } } }
  }

  expect_failures = [var.policies]
}

run "rejects_duplicate_policy_names" {
  command = plan

  variables {
    policies = {
      read  = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } } }
      other = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } }, name = "read" }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_short_statement" {
  command = plan

  variables {
    policies = { read = { definition = { cedar = { statement = "permit" } } } }
  }

  expect_failures = [var.policies]
}

run "rejects_validation_mode" {
  command = plan

  variables {
    policies = { read = { definition = { cedar = { statement = "permit(principal, action == AgentCore::Action::\"orders___get_order\", resource == AgentCore::Gateway::\"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345\") when { context.input.amount < 10 };" } }, validation_mode = "NONE" } }
  }

  expect_failures = [var.policies]
}

run "rejects_long_statement" {
  command = plan

  variables {
    policies = { read = { definition = { cedar = { statement = join("", [for i in range(1001) : "permit(a);"]) } } } }
  }

  expect_failures = [var.policies]
}

# The statement of a policy has the ARN of a gateway, which is not known at plan time.
run "unknown_values" {
  command = plan

  module {
    source = "./tests/fixtures/unknown-values"
  }
}
