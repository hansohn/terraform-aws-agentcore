# This block is not in versions.tf, because CI treats each directory with that file as a module.
terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.62"
    }
  }
}

# The output of this resource is unknown until it is applied.
resource "terraform_data" "value" {
  input = "arn:aws:kms:us-east-1:123456789012:key/1"
}

module "memory" {
  source = "../../.."

  name               = "memory"
  encryption_key_arn = terraform_data.value.output

  stream_delivery_resources = { kinesis = { data_stream_arn = terraform_data.value.output } }

  strategies = {
    override = {
      type = "CUSTOM"
      configuration = {
        type       = "SEMANTIC_OVERRIDE"
        extraction = { append_to_prompt = "Extract facts.", model_id = terraform_data.value.output }
      }
    }
    pipeline = {
      type = "CUSTOM"
      configuration = {
        type = "SELF_MANAGED"
        self_managed_configuration = {
          invocation_configuration = { payload_delivery_bucket_name = terraform_data.value.output, topic_arn = terraform_data.value.output }
        }
      }
    }
  }

  iam_role_model_arns              = [terraform_data.value.output]
  iam_role_kms_key_arns            = [terraform_data.value.output]
  source_iam_role_policy_documents = [jsonencode({ Statement = [], Id = terraform_data.value.output })]

  create_resource_policy = true
  resource_policy_statements = {
    Caller = {
      actions    = ["bedrock-agentcore:CreateEvent"]
      principals = [{ type = "AWS", identifiers = [terraform_data.value.output] }]
    }
  }
}

module "existing_role" {
  source = "../../.."

  name            = "existing_role"
  create_iam_role = false
  iam_role_arn    = terraform_data.value.output

  stream_delivery_resources = { kinesis = { data_stream_arn = terraform_data.value.output } }
}
