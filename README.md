# terraform-aws-atlassian-jsm-ops-oidc

Terraform module that connects **Atlassian Jira Service Management Operations (JSM Ops)** to an AWS account using **OIDC federation** — no long-lived access keys.

It creates:

1. An **IAM OIDC identity provider** for Atlassian's issuer (or reuses one you already have — AWS allows only one provider per issuer URL per account). No thumbprint management: IAM derives and validates CA thumbprints itself, so the module needs no `tls` provider and no plan-time network calls beyond the AWS API (the reuse path reads the existing provider from IAM at plan time to validate it).
2. An **IAM role** whose trust policy only allows `sts:AssumeRoleWithWebIdentity` from that provider, pinned to the `aud` **and** `sub` claims Atlassian issues for your tenant. The module fails closed: an empty `oidc_subjects` is rejected unless you explicitly set `allow_unscoped_subjects = true`.
3. Optional **policy attachments** (managed ARNs and/or an inline JSON policy) granting the role whatever the JSM Ops integration needs (commonly CloudWatch read access).

## Where the input values come from

Atlassian issues the OIDC **issuer URL**, **audience**, and **subject** per tenant — they are displayed in the **JSM Operations "Connect AWS account" wizard** in your Atlassian site. There is no global well-known issuer to hardcode, which is why they're required variables. After `terraform apply`, paste the `role_arn` output back into the wizard to finish the connection.

Inputs are validated at plan time: placeholder-looking values (`<...>`), malformed issuer URLs, out-of-range session durations, and malformed role paths all fail with a clear message before anything is created. Trailing slashes on the issuer URL are normalized away so the registered provider and the trust-policy condition keys always agree.

## Usage

```hcl
module "jsm_ops_oidc" {
  source = "github.com/<you>/terraform-aws-atlassian-jsm-ops-oidc"

  name = "atlassian-jsm-ops"

  # Dummy values — replace all three with the real values shown in the
  # JSM Ops "Connect AWS account" wizard. Unreplaced <...> placeholders
  # are rejected at plan time.
  oidc_issuer_url = "https://example-tenant.id.atlassian.com"
  oidc_audiences  = ["example-audience-id"]
  oidc_subjects   = ["example-subject"]

  managed_policy_arns = {
    cloudwatch-read = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
  }
}
```

See [`examples/basic`](examples/basic/main.tf) for a runnable example.

### Reusing an existing OIDC provider

If the Atlassian issuer is already registered in the account (e.g. another team connected first), pass its ARN and the module skips creating one:

```hcl
existing_oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/<issuer-host>"
```

Two preconditions protect this path at plan/apply time:

- the reused provider's issuer must match `oidc_issuer_url` (otherwise the trust policy's condition keys could never match and the role could never be assumed);
- every value in `oidc_audiences` must already be registered in the provider's `client_id_list` (IAM rejects tokens whose `aud` is not registered on the provider, before the trust policy is evaluated). The module never modifies a reused provider — add missing audiences to it wherever it is managed.

### Least privilege

`CloudWatchReadOnlyAccess` is a convenient starting point for alarm/metric ingestion. For tighter scoping, pass `inline_policy_json` instead:

```hcl
inline_policy_json = jsonencode({
  Version = "2012-10-17"
  Statement = [{
    Effect   = "Allow"
    Action   = ["cloudwatch:DescribeAlarms", "cloudwatch:GetMetricData"]
    Resource = "*"
  }]
})
```

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `oidc_issuer_url` | Issuer URL from the JSM Ops connect wizard (`https://`, real hostname; trailing slash normalized) | `string` | — | yes |
| `oidc_audiences` | Audience / client ID values from the wizard; enforced as the `aud` claim | `list(string)` | — | yes |
| `oidc_subjects` | Allowed `sub` claim values; required unless `allow_unscoped_subjects = true` | `list(string)` | `[]` | effectively yes |
| `allow_unscoped_subjects` | Explicit opt-in to audience-only trust (no `sub` condition) | `bool` | `false` | no |
| `oidc_subject_match` | `StringEquals` or `StringLike` (use with wildcards) | `string` | `"StringEquals"` | no |
| `name` | Base name for created resources | `string` | `"atlassian-jsm-ops"` | no |
| `role_name` | Explicit role name (defaults to `name`) | `string` | `null` | no |
| `role_path` | IAM role path (must begin and end with `/`) | `string` | `"/"` | no |
| `existing_oidc_provider_arn` | Reuse an existing provider instead of creating one (issuer and audiences are cross-checked) | `string` | `null` | no |
| `managed_policy_arns` | Managed policies to attach, keyed by stable label | `map(string)` | `{}` | no |
| `inline_policy_json` | Inline policy JSON for least-privilege grants | `string` | `null` | no |
| `max_session_duration` | Role max session seconds (3600–43200, validated) | `number` | `3600` | no |
| `permissions_boundary_arn` | Permissions boundary for the role | `string` | `null` | no |
| `tags` | Tags for resources created by this module (a reused provider keeps its own tags) | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `role_arn` | Role ARN — paste into the JSM Ops connect wizard |
| `role_name` | Role name |
| `oidc_provider_arn` | ARN of the OIDC identity provider |

## Requirements

- Terraform >= 1.5
- `hashicorp/aws` >= 5.81 (first release where `thumbprint_list` is optional)
