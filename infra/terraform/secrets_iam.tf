resource "random_password" "k3s_token" {
  length  = 32
  special = false
}

resource "random_password" "mysql_root" {
  length           = 20
  special          = true
  override_special = "!@#%^*_-+="
  min_lower        = 1
  min_upper        = 1
  min_numeric      = 1
  min_special      = 1
}

resource "random_password" "mysql_admin" {
  length           = 20
  special          = true
  override_special = "!@#%^*_-+="
  min_lower        = 1
  min_upper        = 1
  min_numeric      = 1
  min_special      = 1
}

resource "random_password" "mysql_app_rw" {
  length           = 20
  special          = true
  override_special = "!@#%^*_-+="
  min_lower        = 1
  min_upper        = 1
  min_numeric      = 1
  min_special      = 1
}

resource "random_password" "mysql_app_ro" {
  length           = 20
  special          = true
  override_special = "!@#%^*_-+="
  min_lower        = 1
  min_upper        = 1
  min_numeric      = 1
  min_special      = 1
}

resource "random_password" "app_secret_key" {
  length  = 40
  special = false
}

resource "random_password" "grafana_admin" {
  length  = 32
  special = false
}

resource "aws_ssm_parameter" "grafana_admin_password" {
  name        = "/${var.prefix}/grafana_admin_password"
  description = "Grafana administrator password"
  type        = "SecureString"
  value       = random_password.grafana_admin.result
}

resource "aws_ssm_parameter" "mysql_root_password" {
  name        = "/${var.prefix}/mysql_root_password"
  description = "MySQL 8.4 root password (15+ chars)"
  type        = "SecureString"
  value       = random_password.mysql_root.result
}

resource "aws_ssm_parameter" "mysql_admin_password" {
  name        = "/${var.prefix}/mysql_admin_password"
  description = "MySQL 8.4 schema administrator password"
  type        = "SecureString"
  value       = random_password.mysql_admin.result
}

resource "aws_ssm_parameter" "mysql_app_rw_password" {
  name        = "/${var.prefix}/mysql_app_rw_password"
  description = "MySQL 8.4 app_rw password (15+ chars)"
  type        = "SecureString"
  value       = random_password.mysql_app_rw.result

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "mysql_app_ro_password" {
  name        = "/${var.prefix}/mysql_app_ro_password"
  description = "MySQL 8.4 app_ro password (15+ chars)"
  type        = "SecureString"
  value       = random_password.mysql_app_ro.result
}

resource "aws_ssm_parameter" "app_secret_key" {
  name        = "/${var.prefix}/secret_key"
  description = "FastAPI application SECRET_KEY"
  type        = "SecureString"
  value       = random_password.app_secret_key.result
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

resource "aws_iam_role" "k3s_node" {
  name = "${var.prefix}-k3s-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy" "k3s_node_least_privilege" {
  name = "${var.prefix}-k3s-node-policy"
  role = aws_iam_role.k3s_node.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadProjectSSMParameters"
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = "arn:aws:ssm:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:parameter/${var.prefix}/*"
      },
      {
        Sid    = "AccessProjectS3Buckets"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.backups.arn,
          "${aws_s3_bucket.backups.arn}/*",
          aws_s3_bucket.uploads.arn,
          "${aws_s3_bucket.uploads.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "k3s_node_ssm" {
  role       = aws_iam_role.k3s_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "k3s_node" {
  name = "${var.prefix}-k3s-node-profile"
  role = aws_iam_role.k3s_node.name

  depends_on = [aws_iam_role_policy_attachment.k3s_node_ssm]
}

resource "aws_ssm_parameter" "k3s_token" {
  name        = "/${var.prefix}/k3s_token"
  description = "k3s cluster join token"
  type        = "SecureString"
  value       = random_password.k3s_token.result
}
