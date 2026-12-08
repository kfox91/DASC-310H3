# ---------------------------------------------------------------------------
# Naming
# ---------------------------------------------------------------------------

# A random suffix keeps the globally unique S3 bucket name from colliding
# with other students.
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  name   = "${var.project}-${var.environment}"
  suffix = random_string.suffix.result
}

# ---------------------------------------------------------------------------
# Package the app: Terraform zips ../../app itself, so `terraform apply`
# builds the infrastructure AND deploys the code in one step.
# ---------------------------------------------------------------------------

data "archive_file" "app" {
  type        = "zip"
  source_dir  = "${path.module}/../../app"
  output_path = "${path.module}/app.zip"

  excludes = [
    ".venv",
    ".pytest_cache",
    "__pycache__",
    "tests",
    ".DS_Store",
    ".Rhistory",
    "Dockerfile",
    ".dockerignore",
  ]
}

# ---------------------------------------------------------------------------
# S3 bucket that holds each uploaded app version
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "versions" {
  bucket        = "${local.name}-eb-${local.suffix}"
  force_destroy = true # lets `terraform destroy` remove the uploaded zips

  lifecycle {
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match. Run 'terraform workspace select ${var.environment}' or use the matching .tfvars file."
    }
  }
}

resource "aws_s3_bucket_public_access_block" "versions" {
  bucket                  = aws_s3_bucket.versions.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# The file name includes the zip's hash, so every code change is a new object.
resource "aws_s3_object" "app" {
  bucket = aws_s3_bucket.versions.id
  key    = "app-${data.archive_file.app.output_md5}.zip"
  source = data.archive_file.app.output_path
  etag   = data.archive_file.app.output_md5
}

# ---------------------------------------------------------------------------
# IAM roles Beanstalk needs
# ---------------------------------------------------------------------------

# Role the EC2 instance runs as.
resource "aws_iam_role" "ec2" {
  name = "${local.name}-eb-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ec2_web_tier" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkWebTier"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.name}-eb-ec2-profile"
  role = aws_iam_role.ec2.name
}

# Role the Beanstalk service itself uses for health checks and updates.
resource "aws_iam_role" "service" {
  name = "${local.name}-eb-service-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "elasticbeanstalk.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "service_health" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSElasticBeanstalkEnhancedHealth"
}

resource "aws_iam_role_policy_attachment" "service_updates" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy"
}

# ---------------------------------------------------------------------------
# Elastic Beanstalk application, version, and environment
# ---------------------------------------------------------------------------

resource "aws_elastic_beanstalk_application" "app" {
  name        = "${local.name}-app"
  description = "Sky Cowboy aviation weather (${var.environment})"
}

resource "aws_elastic_beanstalk_application_version" "app" {
  name        = "v-${data.archive_file.app.output_md5}"
  application = aws_elastic_beanstalk_application.app.name
  bucket      = aws_s3_bucket.versions.id
  key         = aws_s3_object.app.key
}

# Newest "Amazon Linux 2023 ... running Python 3.12" platform.
data "aws_elastic_beanstalk_solution_stack" "python" {
  most_recent = true
  name_regex  = "^64bit Amazon Linux 2023 (.*) running Python 3.12$"
}

resource "aws_elastic_beanstalk_environment" "env" {
  name                = "${local.name}-env"
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = data.aws_elastic_beanstalk_solution_stack.python.name
  version_label       = aws_elastic_beanstalk_application_version.app.name

  # One instance, no load balancer: the cheapest setup for a class project.
  setting {
    namespace = "aws:elasticbeanstalk:environment"
    name      = "EnvironmentType"
    value     = "SingleInstance"
  }

  setting {
    namespace = "aws:elasticbeanstalk:environment"
    name      = "ServiceRole"
    value     = aws_iam_role.service.name
  }

  setting {
    namespace = "aws:autoscaling:launchconfiguration"
    name      = "IamInstanceProfile"
    value     = aws_iam_instance_profile.ec2.name
  }

  # Newer AWS accounts can only use launch templates; requiring IMDSv2
  # makes Beanstalk use one.
  setting {
    namespace = "aws:autoscaling:launchconfiguration"
    name      = "DisableIMDSv1"
    value     = "true"
  }

  setting {
    namespace = "aws:ec2:instances"
    name      = "InstanceTypes"
    value     = var.instance_type
  }

  setting {
    namespace = "aws:elasticbeanstalk:healthreporting:system"
    name      = "SystemType"
    value     = "enhanced"
  }

  # Environment variable the app can read.
  setting {
    namespace = "aws:elasticbeanstalk:application:environment"
    name      = "ENVIRONMENT"
    value     = var.environment
  }

  depends_on = [
    aws_iam_role_policy_attachment.ec2_web_tier,
    aws_iam_role_policy_attachment.service_health,
    aws_iam_role_policy_attachment.service_updates,
  ]
}
