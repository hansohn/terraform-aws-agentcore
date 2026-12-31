provider "aws" {
  region = var.region
}

locals {
  name = "agentcore-memory"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

################################################################################
# Memory
################################################################################

module "memory" {
  source = "../../modules/memory"

  name                  = "example_support"
  description           = "Remembers customers of a support agent"
  event_expiry_duration = 7

  # Lets the agent filter the records by this key.
  indexed_keys = { priority = "STRING" }

  strategies = {
    facts = {
      description = "Facts about each customer"
      type        = "SEMANTIC"
      metadata_schema = [{
        key  = "priority"
        type = "STRING"
        llm_extraction_config = {
          definition = "How urgent the problem is for the customer"
          validation = { string_validation = { allowed_values = ["high", "normal", "low"] } }
        }
      }]
    }

    preferences = {
      description = "How each customer wants to be helped"
      type        = "USER_PREFERENCE"
    }

    summaries = {
      description = "Summary of each conversation"
      type        = "SUMMARIZATION"
    }
  }

  tags = local.tags
}
