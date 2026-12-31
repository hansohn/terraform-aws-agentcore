# This block is not in versions.tf, because CI treats each directory with that file as a module.
terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.68"
    }
  }
}

# The outputs of these resources are unknown until they are applied.
resource "terraform_data" "image" {
  input = "123456789012.dkr.ecr.us-east-1.amazonaws.com/agent:v1"
}

resource "terraform_data" "value" {
  input = "arn:aws:s3files:us-east-1:123456789012:file-system/fs-1/access-point/fsap-1"
}

module "container" {
  source = "../../.."

  name                    = "container"
  container_configuration = { container_uri = terraform_data.image.output }

  network_configuration = {
    network_mode = "VPC"
    network_mode_config = {
      security_groups = [terraform_data.value.output]
      subnets         = [terraform_data.value.output]
    }
  }

  filesystem_configuration = [
    { s3_files_access_point = { access_point_arn = terraform_data.value.output, mount_path = "/mnt/s3" } },
    { efs_access_point = { access_point_arn = terraform_data.value.output, file_system_arn = terraform_data.value.output, mount_path = "/mnt/efs" } },
  ]

  iam_role_model_arns              = [terraform_data.value.output]
  source_iam_role_policy_documents = [jsonencode({ Statement = [], Id = terraform_data.value.output })]

  endpoints              = { prod = {} }
  create_resource_policy = true
  resource_policy_statements = {
    Caller = { principals = [{ type = "AWS", identifiers = [terraform_data.value.output] }] }
  }
}

module "code" {
  source = "../../.."

  name            = "code"
  create_iam_role = false
  iam_role_arn    = terraform_data.value.output

  code_configuration = {
    entry_point = ["main.py"]
    runtime     = "PYTHON_3_13"
    s3          = { bucket = terraform_data.value.output, prefix = "agent.zip", version_id = terraform_data.value.output }
  }

  authorizer_configuration = {
    custom_jwt_authorizer = {
      discovery_url   = terraform_data.value.output
      allowed_clients = [terraform_data.value.output]
    }
  }
}
