provider "aws" {
  region = var.region
}

data "aws_caller_identity" "current" {}

locals {
  name = "agentcore-runtime"

  # Bucket names are global, so include the account ID.
  bucket_name = "${local.name}-${data.aws_caller_identity.current.account_id}"

  tags = {
    Example    = local.name
    GithubRepo = "terraform-aws-agentcore"
  }
}

################################################################################
# Agent Runtime
################################################################################

module "runtime" {
  source = "../../modules/runtime"

  name        = "example_echo"
  description = "Returns the prompt that it receives"

  code_configuration = {
    entry_point = ["main.py"]
    runtime     = "PYTHON_3_13"
    s3 = {
      bucket     = module.code_bucket.s3_bucket_id
      prefix     = aws_s3_object.agent.key
      version_id = aws_s3_object.agent.version_id
    }
  }

  lifecycle_configuration = {
    idle_runtime_session_timeout = 300
    max_lifetime                 = 3600
  }

  endpoints = {
    preview = { description = "Serves the first version" }
  }

  tags = local.tags
}

################################################################################
# Agent Code
################################################################################

# The agent uses only the Python standard library, so it needs no build step.
data "archive_file" "agent" {
  type        = "zip"
  source_file = "${path.module}/app/main.py"
  output_path = "${path.module}/.terraform/agent.zip"
}

resource "aws_s3_object" "agent" {
  bucket = module.code_bucket.s3_bucket_id
  key    = "agent.zip"

  source      = data.archive_file.agent.output_path
  source_hash = data.archive_file.agent.output_base64sha256

  tags = local.tags

  # The file gets a version ID only if versioning is on before the upload.
  depends_on = [module.code_bucket]
}

# The code is not sensitive, so the bucket uses the default encryption of Amazon S3.
#trivy:ignore:AWS-0132
module "code_bucket" {
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "~> 5.18"

  bucket = local.bucket_name

  # For the example only: lets `terraform destroy` delete the code.
  force_destroy = true

  attach_deny_insecure_transport_policy = true

  # Each upload gets a version ID, which deploys a new version of the agent.
  versioning = { enabled = true }

  tags = local.tags
}
