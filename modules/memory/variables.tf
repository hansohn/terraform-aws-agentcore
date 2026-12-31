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
# Memory
################################################################################

variable "name" {
  description = "Name of the memory. Changing it replaces the memory and deletes its contents"
  type        = string
  default     = ""

  validation {
    condition     = !var.create || can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", var.name))
    error_message = "`name` must start with a letter, contain only letters, numbers and underscores, and have at most 48 characters."
  }
}

variable "description" {
  description = "Description of the memory"
  type        = string
  default     = null
}

variable "event_expiry_duration" {
  description = "Number of days to keep the events of short-term memory, from 7 to 365"
  type        = number
  default     = 90
  nullable    = false

  validation {
    condition     = var.event_expiry_duration >= 7 && var.event_expiry_duration <= 365
    error_message = "`event_expiry_duration` must be from 7 to 365 days."
  }
}

variable "encryption_key_arn" {
  description = "ARN of the KMS key that encrypts the memory. AWS uses its own key by default. Changing it replaces the memory and deletes its contents"
  type        = string
  default     = null
}

variable "indexed_keys" {
  description = "A map of metadata keys that you can filter memory records by, at most 10. The value is the type: `STRING`, `STRINGLIST` or `NUMBER`. You can add a key later, but changing or removing one replaces the memory and deletes its contents"
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.indexed_keys) <= 10
    error_message = "`indexed_keys` can have at most 10 keys."
  }

  validation {
    condition     = alltrue([for v in values(var.indexed_keys) : contains(["STRING", "STRINGLIST", "NUMBER"], v)])
    error_message = "Each type in `indexed_keys` must be `STRING`, `STRINGLIST` or `NUMBER`."
  }
}

variable "stream_delivery_resources" {
  description = "Kinesis data stream that gets an event when a long-term memory record changes. `level` is `METADATA_ONLY` or `FULL_CONTENT`. If you remove this input, AWS can continue to send records. See the module README"
  type = object({
    kinesis = object({
      data_stream_arn = string
      level           = optional(string, "METADATA_ONLY")
    })
  })
  default = null

  validation {
    condition     = contains(["METADATA_ONLY", "FULL_CONTENT"], try(var.stream_delivery_resources.kinesis.level, "METADATA_ONLY"))
    error_message = "`level` must be `METADATA_ONLY` or `FULL_CONTENT`."
  }
}

variable "timeouts" {
  description = "Create, update and delete timeouts of the memory and its strategies"
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

################################################################################
# Memory Strategy
################################################################################

variable "strategies" {
  description = "A map of strategies that turn events into long-term memory. The key is the default `name`. `type` is `SEMANTIC`, `SUMMARIZATION`, `USER_PREFERENCE`, `EPISODIC` or `CUSTOM`, with at most one of each built-in type. By default, a `SUMMARIZATION` strategy stores records for each session, and the other types for each actor. The reflections of an `EPISODIC` strategy use its `namespace_templates` by default. To rename a key, use a `moved` block"
  type = map(object({
    name                = optional(string)
    description         = optional(string)
    type                = string
    namespace_templates = optional(set(string))

    configuration = optional(object({
      type = string
      consolidation = optional(object({
        append_to_prompt = string
        model_id         = string
      }))
      extraction = optional(object({
        append_to_prompt = string
        model_id         = string
      }))
      reflection = optional(object({
        append_to_prompt    = string
        model_id            = string
        namespace_templates = set(string)
      }))
      self_managed_configuration = optional(object({
        historical_context_window_size = optional(number)
        invocation_configuration = object({
          payload_delivery_bucket_name = string
          topic_arn                    = string
        })
        trigger_conditions = optional(object({
          message_count        = optional(number)
          idle_session_timeout = optional(number)
          token_count          = optional(number)
        }))
      }))
    }))

    reflection_configuration = optional(object({
      namespace_templates = set(string)
    }))

    metadata_schema = optional(list(object({
      key             = string
      type            = optional(string)
      extraction_type = optional(string)
      llm_extraction_config = optional(object({
        definition                 = string
        llm_extraction_instruction = optional(string)
        validation = optional(object({
          number_validation = optional(object({
            min_value = optional(number)
            max_value = optional(number)
          }))
          string_list_validation = optional(object({
            allowed_values = optional(list(string))
            max_items      = optional(number)
          }))
          string_validation = optional(object({
            allowed_values = list(string)
          }))
        }))
      }))
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.strategies : can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", v.name != null ? v.name : k))])
    error_message = "Each strategy name must start with a letter, contain only letters, numbers and underscores, and have at most 48 characters."
  }

  validation {
    condition     = length(var.strategies) <= 6
    error_message = "A memory can have at most 6 strategies."
  }

  validation {
    condition     = length(distinct([for k, v in var.strategies : v.name != null ? v.name : k])) == length(var.strategies)
    error_message = "Each strategy must have a different name."
  }

  validation {
    condition     = alltrue([for v in values(var.strategies) : contains(["SEMANTIC", "SUMMARIZATION", "USER_PREFERENCE", "EPISODIC", "CUSTOM"], v.type)])
    error_message = "The `type` of each strategy must be `SEMANTIC`, `SUMMARIZATION`, `USER_PREFERENCE`, `EPISODIC` or `CUSTOM`."
  }

  validation {
    condition = (
      length(distinct([for v in values(var.strategies) : v.type if v.type != "CUSTOM"])) ==
      length([for v in values(var.strategies) : v.type if v.type != "CUSTOM"])
    )
    error_message = "A memory can have only one strategy of each built-in type."
  }

  validation {
    condition     = alltrue([for v in values(var.strategies) : (v.type == "CUSTOM") == (v.configuration != null)])
    error_message = "`configuration` is required for a `CUSTOM` strategy, and is not valid for other types."
  }

  validation {
    condition = alltrue([
      for v in values(var.strategies) : v.configuration == null ? true :
      contains(["SEMANTIC_OVERRIDE", "SUMMARY_OVERRIDE", "USER_PREFERENCE_OVERRIDE", "EPISODIC_OVERRIDE", "SELF_MANAGED"], v.configuration.type)
    ])
    error_message = "`configuration.type` must be `SEMANTIC_OVERRIDE`, `SUMMARY_OVERRIDE`, `USER_PREFERENCE_OVERRIDE`, `EPISODIC_OVERRIDE` or `SELF_MANAGED`."
  }

  validation {
    condition = alltrue([
      for v in values(var.strategies) : v.configuration == null ? true :
      (v.configuration.type == "SELF_MANAGED") == (v.configuration.self_managed_configuration != null)
    ])
    error_message = "`self_managed_configuration` is required for the `SELF_MANAGED` type, and is not valid for other types."
  }

  validation {
    condition = alltrue([
      for v in values(var.strategies) : v.configuration == null ? true :
      (v.configuration.type == "EPISODIC_OVERRIDE") == (v.configuration.reflection != null)
    ])
    error_message = "`reflection` is required for the `EPISODIC_OVERRIDE` type, and is not valid for other types."
  }

  validation {
    condition = alltrue([
      for v in values(var.strategies) : v.configuration == null ? true :
      v.configuration.type == "SELF_MANAGED" ? v.configuration.extraction == null && v.configuration.consolidation == null :
      v.configuration.type == "SUMMARY_OVERRIDE" ? v.configuration.extraction == null : true
    ])
    error_message = "`SUMMARY_OVERRIDE` does not support `extraction`, and `SELF_MANAGED` does not support `extraction` or `consolidation`."
  }

  validation {
    condition = alltrue([
      for v in values(var.strategies) : v.namespace_templates == null ? true :
      length(v.namespace_templates) == 1 && try(v.configuration.type, "") != "SELF_MANAGED"
    ])
    error_message = "`namespace_templates` must have exactly one template, and is not valid for the `SELF_MANAGED` type."
  }

  validation {
    condition = alltrue([
      for v in values(var.strategies) :
      length(try(v.reflection_configuration.namespace_templates, ["default"])) == 1 && length(try(v.configuration.reflection.namespace_templates, ["default"])) == 1
    ])
    error_message = "The `namespace_templates` of reflections must have exactly one template."
  }

  validation {
    condition     = alltrue([for v in values(var.strategies) : v.reflection_configuration == null || v.type == "EPISODIC"])
    error_message = "`reflection_configuration` is valid only for an `EPISODIC` strategy."
  }
}

################################################################################
# Resource Policy
################################################################################

variable "create_resource_policy" {
  description = "Determines whether a resource-based policy is attached to the memory"
  type        = bool
  default     = false
}

variable "resource_policy_statements" {
  description = "A map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the resource policy. The key is the default `sid`, so use only letters and numbers. The resource is always the memory"
  type = map(object({
    sid     = optional(string)
    actions = list(string)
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
  description = "Determines whether the IAM role that the memory uses is created. The module creates it only if a `CUSTOM` strategy or `stream_delivery_resources` needs it"
  type        = bool
  default     = true
}

variable "iam_role_arn" {
  description = "ARN of an existing IAM role for the memory. Required when `create_iam_role` is `false` and a `CUSTOM` strategy or `stream_delivery_resources` is set"
  type        = string
  default     = null

  validation {
    condition = (
      !var.create || var.create_iam_role || var.iam_role_arn != null ? true :
      var.stream_delivery_resources == null && alltrue([for v in values(var.strategies) : v.type != "CUSTOM"])
    )
    error_message = "`iam_role_arn` is required when `create_iam_role` is `false` and a `CUSTOM` strategy or `stream_delivery_resources` is set."
  }
}

variable "iam_role_name" {
  description = "Name to use on the IAM role"
  type        = string
  default     = "agentcore-memory"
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
  default     = "Allows an Amazon Bedrock AgentCore memory to use its models and destinations"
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
  description = "ARNs of the Bedrock models and inference profiles that `CUSTOM` strategies can invoke. For an inference profile, also add the foundation model ARN of each Region that it routes to"
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = (
      !var.create || !var.create_iam_role || length(var.iam_role_model_arns) > 0 ? true :
      alltrue([for v in values(var.strategies) : v.type != "CUSTOM" || try(v.configuration.type, "") == "SELF_MANAGED"])
    )
    error_message = "`iam_role_model_arns` must list the models that the `CUSTOM` strategies use."
  }
}

variable "iam_role_kms_key_arns" {
  description = "ARNs of the KMS keys that encrypt the stream in `stream_delivery_resources`, or the bucket and topic of a `SELF_MANAGED` strategy"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "source_iam_role_policy_documents" {
  description = "List of IAM policy documents merged into the IAM role policy. Each `sid` must be unique and must not start with `AgentCore`"
  type        = list(string)
  default     = []
}
