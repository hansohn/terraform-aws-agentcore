mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  # The mocked provider cannot render policy JSON; give documents a valid body so
  # resources that consume them can be applied. Tests check the `statement` blocks.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/agentcore-memory-1"
    }
  }

  mock_resource "aws_bedrockagentcore_memory" {
    defaults = {
      id  = "support-abcde12345"
      arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/support-abcde12345"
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
    create                 = false
    name                   = ""
    strategies             = { facts = { type = "SEMANTIC" }, custom = { type = "CUSTOM", configuration = { type = "SEMANTIC_OVERRIDE" } } }
    create_resource_policy = true
  }

  assert {
    condition     = length(aws_bedrockagentcore_memory.this) + length(aws_bedrockagentcore_memory_strategy.this) + length(aws_bedrockagentcore_resource_policy.this) + length(aws_iam_role.this) + length(aws_iam_role_policy.this) == 0
    error_message = "No resources should be planned when create is false."
  }

  assert {
    condition     = output.memory_id == null && output.memory_arn == null && output.iam_role_arn == null && length(output.strategies) == 0
    error_message = "Outputs should be empty when create is false."
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_bedrockagentcore_memory.this[0].event_expiry_duration == 90 && length(aws_bedrockagentcore_memory_strategy.this) == 0
    error_message = "The default should be a short-term memory that keeps events for 90 days."
  }

  assert {
    condition     = length(aws_iam_role.this) == 0 && output.iam_role_arn == null
    error_message = "A memory that needs no role should not get one."
  }
}

run "built_in_strategies" {
  command = apply

  variables {
    indexed_keys = { priority = "STRING" }
    strategies = {
      facts       = { type = "SEMANTIC", metadata_schema = [{ key = "priority", type = "STRING", llm_extraction_config = { definition = "Urgency", validation = { string_validation = { allowed_values = ["high", "low"] } } } }] }
      preferences = { type = "USER_PREFERENCE", name = "likes", namespace_templates = ["/users/{actorId}/"] }
      summaries   = { type = "SUMMARIZATION" }
      episodes    = { type = "EPISODIC" }
    }
  }

  assert {
    condition     = length(aws_iam_role.this) == 0
    error_message = "Built-in strategies need no role."
  }

  assert {
    condition     = one(aws_bedrockagentcore_memory_strategy.this["facts"].namespace_templates) == "/strategy/{memoryStrategyId}/actor/{actorId}/" && one(aws_bedrockagentcore_memory_strategy.this["summaries"].namespace_templates) == "/strategy/{memoryStrategyId}/actor/{actorId}/session/{sessionId}/"
    error_message = "Facts should be stored for each actor, and summaries for each session."
  }

  assert {
    condition     = output.strategies["preferences"].name == "likes" && one(output.strategies["preferences"].namespace_templates) == "/users/{actorId}/"
    error_message = "The name and the namespace template should override the defaults."
  }

  assert {
    condition     = one(aws_bedrockagentcore_memory_strategy.this["episodes"].reflection_configuration[0].namespace_templates) == "/strategy/{memoryStrategyId}/actor/{actorId}/"
    error_message = "Reflections should not combine actors by default."
  }

  assert {
    condition     = aws_bedrockagentcore_memory_strategy.this["facts"].memory_record_schema[0].metadata_schema[0].extraction_config[0].llm_extraction_config[0].validation[0].string_validation[0].allowed_values[0] == "high"
    error_message = "The metadata schema should be sent."
  }
}

run "reflections_follow_episodes" {
  command = plan

  variables {
    strategies = { episodes = { type = "EPISODIC", namespace_templates = ["/users/{actorId}/"] } }
  }

  assert {
    condition     = one(aws_bedrockagentcore_memory_strategy.this["episodes"].reflection_configuration[0].namespace_templates) == "/users/{actorId}/"
    error_message = "Reflections should use the namespace of the episodes by default."
  }
}

run "model_override" {
  command = apply

  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"]
    strategies = {
      travel = {
        type = "CUSTOM"
        configuration = {
          type          = "SEMANTIC_OVERRIDE"
          extraction    = { append_to_prompt = "Extract travel facts.", model_id = "amazon.nova-micro-v1:0" }
          consolidation = { append_to_prompt = "Merge travel facts.", model_id = "amazon.nova-micro-v1:0" }
        }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_memory.this[0].memory_execution_role_arn == aws_iam_role.this[0].arn
    error_message = "The memory should use the created role."
  }

  assert {
    condition     = one(flatten([for s in data.aws_iam_policy_document.this[0].statement : s.resources])) == "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"
    error_message = "The role should only invoke the listed model."
  }

  assert {
    condition = (
      toset(flatten([for c in data.aws_iam_policy_document.assume_role[0].statement[0].condition : c.values])) ==
      toset(["123456789012", "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/*"])
    )
    error_message = "The trust policy should be limited to the memories of this account and Region."
  }
}

run "episodic_override" {
  command = plan

  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"]
    strategies = {
      episodes = {
        type = "CUSTOM"
        configuration = {
          type       = "EPISODIC_OVERRIDE"
          reflection = { append_to_prompt = "Reflect.", model_id = "amazon.nova-micro-v1:0", namespace_templates = ["/strategy/{memoryStrategyId}/"] }
        }
      }
    }
  }

  assert {
    condition     = one(aws_bedrockagentcore_memory_strategy.this["episodes"].configuration[0].reflection[0].namespace_templates) == "/strategy/{memoryStrategyId}/"
    error_message = "The reflection should be sent."
  }
}

run "self_managed" {
  command = apply

  variables {
    iam_role_kms_key_arns = ["arn:aws:kms:us-east-1:123456789012:key/1"]
    strategies = {
      pipeline = {
        type = "CUSTOM"
        configuration = {
          type = "SELF_MANAGED"
          self_managed_configuration = {
            invocation_configuration = { payload_delivery_bucket_name = "payloads", topic_arn = "arn:aws:sns:us-east-1:123456789012:jobs" }
            trigger_conditions       = { message_count = 6 }
          }
        }
      }
    }
  }

  assert {
    condition = (
      toset(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreDeliverPayloads"])) == toset(["arn:aws:s3:::payloads", "arn:aws:s3:::payloads/*"]) &&
      one(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreNotify"])) == "arn:aws:sns:us-east-1:123456789012:jobs"
    )
    error_message = "The role should reach only the bucket and topic of the strategy."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.this[0].statement : s.actions if s.sid == "AgentCoreUseKeys"]), "kms:Decrypt")
    error_message = "An encrypted bucket or topic needs the decrypt permission."
  }

  assert {
    condition = (
      aws_bedrockagentcore_memory_strategy.this["pipeline"].configuration[0].self_managed_configuration[0].trigger_conditions[0].message_based_trigger[0].message_count == 6 &&
      length(aws_bedrockagentcore_memory_strategy.this["pipeline"].configuration[0].self_managed_configuration[0].trigger_conditions[0].token_based_trigger) == 0
    )
    error_message = "Only the trigger that is set should be sent."
  }
}

run "stream" {
  command = apply

  variables {
    stream_delivery_resources = { kinesis = { data_stream_arn = "arn:aws:kinesis:us-east-1:123456789012:stream/records" } }
    iam_role_kms_key_arns     = ["arn:aws:kms:us-east-1:123456789012:key/1"]
  }

  assert {
    condition     = aws_bedrockagentcore_memory.this[0].stream_delivery_resources[0].resource[0].kinesis[0].content_configuration[0].level == "METADATA_ONLY"
    error_message = "The stream should not get the content of the records by default."
  }

  assert {
    condition     = one(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreStreamRecords"])) == "arn:aws:kinesis:us-east-1:123456789012:stream/records"
    error_message = "The role should write only to the stream."
  }

  assert {
    condition     = one(one([for s in data.aws_iam_policy_document.this[0].statement : s.actions if s.sid == "AgentCoreUseKeys"])) == "kms:GenerateDataKey"
    error_message = "A stream key should not get the decrypt permission."
  }
}

run "existing_role" {
  command = apply

  variables {
    create_iam_role           = false
    iam_role_arn              = "arn:aws:iam::123456789012:role/existing"
    stream_delivery_resources = { kinesis = { data_stream_arn = "arn:aws:kinesis:us-east-1:123456789012:stream/records" } }
  }

  assert {
    condition     = length(aws_iam_role.this) == 0 && aws_bedrockagentcore_memory.this[0].memory_execution_role_arn == "arn:aws:iam::123456789012:role/existing" && output.iam_role_arn == "arn:aws:iam::123456789012:role/existing"
    error_message = "The memory should use the role that is passed in."
  }
}

run "no_role_needed" {
  command = plan
  variables {
    create_iam_role = false
  }
}

run "resource_policy" {
  command = apply

  variables {
    create_resource_policy = true
    resource_policy_statements = {
      Partner = {
        actions    = ["bedrock-agentcore:RetrieveMemoryRecords"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::210987654321:root"] }]
      }
    }
  }

  assert {
    condition     = one(data.aws_iam_policy_document.resource_policy[0].statement[0].resources) == output.memory_arn && data.aws_iam_policy_document.resource_policy[0].statement[0].sid == "Partner"
    error_message = "The policy should apply to the memory."
  }
}

# Values from resources in the same apply are unknown at plan time.
run "unknown_values" {
  command = plan

  module {
    source = "./tests/fixtures/unknown-values"
  }
}

################################################################################
# Validation
################################################################################

run "rejects_name_with_hyphen" {
  command = plan
  variables {
    name = "my-memory"
  }
  expect_failures = [var.name]
}

run "rejects_short_expiry" {
  command = plan
  variables {
    event_expiry_duration = 3
  }
  expect_failures = [var.event_expiry_duration]
}

run "rejects_unknown_key_type" {
  command = plan
  variables {
    indexed_keys = { a = "DATE" }
  }
  expect_failures = [var.indexed_keys]
}

run "rejects_unknown_stream_level" {
  command = plan
  variables {
    stream_delivery_resources = { kinesis = { data_stream_arn = "arn:aws:kinesis:us-east-1:123456789012:stream/s", level = "ALL" } }
  }
  expect_failures = [var.stream_delivery_resources]
}

run "rejects_unknown_strategy_type" {
  command = plan
  variables {
    strategies = { a = { type = "SUMMARY" } }
  }
  expect_failures = [var.strategies]
}

run "rejects_two_strategies_of_one_type" {
  command = plan
  variables {
    strategies = { a = { type = "SEMANTIC" }, b = { type = "SEMANTIC" } }
  }
  expect_failures = [var.strategies]
}

run "rejects_duplicate_strategy_names" {
  command = plan
  variables {
    strategies = { a = { type = "SEMANTIC", name = "x" }, b = { type = "EPISODIC", name = "x" } }
  }
  expect_failures = [var.strategies]
}

run "rejects_custom_without_configuration" {
  command = plan
  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/m"]
    strategies          = { a = { type = "CUSTOM" } }
  }
  expect_failures = [var.strategies]
}

run "rejects_configuration_on_built_in" {
  command = plan
  variables {
    strategies = { a = { type = "SEMANTIC", configuration = { type = "SEMANTIC_OVERRIDE", extraction = { append_to_prompt = "x", model_id = "m" } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_self_managed_without_destination" {
  command = plan
  variables {
    strategies = { a = { type = "CUSTOM", configuration = { type = "SELF_MANAGED" } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_self_managed_with_namespace" {
  command = plan
  variables {
    strategies = { a = { type = "CUSTOM", namespace_templates = ["/a/"], configuration = { type = "SELF_MANAGED", self_managed_configuration = { invocation_configuration = { payload_delivery_bucket_name = "b", topic_arn = "arn:aws:sns:us-east-1:123456789012:t" } } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_summary_extraction" {
  command = plan
  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/m"]
    strategies          = { a = { type = "CUSTOM", configuration = { type = "SUMMARY_OVERRIDE", extraction = { append_to_prompt = "x", model_id = "m" } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_episodic_override_without_reflection" {
  command = plan
  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/m"]
    strategies          = { a = { type = "CUSTOM", configuration = { type = "EPISODIC_OVERRIDE", extraction = { append_to_prompt = "x", model_id = "m" } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_two_namespace_templates" {
  command = plan
  variables {
    strategies = { a = { type = "SEMANTIC", namespace_templates = ["/a/", "/b/"] } }
  }
  expect_failures = [var.strategies]
}

run "rejects_reflection_on_semantic" {
  command = plan
  variables {
    strategies = { a = { type = "SEMANTIC", reflection_configuration = { namespace_templates = ["/a/"] } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_override_without_models" {
  command = plan
  variables {
    strategies = { a = { type = "CUSTOM", configuration = { type = "SEMANTIC_OVERRIDE", extraction = { append_to_prompt = "x", model_id = "m" } } } }
  }
  expect_failures = [var.iam_role_model_arns]
}

run "rejects_missing_role" {
  command = plan
  variables {
    create_iam_role           = false
    stream_delivery_resources = { kinesis = { data_stream_arn = "arn:aws:kinesis:us-east-1:123456789012:stream/s" } }
  }
  expect_failures = [var.iam_role_arn]
}

run "rejects_empty_resource_policy" {
  command = plan
  variables {
    create_resource_policy = true
  }
  expect_failures = [var.resource_policy_statements]
}

run "rejects_eleven_indexed_keys" {
  command = plan
  variables {
    indexed_keys = { for i in range(11) : "key${i}" => "STRING" }
  }
  expect_failures = [var.indexed_keys]
}

run "rejects_seven_strategies" {
  command = plan
  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/m"]
    strategies          = { for i in range(7) : "s${i}" => { type = "CUSTOM", configuration = { type = "SEMANTIC_OVERRIDE", extraction = { append_to_prompt = "x", model_id = "m" } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_unknown_override_type" {
  command = plan
  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/m"]
    strategies          = { a = { type = "CUSTOM", configuration = { type = "OTHER", extraction = { append_to_prompt = "x", model_id = "m" } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_self_managed_extraction" {
  command = plan
  variables {
    strategies = { a = { type = "CUSTOM", configuration = { type = "SELF_MANAGED", extraction = { append_to_prompt = "x", model_id = "m" }, self_managed_configuration = { invocation_configuration = { payload_delivery_bucket_name = "b", topic_arn = "arn:aws:sns:us-east-1:123456789012:t" } } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_reflection_on_semantic_override" {
  command = plan
  variables {
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/m"]
    strategies          = { a = { type = "CUSTOM", configuration = { type = "SEMANTIC_OVERRIDE", reflection = { append_to_prompt = "x", model_id = "m", namespace_templates = ["/a/"] } } } }
  }
  expect_failures = [var.strategies]
}

run "rejects_two_reflection_templates" {
  command = plan
  variables {
    strategies = { a = { type = "EPISODIC", reflection_configuration = { namespace_templates = ["/a/", "/b/"] } } }
  }
  expect_failures = [var.strategies]
}
