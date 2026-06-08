# =============================================================================
# Compute Module - Main Configuration
# Provisions: EC2 instance, EBS volume, key pair, user data, IAM instance
#             profile, optional Auto Scaling Group
# =============================================================================

# -----------------------------------------------------------------------------
# Data Sources
# -----------------------------------------------------------------------------
data "aws_ami" "selected" {
  count = var.ami_id == "" ? 1 : 0

  most_recent = true
  owners      = ["self", var.ami_owner]

  filter {
    name   = "name"
    values = [var.ami_name_filter]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# -----------------------------------------------------------------------------
# IAM Instance Profile
# -----------------------------------------------------------------------------
resource "aws_iam_role" "instance" {
  name = "${var.project_name}-${var.name}-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "instance" {
  name = "${var.project_name}-${var.name}-instance-policy"
  role = aws_iam_role.instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams"
        ]
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Effect = "Allow"
        Action = [
          "cloudwatch:PutMetricData"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject"
        ]
        Resource = var.allowed_s3_bucket_arns
      }
    ]
  })
}

resource "aws_iam_instance_profile" "this" {
  name = "${var.project_name}-${var.name}-profile"
  role = aws_iam_role.instance.name

  tags = var.tags
}

# -----------------------------------------------------------------------------
# SSH Key Pair
# -----------------------------------------------------------------------------
resource "aws_key_pair" "this" {
  count = var.create_key_pair ? 1 : 0

  key_name   = "${var.project_name}-${var.name}-key"
  public_key = var.public_key

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Launch Template
# -----------------------------------------------------------------------------
resource "aws_launch_template" "this" {
  name_prefix   = "${var.project_name}-${var.name}-"
  image_id      = var.ami_id != "" ? var.ami_id : data.aws_ami.selected[0].id
  instance_type = var.instance_type
  key_name      = var.create_key_pair ? aws_key_pair.this[0].key_name : var.key_name

  iam_instance_profile {
    arn = aws_iam_instance_profile.this.arn
  }

  vpc_security_group_ids = var.vpc_security_group_ids

  monitoring {
    enabled = var.enable_monitoring
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"  # IMDSv2 required
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = var.root_volume_device_name

    ebs {
      volume_size           = var.root_volume_size
      volume_type           = var.root_volume_type
      encrypted             = true
      delete_on_termination = true
    }
  }

  user_data = var.user_data != "" ? base64encode(var.user_data) : (var.user_data_file != "" ? filebase64(var.user_data_file) : null)

  tag_specifications {
    resource_type = "instance"
    tags = merge(var.tags, {
      Name = "${var.project_name}-${var.name}"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(var.tags, {
      Name = "${var.project_name}-${var.name}-root"
    })
  }

  tags = var.tags

  lifecycle {
    create_before_destroy = true
  }
}

# -----------------------------------------------------------------------------
# EC2 Instance (single instance mode)
# -----------------------------------------------------------------------------
resource "aws_instance" "this" {
  count = var.enable_asg ? 0 : 1

  launch_template {
    id      = aws_launch_template.this.id
    version = "$Latest"
  }

  subnet_id                   = var.subnet_id
  associate_public_ip_address = var.associate_public_ip

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = var.root_volume_type
    encrypted             = true
    delete_on_termination = true
  }

  tags = merge(var.tags, {
    Name = "${var.project_name}-${var.name}"
  })

  lifecycle {
    ignore_changes = [ami]
  }
}

# -----------------------------------------------------------------------------
# Additional EBS Volume (optional)
# -----------------------------------------------------------------------------
resource "aws_ebs_volume" "data" {
  count = var.data_volume_size > 0 && !var.enable_asg ? 1 : 0

  availability_zone = aws_instance.this[0].availability_zone
  size              = var.data_volume_size
  type              = var.data_volume_type
  encrypted         = true

  tags = merge(var.tags, {
    Name = "${var.project_name}-${var.name}-data"
  })
}

resource "aws_volume_attachment" "data" {
  count = var.data_volume_size > 0 && !var.enable_asg ? 1 : 0

  device_name = var.data_volume_device_name
  volume_id   = aws_ebs_volume.data[0].id
  instance_id = aws_instance.this[0].id
}

# -----------------------------------------------------------------------------
# Auto Scaling Group (optional)
# -----------------------------------------------------------------------------
resource "aws_autoscaling_group" "this" {
  count = var.enable_asg ? 1 : 0

  name                = "${var.project_name}-${var.name}-asg"
  min_size            = var.asg_min_size
  max_size            = var.asg_max_size
  desired_capacity    = var.asg_desired_capacity
  vpc_zone_identifier = var.asg_subnet_ids
  target_group_arns   = var.target_group_arns

  health_check_type         = var.asg_health_check_type
  health_check_grace_period = var.asg_health_check_grace_period

  launch_template {
    id      = aws_launch_template.this.id
    version = "$Latest"
  }

  dynamic "tag" {
    for_each = merge(var.tags, {
      Name = "${var.project_name}-${var.name}-asg"
    })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    ignore_changes = [desired_capacity]
  }
}

# -----------------------------------------------------------------------------
# ASG Scaling Policies
# -----------------------------------------------------------------------------
resource "aws_autoscaling_policy" "scale_up" {
  count = var.enable_asg ? 1 : 0

  name                   = "${var.project_name}-${var.name}-scale-up"
  scaling_adjustment     = 1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 300
  autoscaling_group_name = aws_autoscaling_group.this[0].name
}

resource "aws_autoscaling_policy" "scale_down" {
  count = var.enable_asg ? 1 : 0

  name                   = "${var.project_name}-${var.name}-scale-down"
  scaling_adjustment     = -1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 300
  autoscaling_group_name = aws_autoscaling_group.this[0].name
}
