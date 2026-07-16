provider "aws" {
  region = "us-east-1"
}

module "jsm_ops_oidc" {
  source = "../.."

  name = "atlassian-jsm-ops"

  # DUMMY VALUES — replace all three with the real values shown in the JSM
  # Operations "Connect AWS account" wizard in your Atlassian site.
  # Atlassian issues them per tenant. Placeholder-looking values (<...>)
  # are rejected at plan time.
  oidc_issuer_url = "https://example-tenant.id.atlassian.com"
  oidc_audiences  = ["example-audience-id"]

  # The sub value from the wizard pins the role to your Atlassian site.
  # Required unless you set allow_unscoped_subjects = true.
  oidc_subjects = ["example-subject"]

  # Keys are stable labels of your choice; values may be ARNs created in
  # the same apply. CloudWatch read access covers alarm/metric ingestion
  # into JSM Ops incidents; swap for a least-privilege inline policy if
  # you know the exact API calls your integration makes.
  managed_policy_arns = {
    cloudwatch-read = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
  }

  tags = {
    ManagedBy = "terraform"
    Purpose   = "atlassian-jsm-ops-integration"
  }
}

output "role_arn" {
  value = module.jsm_ops_oidc.role_arn
}
