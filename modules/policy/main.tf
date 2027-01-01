locals {
  create_policy_engine = var.create && var.create_policy_engine

  policy_engine_id = local.create_policy_engine ? try(aws_bedrockagentcore_policy_engine.this[0].policy_engine_id, null) : var.policy_engine_id
}

################################################################################
# Policy Engine
################################################################################

resource "aws_bedrockagentcore_policy_engine" "this" {
  count = local.create_policy_engine ? 1 : 0

  region = var.region

  name               = var.name
  description        = var.description
  encryption_key_arn = var.encryption_key_arn

  tags = var.tags

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  # AWS does not delete an engine that a gateway uses. The gateway must change to the new engine first.
  lifecycle {
    create_before_destroy = true
  }
}

################################################################################
# Policy
################################################################################

resource "aws_bedrockagentcore_policy" "this" {
  for_each = { for k, v in var.policies : k => v if var.create }

  region = var.region

  policy_engine_id = local.policy_engine_id
  name             = each.value.name != null ? each.value.name : each.key
  description      = each.value.description
  validation_mode  = each.value.validation_mode

  definition {
    cedar {
      statement = each.value.definition.cedar.statement
    }
  }

  dynamic "timeouts" {
    for_each = each.value.timeouts != null ? [each.value.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }
}
