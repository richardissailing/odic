output "role_arn" {
  description = "ARN of the IAM role — paste this into the JSM Operations connect wizard."
  value       = aws_iam_role.this.arn
}

output "role_name" {
  description = "Name of the IAM role."
  value       = aws_iam_role.this.name
}

output "oidc_provider_arn" {
  description = "ARN of the IAM OIDC identity provider used in the trust policy."
  value       = local.oidc_provider_arn
}
