data "aws_partition" "current" {
  count = var.create ? 1 : 0
}

data "aws_caller_identity" "current" {
  count = var.create ? 1 : 0
}

data "aws_region" "current" {
  count = var.create ? 1 : 0

  region = var.region
}

locals {
  partition  = try(data.aws_partition.current[0].partition, "")
  account_id = try(data.aws_caller_identity.current[0].account_id, "")
  region     = try(data.aws_region.current[0].region, "")

  strategies = { for k, v in var.strategies : k => v if var.create }

  # A summary belongs to one session. Other records are useful in all sessions of an actor.
  actor_namespace   = "/strategy/{memoryStrategyId}/actor/{actorId}/"
  session_namespace = "${local.actor_namespace}session/{sessionId}/"

  namespace_templates = {
    for k, v in local.strategies : k => (
      v.namespace_templates != null ? v.namespace_templates :
      try(v.configuration.type, "") == "SELF_MANAGED" ? null :
      toset([v.type == "SUMMARIZATION" || try(v.configuration.type, "") == "SUMMARY_OVERRIDE" ? local.session_namespace : local.actor_namespace])
    )
  }

  self_managed = [
    for v in values(local.strategies) : v.configuration.self_managed_configuration.invocation_configuration
    if try(v.configuration.type, "") == "SELF_MANAGED"
  ]

  # Built-in strategies run in an account that AWS owns, so they need no role.
  needs_iam_role  = var.stream_delivery_resources != null || anytrue([for v in values(local.strategies) : v.type == "CUSTOM"])
  create_iam_role = var.create && var.create_iam_role && local.needs_iam_role
}

################################################################################
# Memory
################################################################################

resource "aws_bedrockagentcore_memory" "this" {
  count = var.create ? 1 : 0

  region = var.region

  name                      = var.name
  description               = var.description
  event_expiry_duration     = var.event_expiry_duration
  encryption_key_arn        = var.encryption_key_arn
  memory_execution_role_arn = local.create_iam_role ? aws_iam_role.this[0].arn : var.iam_role_arn

  dynamic "indexed_key" {
    for_each = var.indexed_keys

    content {
      key  = indexed_key.key
      type = indexed_key.value
    }
  }

  dynamic "stream_delivery_resources" {
    for_each = var.stream_delivery_resources != null ? [var.stream_delivery_resources] : []

    content {
      resource {
        kinesis {
          data_stream_arn = stream_delivery_resources.value.kinesis.data_stream_arn

          content_configuration {
            type  = "MEMORY_RECORDS"
            level = stream_delivery_resources.value.kinesis.level
          }
        }
      }
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  tags = var.tags

  # AgentCore checks the permissions of the role when it creates the memory.
  depends_on = [aws_iam_role_policy.this]
}

################################################################################
# Memory Strategy
################################################################################

resource "aws_bedrockagentcore_memory_strategy" "this" {
  for_each = local.strategies

  region = var.region

  memory_id           = aws_bedrockagentcore_memory.this[0].id
  name                = each.value.name != null ? each.value.name : each.key
  description         = each.value.description
  type                = each.value.type
  namespace_templates = local.namespace_templates[each.key]

  dynamic "configuration" {
    for_each = each.value.configuration != null ? [each.value.configuration] : []

    content {
      type = configuration.value.type

      dynamic "consolidation" {
        for_each = configuration.value.consolidation != null ? [configuration.value.consolidation] : []

        content {
          append_to_prompt = consolidation.value.append_to_prompt
          model_id         = consolidation.value.model_id
        }
      }

      dynamic "extraction" {
        for_each = configuration.value.extraction != null ? [configuration.value.extraction] : []

        content {
          append_to_prompt = extraction.value.append_to_prompt
          model_id         = extraction.value.model_id
        }
      }

      dynamic "reflection" {
        for_each = configuration.value.reflection != null ? [configuration.value.reflection] : []

        content {
          append_to_prompt    = reflection.value.append_to_prompt
          model_id            = reflection.value.model_id
          namespace_templates = reflection.value.namespace_templates
        }
      }

      dynamic "self_managed_configuration" {
        for_each = configuration.value.self_managed_configuration != null ? [configuration.value.self_managed_configuration] : []

        content {
          historical_context_window_size = self_managed_configuration.value.historical_context_window_size

          invocation_configuration {
            payload_delivery_bucket_name = self_managed_configuration.value.invocation_configuration.payload_delivery_bucket_name
            topic_arn                    = self_managed_configuration.value.invocation_configuration.topic_arn
          }

          dynamic "trigger_conditions" {
            for_each = self_managed_configuration.value.trigger_conditions != null ? [self_managed_configuration.value.trigger_conditions] : []

            content {
              dynamic "message_based_trigger" {
                for_each = trigger_conditions.value.message_count != null ? [1] : []

                content {
                  message_count = trigger_conditions.value.message_count
                }
              }

              dynamic "time_based_trigger" {
                for_each = trigger_conditions.value.idle_session_timeout != null ? [1] : []

                content {
                  idle_session_timeout = trigger_conditions.value.idle_session_timeout
                }
              }

              dynamic "token_based_trigger" {
                for_each = trigger_conditions.value.token_count != null ? [1] : []

                content {
                  token_count = trigger_conditions.value.token_count
                }
              }
            }
          }
        }
      }
    }
  }

  # Reflections can combine the data of several actors, so set their namespace explicitly.
  dynamic "reflection_configuration" {
    for_each = each.value.type == "EPISODIC" ? [1] : []

    content {
      namespace_templates = each.value.reflection_configuration != null ? each.value.reflection_configuration.namespace_templates : local.namespace_templates[each.key]
    }
  }

  dynamic "memory_record_schema" {
    for_each = length(each.value.metadata_schema) > 0 ? [each.value.metadata_schema] : []

    content {
      dynamic "metadata_schema" {
        for_each = memory_record_schema.value

        content {
          key             = metadata_schema.value.key
          type            = metadata_schema.value.type
          extraction_type = metadata_schema.value.extraction_type

          dynamic "extraction_config" {
            for_each = metadata_schema.value.llm_extraction_config != null ? [metadata_schema.value.llm_extraction_config] : []

            content {
              llm_extraction_config {
                definition                 = extraction_config.value.definition
                llm_extraction_instruction = extraction_config.value.llm_extraction_instruction

                dynamic "validation" {
                  for_each = extraction_config.value.validation != null ? [extraction_config.value.validation] : []

                  content {
                    dynamic "number_validation" {
                      for_each = validation.value.number_validation != null ? [validation.value.number_validation] : []

                      content {
                        min_value = number_validation.value.min_value
                        max_value = number_validation.value.max_value
                      }
                    }

                    dynamic "string_list_validation" {
                      for_each = validation.value.string_list_validation != null ? [validation.value.string_list_validation] : []

                      content {
                        allowed_values = string_list_validation.value.allowed_values
                        max_items      = string_list_validation.value.max_items
                      }
                    }

                    dynamic "string_validation" {
                      for_each = validation.value.string_validation != null ? [validation.value.string_validation] : []

                      content {
                        allowed_values = string_validation.value.allowed_values
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }
}

################################################################################
# Resource Policy
################################################################################

data "aws_iam_policy_document" "resource_policy" {
  count = var.create && var.create_resource_policy ? 1 : 0

  dynamic "statement" {
    for_each = var.resource_policy_statements

    content {
      sid       = statement.value.sid != null ? statement.value.sid : statement.key
      actions   = statement.value.actions
      effect    = statement.value.effect
      resources = [aws_bedrockagentcore_memory.this[0].arn]

      dynamic "principals" {
        for_each = statement.value.principals

        content {
          type        = principals.value.type
          identifiers = principals.value.identifiers
        }
      }

      dynamic "condition" {
        for_each = statement.value.condition

        content {
          test     = condition.value.test
          variable = condition.value.variable
          values   = condition.value.values
        }
      }
    }
  }
}

resource "aws_bedrockagentcore_resource_policy" "this" {
  count = var.create && var.create_resource_policy ? 1 : 0

  region = var.region

  resource_arn = aws_bedrockagentcore_memory.this[0].arn
  policy       = data.aws_iam_policy_document.resource_policy[0].json
}

################################################################################
# IAM Role
################################################################################

data "aws_iam_policy_document" "assume_role" {
  count = local.create_iam_role ? 1 : 0

  statement {
    sid     = "AgentCoreAssumeRole"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["bedrock-agentcore.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${local.partition}:bedrock-agentcore:${local.region}:${local.account_id}:memory/*"]
    }
  }
}

resource "aws_iam_role" "this" {
  count = local.create_iam_role ? 1 : 0

  name        = var.iam_role_use_name_prefix ? null : var.iam_role_name
  name_prefix = var.iam_role_use_name_prefix ? "${var.iam_role_name}-" : null
  path        = var.iam_role_path
  description = var.iam_role_description

  assume_role_policy    = data.aws_iam_policy_document.assume_role[0].json
  permissions_boundary  = var.iam_role_permissions_boundary
  force_detach_policies = true

  tags = merge(var.tags, var.iam_role_tags)
}

data "aws_iam_policy_document" "this" {
  count = local.create_iam_role ? 1 : 0

  # A statement below replaces a source statement that has the same `sid`, so each `sid`
  # starts with `AgentCore`.
  source_policy_documents = var.source_iam_role_policy_documents

  dynamic "statement" {
    for_each = length(var.iam_role_model_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreInvokeModels"
      actions   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
      resources = var.iam_role_model_arns
    }
  }

  dynamic "statement" {
    for_each = var.stream_delivery_resources != null ? [var.stream_delivery_resources.kinesis.data_stream_arn] : []

    content {
      sid       = "AgentCoreStreamRecords"
      actions   = ["kinesis:DescribeStream", "kinesis:PutRecords"]
      resources = [statement.value]
    }
  }

  dynamic "statement" {
    for_each = length(local.self_managed) > 0 ? [1] : []

    content {
      sid     = "AgentCoreDeliverPayloads"
      actions = ["s3:GetBucketLocation", "s3:PutObject"]
      resources = flatten([
        for v in local.self_managed : [
          "arn:${local.partition}:s3:::${v.payload_delivery_bucket_name}",
          "arn:${local.partition}:s3:::${v.payload_delivery_bucket_name}/*",
        ]
      ])
    }
  }

  dynamic "statement" {
    for_each = length(local.self_managed) > 0 ? [1] : []

    content {
      sid       = "AgentCoreNotify"
      actions   = ["sns:GetTopicAttributes", "sns:Publish"]
      resources = [for v in local.self_managed : v.topic_arn]
    }
  }

  dynamic "statement" {
    for_each = length(var.iam_role_kms_key_arns) > 0 ? [1] : []

    content {
      sid = "AgentCoreUseKeys"
      # A stream needs only `GenerateDataKey`.
      actions   = concat(["kms:GenerateDataKey"], length(local.self_managed) > 0 ? ["kms:Decrypt"] : [])
      resources = var.iam_role_kms_key_arns
    }
  }
}

resource "aws_iam_role_policy" "this" {
  count = local.create_iam_role ? 1 : 0

  name   = "memory"
  role   = aws_iam_role.this[0].id
  policy = data.aws_iam_policy_document.this[0].json
}
