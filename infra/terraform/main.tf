data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${var.prefix}-vpc"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.prefix}-igw" }
}

resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.200.1.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true
  tags                    = { Name = "${var.prefix}-public-a" }
}

resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.200.11.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]
  tags              = { Name = "${var.prefix}-private-a" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = { Name = "${var.prefix}-public-rt" }
}

resource "aws_route_table_association" "public_a" {
  subnet_id      = aws_subnet.public_a.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "k3s_nodes" {
  name        = "${var.prefix}-k3s-sg"
  description = "Security group for k3s-2-nodes cluster"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP ingress"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS ingress"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Kubernetes API"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Internal cluster traffic (Flannel VXLAN, Kubelet, MySQL)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.prefix}-k3s-sg" }
}

resource "aws_key_pair" "k3s" {
  key_name   = "${var.prefix}-key"
  public_key = var.ssh_public_key
}

resource "aws_instance" "k3s_server" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public_a.id
  vpc_security_group_ids = [aws_security_group.k3s_nodes.id]
  key_name               = aws_key_pair.k3s.key_name
  iam_instance_profile   = aws_iam_instance_profile.k3s_node.name

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  user_data_base64 = base64encode(<<-EOF
    #!/usr/bin/env bash
    set -euo pipefail
    apt-get update -y
    apt-get install -y curl unzip jq
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
    unzip -q /tmp/awscliv2.zip -d /tmp
    /tmp/aws/install
    rm -rf /tmp/aws /tmp/awscliv2.zip

    REGION="${data.aws_region.current.name}"
    PREFIX="${var.prefix}"
    IMDS_TOKEN=$(curl -fsS -X PUT -H "X-aws-ec2-metadata-token-ttl-seconds: 60" http://169.254.169.254/latest/api/token)
    PUBLIC_IP=$(curl -fsS -H "X-aws-ec2-metadata-token: $IMDS_TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
    JOIN_TOKEN=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/k3s_token" --with-decryption --query Parameter.Value --output text)

    curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --tls-san $${PUBLIC_IP} --write-kubeconfig-mode 644" K3S_TOKEN="$JOIN_TOKEN" sh -

    until kubectl get nodes >/dev/null 2>&1; do sleep 3; done
    kubectl create namespace "$PREFIX" --dry-run=client -o yaml | kubectl apply -f -

    MYSQL_ROOT=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/mysql_root_password" --with-decryption --query Parameter.Value --output text)
    MYSQL_ADMIN=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/mysql_admin_password" --with-decryption --query Parameter.Value --output text)
    MYSQL_RW=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/mysql_app_rw_password" --with-decryption --query Parameter.Value --output text)
    MYSQL_RO=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/mysql_app_ro_password" --with-decryption --query Parameter.Value --output text)
    APP_KEY=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/secret_key" --with-decryption --query Parameter.Value --output text)
    GRAFANA_ADMIN=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/grafana_admin_password" --with-decryption --query Parameter.Value --output text)

    kubectl -n "$PREFIX" create secret generic mysql-secrets \
      --from-literal=mysql-root-password="$MYSQL_ROOT" \
      --from-literal=mysql-admin-password="$MYSQL_ADMIN" \
      --from-literal=mysql-app-rw-password="$MYSQL_RW" \
      --from-literal=mysql-app-ro-password="$MYSQL_RO" \
      --dry-run=client -o yaml | kubectl apply -f -

    kubectl -n "$PREFIX" create secret generic app-secrets \
      --from-literal=secret-key="$APP_KEY" \
      --from-literal=db-password="$MYSQL_RW" \
      --dry-run=client -o yaml | kubectl apply -f -

    kubectl -n "$PREFIX" create secret generic "$PREFIX-grafana-secrets" \
      --from-literal=admin-password="$GRAFANA_ADMIN" \
      --dry-run=client -o yaml | kubectl apply -f -
  EOF
  )

  tags = {
    Name = "${var.prefix}-k3s-server-1"
    Role = "control-plane"
  }

  depends_on = [
    aws_ssm_parameter.k3s_token,
    aws_ssm_parameter.mysql_root_password,
    aws_ssm_parameter.mysql_admin_password,
    aws_ssm_parameter.mysql_app_rw_password,
    aws_ssm_parameter.mysql_app_ro_password,
    aws_ssm_parameter.grafana_admin_password,
    aws_ssm_parameter.app_secret_key
  ]
}

resource "aws_instance" "k3s_worker" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public_a.id
  vpc_security_group_ids = [aws_security_group.k3s_nodes.id]
  key_name               = aws_key_pair.k3s.key_name
  iam_instance_profile   = aws_iam_instance_profile.k3s_node.name

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  user_data_base64 = base64encode(<<-EOF
    #!/usr/bin/env bash
    set -euo pipefail
    apt-get update -y
    apt-get install -y curl unzip
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
    unzip -q /tmp/awscliv2.zip -d /tmp
    /tmp/aws/install
    rm -rf /tmp/aws /tmp/awscliv2.zip

    REGION="${data.aws_region.current.name}"
    PREFIX="${var.prefix}"
    SERVER_URL="https://${aws_instance.k3s_server.private_ip}:6443"
    JOIN_TOKEN=$(aws ssm get-parameter --region "$REGION" --name "/$PREFIX/k3s_token" --with-decryption --query Parameter.Value --output text)

    until curl -ksf "$${SERVER_URL}/ping" >/dev/null 2>&1; do sleep 5; done
    curl -sfL https://get.k3s.io | K3S_URL="$${SERVER_URL}" K3S_TOKEN="$JOIN_TOKEN" sh -
  EOF
  )

  tags = {
    Name = "${var.prefix}-k3s-worker-1"
    Role = "worker"
  }

  depends_on = [
    aws_instance.k3s_server,
    aws_ssm_parameter.k3s_token
  ]
}

resource "aws_s3_bucket" "uploads" {
  bucket        = "${var.prefix}-uploads"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "uploads" {
  bucket                  = aws_s3_bucket.uploads.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket" "backups" {
  bucket        = "${var.prefix}-backups"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "backups" {
  bucket                  = aws_s3_bucket.backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "backups_retention" {
  bucket = aws_s3_bucket.backups.id

  rule {
    id     = "expire-backups-after-14-days"
    status = "Enabled"
    filter {}

    expiration {
      days = 14
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}
