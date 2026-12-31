variable "create" {
  description = "Determines whether resources will be created (affects all resources)"
  type        = bool
  default     = true
}

variable "region" {
  description = "Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration"
  type        = string
  default     = null
}

variable "tags" {
  description = "A map of tags to add to all resources"
  type        = map(string)
  default     = {}
}

################################################################################
# Agent Runtime
################################################################################

variable "name" {
  description = "Name of the agent runtime. Use letters, numbers and underscores only. Changing this forces a new runtime"
  type        = string
  default     = ""

  validation {
    condition     = !var.create || can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", var.name))
    error_message = "`name` is required when `create` is `true`. It must start with a letter, contain only letters, numbers and underscores, and have at most 48 characters."
  }
}

variable "description" {
  description = "Description of the agent runtime"
  type        = string
  default     = null
}

variable "container_configuration" {
  description = "Container image that runs the agent. `container_uri` is an image in a private Amazon ECR repository. Set this or `code_configuration`"
  type = object({
    container_uri = string
  })
  default = null

  validation {
    condition     = !var.create || (var.container_configuration != null) != (var.code_configuration != null)
    error_message = "Set exactly one of `container_configuration` and `code_configuration`."
  }

  validation {
    condition     = var.container_configuration == null || can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.[a-z0-9.]+/[^:@]+([:@].+)?$", var.container_configuration.container_uri))
    error_message = "`container_uri` must be an image in a private Amazon ECR repository, such as `123456789012.dkr.ecr.us-east-1.amazonaws.com/agent:v1`."
  }
}

variable "code_configuration" {
  description = "Code in a ZIP file in Amazon S3 that runs the agent. `prefix` is the key of the ZIP file. Set `version_id` so that Terraform deploys each new upload. Set this or `container_configuration`"
  type = object({
    entry_point = list(string)
    runtime     = string
    s3 = object({
      bucket     = string
      prefix     = string
      version_id = optional(string)
    })
  })
  default = null
}

variable "environment_variables" {
  description = "Environment variables for the agent. Do not put secrets here, because they are readable in the runtime configuration and in the Terraform state"
  type        = map(string)
  default     = null
}

variable "platform_version" {
  description = "Platform version that starts the agent, `V1` or `V2`. When this is not set, AWS selects the version for a new runtime, and an existing runtime keeps its version"
  type        = string
  default     = null

  validation {
    condition     = var.platform_version == null || contains(["V1", "V2"], coalesce(var.platform_version, "V1"))
    error_message = "`platform_version` must be `V1` or `V2`."
  }
}

variable "network_configuration" {
  description = "Network of the agent. `PUBLIC` gives the agent internet access. `VPC` connects it to your subnets and requires `network_mode_config`"
  type = object({
    network_mode = optional(string, "PUBLIC")
    network_mode_config = optional(object({
      security_groups = set(string)
      subnets         = set(string)
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["PUBLIC", "VPC"], var.network_configuration.network_mode)
    error_message = "`network_mode` must be `PUBLIC` or `VPC`."
  }

  validation {
    condition     = (var.network_configuration.network_mode == "VPC") == (var.network_configuration.network_mode_config != null)
    error_message = "`network_mode_config` is required when `network_mode` is `VPC`, and does not apply when it is `PUBLIC`."
  }
}

variable "protocol_configuration" {
  description = "Protocol that the agent serves: `HTTP`, `MCP`, `A2A` or `AGUI`"
  type = object({
    server_protocol = string
  })
  default = null
}

variable "lifecycle_configuration" {
  description = "Session limits in seconds. `idle_runtime_session_timeout` defaults to 900, or to `max_lifetime` if that is lower. `max_lifetime` defaults to 28800. After you set this, removing it keeps the last values"
  type = object({
    idle_runtime_session_timeout = optional(number)
    max_lifetime                 = optional(number, 28800)
  })
  default = null

  validation {
    condition = var.lifecycle_configuration == null || alltrue([
      for v in [try(var.lifecycle_configuration.idle_runtime_session_timeout, null), try(var.lifecycle_configuration.max_lifetime, null)] :
      v == null ? true : v >= 60 && v <= 28800
    ])
    error_message = "`idle_runtime_session_timeout` and `max_lifetime` must be from 60 to 28800 seconds."
  }

  validation {
    condition = (
      try(var.lifecycle_configuration.idle_runtime_session_timeout, null) == null ? true :
      var.lifecycle_configuration.idle_runtime_session_timeout <= var.lifecycle_configuration.max_lifetime
    )
    error_message = "`idle_runtime_session_timeout` must not be more than `max_lifetime`."
  }
}

variable "request_header_allowlist" {
  description = "HTTP request headers that are passed to the agent, at most 20. `Authorization` requires `authorizer_configuration`"
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.request_header_allowlist) <= 20
    error_message = "`request_header_allowlist` can have at most 20 headers."
  }

  validation {
    condition     = !contains([for v in var.request_header_allowlist : lower(v)], "authorization") || var.authorizer_configuration != null
    error_message = "The `Authorization` header requires `authorizer_configuration`."
  }
}

variable "filesystem_configuration" {
  description = "File systems to mount, at most 5. Each entry sets exactly one of `session_storage`, `s3_files_access_point` and `efs_access_point`. Each `mount_path` is one directory below `/mnt`. `file_system_arn` and `read_only` only set the permissions of the IAM role"
  type = list(object({
    session_storage = optional(object({
      mount_path = string
    }))
    s3_files_access_point = optional(object({
      access_point_arn = string
      mount_path       = string
      read_only        = optional(bool, false)
    }))
    efs_access_point = optional(object({
      access_point_arn = string
      file_system_arn  = string
      mount_path       = string
      read_only        = optional(bool, false)
    }))
  }))
  default  = []
  nullable = false

  validation {
    condition     = length(var.filesystem_configuration) <= 5
    error_message = "`filesystem_configuration` can have at most 5 entries."
  }

  validation {
    condition = alltrue([
      for v in var.filesystem_configuration :
      length([for s in [v.session_storage != null, v.s3_files_access_point != null, v.efs_access_point != null] : s if s]) == 1
    ])
    error_message = "Each `filesystem_configuration` entry must set exactly one of `session_storage`, `s3_files_access_point` and `efs_access_point`."
  }

  validation {
    condition = (
      var.network_configuration.network_mode == "VPC" || try(var.platform_version != "V1", true) ||
      alltrue([for v in var.filesystem_configuration : v.s3_files_access_point == null && v.efs_access_point == null])
    )
    error_message = "An access point needs `platform_version` `V2` when `network_mode` is `PUBLIC`."
  }
}

variable "authorizer_configuration" {
  description = "JWT authorization for callers. When this is not set, callers use IAM (SigV4). Tokens must match every rule that you set"
  type = object({
    custom_jwt_authorizer = object({
      discovery_url    = string
      allowed_audience = optional(set(string))
      allowed_clients  = optional(set(string))
      allowed_scopes   = optional(set(string))
      allowed_workload_configuration = optional(object({
        hosting_environments = optional(list(string), [])
        workload_identities  = optional(list(string))
      }))
      custom_claims = optional(list(object({
        inbound_token_claim_name       = string
        inbound_token_claim_value_type = string
        claim_match_operator           = string
        match_value_string             = optional(string)
        match_value_string_list        = optional(set(string))
      })), [])
      private_endpoint = optional(object({
        managed_vpc_resource = optional(object({
          endpoint_ip_address_type = optional(string, "IPV4")
          routing_domain           = optional(string)
          security_group_ids       = optional(set(string))
          subnet_ids               = set(string)
          tags                     = optional(map(string))
          vpc_identifier           = string
        }))
        self_managed_lattice_resource = optional(object({
          resource_configuration_identifier = string
        }))
      }))
      private_endpoint_overrides = optional(map(object({
        managed_vpc_resource = optional(object({
          endpoint_ip_address_type = optional(string, "IPV4")
          routing_domain           = optional(string)
          security_group_ids       = optional(set(string))
          subnet_ids               = set(string)
          tags                     = optional(map(string))
          vpc_identifier           = string
        }))
        self_managed_lattice_resource = optional(object({
          resource_configuration_identifier = string
        }))
      })), {})
    })
  })
  default = null

  validation {
    condition = var.authorizer_configuration == null || anytrue([
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_audience, []), [])) > 0,
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_clients, []), [])) > 0,
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_scopes, []), [])) > 0,
      length(try(var.authorizer_configuration.custom_jwt_authorizer.custom_claims, [])) > 0,
    ])
    error_message = "`custom_jwt_authorizer` must set at least one of `allowed_audience`, `allowed_clients`, `allowed_scopes` and `custom_claims`. Otherwise any token from the identity provider could be accepted."
  }
}

variable "timeouts" {
  description = "Create, update and delete timeouts of the agent runtime"
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

################################################################################
# Agent Runtime Endpoint
################################################################################

variable "endpoints" {
  description = "A map of endpoints to create. The key is the default `name`. Set `agent_runtime_version` to choose the version that the endpoint serves. AWS also creates a `DEFAULT` endpoint, which always serves the latest version"
  type = map(object({
    name                  = optional(string)
    description           = optional(string)
    agent_runtime_version = optional(string)
    tags                  = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.endpoints : can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", v.name != null ? v.name : k))])
    error_message = "Each endpoint name must start with a letter, contain only letters, numbers and underscores, and have at most 48 characters."
  }

  validation {
    condition     = !contains([for k, v in var.endpoints : upper(v.name != null ? v.name : k)], "DEFAULT")
    error_message = "AWS creates and manages the `DEFAULT` endpoint. Use a different name."
  }

  validation {
    condition     = length(distinct([for k, v in var.endpoints : v.name != null ? v.name : k])) == length(var.endpoints)
    error_message = "Each endpoint must have a different name."
  }
}

################################################################################
# Resource Policy
################################################################################

variable "create_resource_policy" {
  description = "Determines whether a resource-based policy is attached to the agent runtime and to each endpoint in `endpoints`. Cross-account callers need an endpoint in `endpoints`"
  type        = bool
  default     = false
}

variable "resource_policy_statements" {
  description = "A map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the resource policies. The key is the default `sid`, so use only letters and numbers. The resource is always the runtime or endpoint that the policy is attached to. Include the callers in your own account. With `authorizer_configuration`, the principal must be `*`"
  type = map(object({
    sid     = optional(string)
    actions = optional(list(string), ["bedrock-agentcore:InvokeAgentRuntime"])
    effect  = optional(string, "Allow")
    principals = list(object({
      type        = string
      identifiers = list(string)
    }))
    condition = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = !var.create || !var.create_resource_policy || length(var.resource_policy_statements) > 0
    error_message = "`create_resource_policy` requires at least one entry in `resource_policy_statements`."
  }
}

################################################################################
# IAM Role
################################################################################

variable "create_iam_role" {
  description = "Determines whether the IAM role that the agent runs with is created"
  type        = bool
  default     = true
}

variable "iam_role_arn" {
  description = "ARN of an existing IAM role for the agent. Required when `create_iam_role` is `false`"
  type        = string
  default     = null

  validation {
    condition     = !var.create || var.create_iam_role || var.iam_role_arn != null
    error_message = "`iam_role_arn` is required when `create_iam_role` is `false`."
  }
}

variable "iam_role_name" {
  description = "Name to use on the IAM role"
  type        = string
  default     = "agentcore-runtime"
}

variable "iam_role_use_name_prefix" {
  description = "Determines whether the IAM role name (`iam_role_name`) is used as a prefix"
  type        = bool
  default     = true
}

variable "iam_role_path" {
  description = "Path of the IAM role"
  type        = string
  default     = null
}

variable "iam_role_description" {
  description = "Description of the IAM role"
  type        = string
  default     = "Allows an Amazon Bedrock AgentCore runtime to run an agent"
}

variable "iam_role_permissions_boundary" {
  description = "ARN of the policy that is used to set the permissions boundary for the IAM role"
  type        = string
  default     = null
}

variable "iam_role_tags" {
  description = "A map of additional tags to add to the IAM role"
  type        = map(string)
  default     = {}
}

variable "iam_role_model_arns" {
  description = "ARNs of the Bedrock models and inference profiles that the agent can invoke. For an inference profile, also add the foundation model ARN of each Region that it routes to"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "iam_role_workload_access_token_actions" {
  description = "Actions that let agent code request workload access tokens for its own identity. `GetWorkloadAccessTokenForUserId` is left out, because AWS cannot verify the user ID that the caller sends"
  type        = list(string)
  default = [
    "bedrock-agentcore:GetWorkloadAccessToken",
    "bedrock-agentcore:GetWorkloadAccessTokenForJWT",
  ]
  nullable = false
}

variable "source_iam_role_policy_documents" {
  description = "List of IAM policy documents merged into the IAM role policy. Use it for everything else that the agent calls, such as a gateway, a memory or a table. Each `sid` must be unique and must not start with `AgentCore`"
  type        = list(string)
  default     = []
}
