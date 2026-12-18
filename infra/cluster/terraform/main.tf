data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd*/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  name = var.project

  tags = {
    Project   = var.project
    ManagedBy = "terraform"
  }
}

resource "aws_key_pair" "management" {
  key_name   = "${local.name}-management"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

resource "aws_security_group" "management" {
  name_prefix = "${local.name}-management-"
  description = "SSH and Kubernetes API access to the kind cluster host"

  ingress {
    description = "SSH from the admin machine"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "Kubernetes API from the admin machine"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "management" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.management.key_name
  vpc_security_group_ids = [aws_security_group.management.id]

  root_block_device {
    volume_size = var.root_volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required"
  }
}

# Stable public address: the kind API endpoint must stay reachable across
# stop/start cycles.
resource "aws_eip" "management" {
  domain = "vpc"
}

resource "aws_eip_association" "management" {
  instance_id   = aws_instance.management.id
  allocation_id = aws_eip.management.id
}
