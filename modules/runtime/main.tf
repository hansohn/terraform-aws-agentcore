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
  dns_suffix = try(data.aws_partition.current[0].dns_suffix, "")
  account_id = try(data.aws_caller_identity.current[0].account_id, "")
  region     = try(data.aws_region.current[0].region, "")

  agentcore_arn = "arn:${local.partition}:bedrock-agentcore:${local.region}:${local.account_id}"

  # AWS names each log group after the runtime ID, which starts with the runtime name.
  log_group_prefix = "/aws/bedrock-agentcore/runtimes"
  log_group_arn    = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_prefix}/${var.name}-*"

  endpoints = { for k, v in var.endpoints : k => v if var.create }

  create_iam_role = var.create && var.create_iam_role

  # Parts of "<account>.dkr.ecr.<region>.<suffix>/<repository>[:tag|@digest]".
  image = var.container_configuration != null ? try(
    regex("^(?P<account>[0-9]{12})\\.dkr\\.ecr\\.(?P<region>[a-z0-9-]+)\\.[a-z0-9.]+/(?P<repository>[^:@]+)", var.container_configuration.container_uri),
    null
  ) : null

  mounts = concat(
    [for v in var.filesystem_configuration : {
      service          = "s3files"
      access_point_arn = v.s3_files_access_point.access_point_arn
      file_system_arn  = split("/access-point/", v.s3_files_access_point.access_point_arn)[0]
      read_only        = v.s3_files_access_point.read_only
    } if v.s3_files_access_point != null],
    [for v in var.filesystem_configuration : {
      service          = "elasticfilesystem"
      access_point_arn = v.efs_access_point.access_point_arn
      file_system_arn  = v.efs_access_point.file_system_arn
      read_only        = v.efs_access_point.read_only
    } if v.efs_access_point != null],
  )
}

################################################################################
# Agent Runtime
################################################################################

resource "aws_bedrockagentcore_agent_runtime" "this" {
  count = var.create ? 1 : 0

  region = var.region

  agent_runtime_name    = var.name
  description           = var.description
  role_arn              = local.create_iam_role ? aws_iam_role.this[0].arn : var.iam_role_arn
  environment_variables = var.environment_variables
  platform_version      = var.platform_version

  # The provider fails with "inconsistent result after apply" when only one of these is set
  # (hashicorp/terraform-provider-aws#45290), so the module always sends both.
  lifecycle_configuration = var.lifecycle_configuration != null ? [{
    idle_runtime_session_timeout = (
      var.lifecycle_configuration.idle_runtime_session_timeout != null
      ? var.lifecycle_configuration.idle_runtime_session_timeout
      : min(900, var.lifecycle_configuration.max_lifetime)
    )
    max_lifetime = var.lifecycle_configuration.max_lifetime
  }] : null

  agent_runtime_artifact {
    dynamic "container_configuration" {
      for_each = var.container_configuration != null ? [var.container_configuration] : []

      content {
        container_uri = container_configuration.value.container_uri
      }
    }

    dynamic "code_configuration" {
      for_each = var.code_configuration != null ? [var.code_configuration] : []

      content {
        entry_point = code_configuration.value.entry_point
        runtime     = code_configuration.value.runtime

        code {
          s3 {
            bucket     = code_configuration.value.s3.bucket
            prefix     = code_configuration.value.s3.prefix
            version_id = code_configuration.value.s3.version_id
          }
        }
      }
    }
  }

  network_configuration {
    network_mode = var.network_configuration.network_mode

    dynamic "network_mode_config" {
      for_each = var.network_configuration.network_mode_config != null ? [var.network_configuration.network_mode_config] : []

      content {
        security_groups = network_mode_config.value.security_groups
        subnets         = network_mode_config.value.subnets
      }
    }
  }

  dynamic "protocol_configuration" {
    for_each = var.protocol_configuration != null ? [var.protocol_configuration] : []

    content {
      server_protocol = protocol_configuration.value.server_protocol
    }
  }

  dynamic "request_header_configuration" {
    for_each = length(var.request_header_allowlist) > 0 ? [1] : []

    content {
      request_header_allowlist = var.request_header_allowlist
    }
  }

  dynamic "filesystem_configuration" {
    for_each = var.filesystem_configuration

    content {
      dynamic "session_storage" {
        for_each = filesystem_configuration.value.session_storage != null ? [filesystem_configuration.value.session_storage] : []

        content {
          mount_path = session_storage.value.mount_path
        }
      }

      dynamic "s3_files_access_point" {
        for_each = filesystem_configuration.value.s3_files_access_point != null ? [filesystem_configuration.value.s3_files_access_point] : []

        content {
          access_point_arn = s3_files_access_point.value.access_point_arn
          mount_path       = s3_files_access_point.value.mount_path
        }
      }

      dynamic "efs_access_point" {
        for_each = filesystem_configuration.value.efs_access_point != null ? [filesystem_configuration.value.efs_access_point] : []

        content {
          access_point_arn = efs_access_point.value.access_point_arn
          mount_path       = efs_access_point.value.mount_path
        }
      }
    }
  }

  dynamic "authorizer_configuration" {
    for_each = var.authorizer_configuration != null ? [var.authorizer_configuration.custom_jwt_authorizer] : []
    iterator = jwt

    content {
      custom_jwt_authorizer {
        discovery_url    = jwt.value.discovery_url
        allowed_audience = jwt.value.allowed_audience
        allowed_clients  = jwt.value.allowed_clients
        allowed_scopes   = jwt.value.allowed_scopes

        dynamic "allowed_workload_configuration" {
          for_each = jwt.value.allowed_workload_configuration != null ? [jwt.value.allowed_workload_configuration] : []

          content {
            workload_identities = allowed_workload_configuration.value.workload_identities

            dynamic "hosting_environment" {
              for_each = allowed_workload_configuration.value.hosting_environments

              content {
                arn = hosting_environment.value
              }
            }
          }
        }

        dynamic "custom_claim" {
          for_each = jwt.value.custom_claims

          content {
            inbound_token_claim_name       = custom_claim.value.inbound_token_claim_name
            inbound_token_claim_value_type = custom_claim.value.inbound_token_claim_value_type

            authorizing_claim_match_value {
              claim_match_operator = custom_claim.value.claim_match_operator

              claim_match_value {
                match_value_string      = custom_claim.value.match_value_string
                match_value_string_list = custom_claim.value.match_value_string_list
              }
            }
          }
        }

        dynamic "private_endpoint" {
          for_each = jwt.value.private_endpoint != null ? [jwt.value.private_endpoint] : []

          content {
            dynamic "managed_vpc_resource" {
              for_each = private_endpoint.value.managed_vpc_resource != null ? [private_endpoint.value.managed_vpc_resource] : []

              content {
                endpoint_ip_address_type = managed_vpc_resource.value.endpoint_ip_address_type
                routing_domain           = managed_vpc_resource.value.routing_domain
                security_group_ids       = managed_vpc_resource.value.security_group_ids
                subnet_ids               = managed_vpc_resource.value.subnet_ids
                tags                     = managed_vpc_resource.value.tags
                vpc_identifier           = managed_vpc_resource.value.vpc_identifier
              }
            }

            dynamic "self_managed_lattice_resource" {
              for_each = private_endpoint.value.self_managed_lattice_resource != null ? [private_endpoint.value.self_managed_lattice_resource] : []

              content {
                resource_configuration_identifier = self_managed_lattice_resource.value.resource_configuration_identifier
              }
            }
          }
        }

        dynamic "private_endpoint_overrides" {
          for_each = jwt.value.private_endpoint_overrides

          content {
            domain = private_endpoint_overrides.key

            private_endpoint {
              dynamic "managed_vpc_resource" {
                for_each = private_endpoint_overrides.value.managed_vpc_resource != null ? [private_endpoint_overrides.value.managed_vpc_resource] : []

                content {
                  endpoint_ip_address_type = managed_vpc_resource.value.endpoint_ip_address_type
                  routing_domain           = managed_vpc_resource.value.routing_domain
                  security_group_ids       = managed_vpc_resource.value.security_group_ids
                  subnet_ids               = managed_vpc_resource.value.subnet_ids
                  tags                     = managed_vpc_resource.value.tags
                  vpc_identifier           = managed_vpc_resource.value.vpc_identifier
                }
              }

              dynamic "self_managed_lattice_resource" {
                for_each = private_endpoint_overrides.value.self_managed_lattice_resource != null ? [private_endpoint_overrides.value.self_managed_lattice_resource] : []

                content {
                  resource_configuration_identifier = self_managed_lattice_resource.value.resource_configuration_identifier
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

  tags = var.tags

  # AWS pulls the image with this role at creation, so the policy must exist first.
  depends_on = [aws_iam_role_policy.this]
}

################################################################################
# Agent Runtime Endpoint
################################################################################

resource "aws_bedrockagentcore_agent_runtime_endpoint" "this" {
  for_each = local.endpoints

  region = var.region

  agent_runtime_id      = aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_id
  name                  = each.value.name != null ? each.value.name : each.key
  description           = each.value.description
  agent_runtime_version = each.value.agent_runtime_version

  tags = merge(var.tags, each.value.tags)
}

################################################################################
# Resource Policy
################################################################################

locals {
  # AWS allows a cross-account call only when the runtime and the endpoint both allow it.
  resource_policy_arns = var.create && var.create_resource_policy ? merge(
    { runtime = aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_arn },
    { for k, v in aws_bedrockagentcore_agent_runtime_endpoint.this : "endpoint/${k}" => v.agent_runtime_endpoint_arn },
  ) : {}
}

data "aws_iam_policy_document" "resource_policy" {
  for_each = local.resource_policy_arns

  dynamic "statement" {
    for_each = var.resource_policy_statements

    content {
      sid       = statement.value.sid != null ? statement.value.sid : statement.key
      actions   = statement.value.actions
      effect    = statement.value.effect
      resources = [each.value]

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
  for_each = local.resource_policy_arns

  region = var.region

  resource_arn = each.value
  policy       = data.aws_iam_policy_document.resource_policy[each.key].json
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
      values   = ["${local.agentcore_arn}:*"]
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

  # `PutResourcePolicy` lets AgentCore send the spans of the agent to its own log group.
  statement {
    sid       = "AgentCoreLogGroups"
    actions   = ["logs:CreateLogGroup", "logs:DescribeLogStreams", "logs:PutResourcePolicy"]
    resources = [local.log_group_arn]
  }

  statement {
    sid       = "AgentCoreLogStreams"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${local.log_group_arn}:log-stream:*"]
  }

  statement {
    sid       = "AgentCoreDescribeLogGroups"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*"]
  }

  # These actions do not support resource-level permissions.
  statement {
    sid = "AgentCoreTraces"
    actions = [
      "xray:GetSamplingRules",
      "xray:GetSamplingTargets",
      "xray:PutTelemetryRecords",
      "xray:PutTraceSegments",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "AgentCoreMetrics"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = ["bedrock-agentcore"]
    }
  }

  dynamic "statement" {
    for_each = var.container_configuration != null ? [1] : []

    content {
      sid       = "AgentCorePullImage"
      actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      resources = ["arn:${local.partition}:ecr:${local.image.region}:${local.image.account}:repository/${local.image.repository}"]
    }
  }

  dynamic "statement" {
    for_each = var.container_configuration != null ? [1] : []

    content {
      sid       = "AgentCoreRegistryToken"
      actions   = ["ecr:GetAuthorizationToken"]
      resources = ["*"]
    }
  }

  dynamic "statement" {
    for_each = length(var.iam_role_workload_access_token_actions) > 0 ? [1] : []

    content {
      sid     = "AgentCoreWorkloadAccessToken"
      actions = var.iam_role_workload_access_token_actions
      resources = [
        "${local.agentcore_arn}:workload-identity-directory/default",
        "${local.agentcore_arn}:workload-identity-directory/default/workload-identity/${var.name}-*",
      ]
    }
  }

  dynamic "statement" {
    for_each = length(var.iam_role_model_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreInvokeModels"
      actions   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
      resources = var.iam_role_model_arns
    }
  }

  # The mount statements have no `sid`, because each must be unique.
  dynamic "statement" {
    for_each = local.mounts

    content {
      actions   = concat(["${statement.value.service}:ClientMount"], statement.value.read_only ? [] : ["${statement.value.service}:ClientWrite"])
      resources = [statement.value.file_system_arn]

      condition {
        test     = "ArnEquals"
        variable = "${statement.value.service}:AccessPointArn"
        values   = [statement.value.access_point_arn]
      }
    }
  }

  # AgentCore checks the access point when it creates the runtime.
  dynamic "statement" {
    for_each = local.mounts

    content {
      actions   = [statement.value.service == "s3files" ? "s3files:GetAccessPoint" : "elasticfilesystem:DescribeAccessPoints"]
      resources = [statement.value.file_system_arn, statement.value.access_point_arn]
    }
  }

  # A runtime outside your VPC mounts the file system through a regional endpoint.
  dynamic "statement" {
    for_each = var.network_configuration.network_mode == "PUBLIC" ? local.mounts : []

    content {
      actions = concat(
        ["${statement.value.service}:CreateMountSession", "${statement.value.service}-endpoint:ClientMount"],
        statement.value.read_only ? [] : ["${statement.value.service}-endpoint:ClientWrite"],
      )
      resources = [statement.value.file_system_arn, statement.value.access_point_arn]
    }
  }
}

resource "aws_iam_role_policy" "this" {
  count = local.create_iam_role ? 1 : 0

  name   = "agent-runtime"
  role   = aws_iam_role.this[0].id
  policy = data.aws_iam_policy_document.this[0].json
}
