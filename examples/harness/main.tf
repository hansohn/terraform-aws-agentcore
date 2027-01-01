provider "aws" {
  region = var.region
}

locals {
  name = "agentcore-harness"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

################################################################################
# Harness
################################################################################

module "harness" {
  source = "../../modules/harness"

  name = "example_analyst"

  # An open-weight model that calls tools reliably and needs no use case form.
  model = {
    bedrock_model_config = {
      model_id    = "openai.gpt-oss-120b-1:0"
      temperature = 0
    }
  }

  system_prompt = "You are a data analyst. Use the code interpreter for every calculation. Keep your answers short."

  tools = {
    code_interpreter = { agentcore_code_interpreter = {} }
  }

  # Without this, the model can also use built-in tools, such as a shell.
  allowed_tools = ["@code_interpreter"]

  memory = {
    managed_memory_configuration = {
      event_expiry_duration = 7
      strategies            = ["SEMANTIC"]
    }
  }

  truncation = {
    strategy       = "sliding_window"
    sliding_window = { messages_count = 40 }
  }

  max_iterations  = 10
  timeout_seconds = 300

  lifecycle_configuration = {
    idle_runtime_session_timeout = 300
    max_lifetime                 = 3600
  }

  tags = local.tags
}
