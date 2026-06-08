# =============================================================================
# Compute Module - Outputs
# =============================================================================

output "instance_id" {
  description = "The ID of the EC2 instance (single instance mode)"
  value       = var.enable_asg ? null : aws_instance.this[0].id
}

output "instance_ids" {
  description = "List of instance IDs (populated for single instance mode)"
  value       = var.enable_asg ? [] : aws_instance.this[*].id
}

output "instance_arn" {
  description = "The ARN of the EC2 instance"
  value       = var.enable_asg ? null : aws_instance.this[0].arn
}

output "public_ip" {
  description = "Public IP address of the instance"
  value       = var.enable_asg ? null : aws_instance.this[0].public_ip
}

output "private_ip" {
  description = "Private IP address of the instance"
  value       = var.enable_asg ? null : aws_instance.this[0].private_ip
}

output "public_dns" {
  description = "Public DNS name of the instance"
  value       = var.enable_asg ? null : aws_instance.this[0].public_dns
}

output "private_dns" {
  description = "Private DNS name of the instance"
  value       = var.enable_asg ? null : aws_instance.this[0].private_dns
}

output "launch_template_id" {
  description = "The ID of the launch template"
  value       = aws_launch_template.this.id
}

output "launch_template_latest_version" {
  description = "The latest version of the launch template"
  value       = aws_launch_template.this.latest_version
}

output "iam_role_arn" {
  description = "The ARN of the IAM instance role"
  value       = aws_iam_role.instance.arn
}

output "iam_instance_profile_arn" {
  description = "The ARN of the IAM instance profile"
  value       = aws_iam_instance_profile.this.arn
}

output "asg_name" {
  description = "The name of the Auto Scaling Group"
  value       = var.enable_asg ? aws_autoscaling_group.this[0].name : null
}

output "asg_arn" {
  description = "The ARN of the Auto Scaling Group"
  value       = var.enable_asg ? aws_autoscaling_group.this[0].arn : null
}

output "availability_zone" {
  description = "The availability zone of the instance"
  value       = var.enable_asg ? null : aws_instance.this[0].availability_zone
}
