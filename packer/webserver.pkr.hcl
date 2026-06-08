# =============================================================================
# Packer Template - Web Server AMI
# Builds a hardened Ubuntu AMI with NGINX, Python, and monitoring agents
# =============================================================================

packer {
  required_plugins {
    amazon = {
      version = ">= 1.3.0"
      source  = "github.com/hashicorp/amazon"
    }
  }
}

# -----------------------------------------------------------------------------
# Variables
# -----------------------------------------------------------------------------
variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "instance_type" {
  type    = string
  default = "t3.small"
}

variable "ami_name_prefix" {
  type    = string
  default = "iac-pipeline-webserver"
}

variable "source_ami_owners" {
  type    = list(string)
  default = ["099720109477"] # Canonical
}

variable "ssh_username" {
  type    = string
  default = "ubuntu"
}

variable "vpc_id" {
  type    = string
  default = ""
}

variable "subnet_id" {
  type    = string
  default = ""
}

variable "environment" {
  type    = string
  default = "shared"
}

# -----------------------------------------------------------------------------
# Data Sources
# -----------------------------------------------------------------------------
data "amazon-ami" "ubuntu" {
  filters = {
    name                = "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"
    root-device-type    = "ebs"
    virtualization-type = "hvm"
  }
  most_recent = true
  owners      = var.source_ami_owners
  region      = var.aws_region
}

# -----------------------------------------------------------------------------
# Source Configuration
# -----------------------------------------------------------------------------
source "amazon-ebs" "webserver" {
  ami_name      = "${var.ami_name_prefix}-${formatdate("YYYYMMDD-hhmmss", timestamp())}"
  ami_description = "Hardened web server AMI with NGINX, Python, and monitoring"
  instance_type = var.instance_type
  region        = var.aws_region

  source_ami = data.amazon-ami.ubuntu.id
  ssh_username = var.ssh_username

  vpc_id    = var.vpc_id != "" ? var.vpc_id : null
  subnet_id = var.subnet_id != "" ? var.subnet_id : null

  associate_public_ip_address = true

  launch_block_device_mappings {
    device_name           = "/dev/sda1"
    volume_size           = 20
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  ami_regions = [var.aws_region]

  tags = {
    Name        = "${var.ami_name_prefix}-${formatdate("YYYYMMDD", timestamp())}"
    Environment = var.environment
    Project     = "iac-pipeline"
    ManagedBy   = "packer"
    Owner       = "platform-team"
    BuildDate   = formatdate("YYYY-MM-DD", timestamp())
    BaseAMI     = data.amazon-ami.ubuntu.id
  }

  snapshot_tags = {
    Name        = "${var.ami_name_prefix}-snapshot"
    Environment = var.environment
    Project     = "iac-pipeline"
    ManagedBy   = "packer"
  }

  run_tags = {
    Name        = "packer-builder-${var.ami_name_prefix}"
    Environment = var.environment
    Project     = "iac-pipeline"
    ManagedBy   = "packer"
  }
}

# -----------------------------------------------------------------------------
# Build
# -----------------------------------------------------------------------------
build {
  sources = ["source.amazon-ebs.webserver"]

  # Wait for cloud-init to complete
  provisioner "shell" {
    inline = [
      "echo 'Waiting for cloud-init...'",
      "cloud-init status --wait"
    ]
  }

  # Install base packages and configure system
  provisioner "shell" {
    script          = "scripts/install-base.sh"
    execute_command = "chmod +x {{ .Path }}; sudo {{ .Path }}"
  }

  # Install and configure NGINX
  provisioner "shell" {
    script          = "scripts/install-nginx.sh"
    execute_command = "chmod +x {{ .Path }}; sudo {{ .Path }}"
  }

  # Cleanup for AMI compression
  provisioner "shell" {
    script          = "scripts/cleanup.sh"
    execute_command = "chmod +x {{ .Path }}; sudo {{ .Path }}"
  }

  # Post-processor: output AMI ID
  post-processor "manifest" {
    output     = "packer-manifest.json"
    strip_path = true
    custom_data = {
      environment = var.environment
      build_date  = formatdate("YYYY-MM-DD", timestamp())
    }
  }
}
