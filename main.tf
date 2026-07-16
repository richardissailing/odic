locals {
  # AWS keys OIDC providers and trust-policy condition keys on the exact
  # issuer string, so normalize once (scheme off, all trailing slashes off)
  # and derive every use from the same value.
  issuer_host = replace(trimprefix(var.oidc_issuer_url, "https://"), "//+$/", "")
  issuer_url  = "https://${local.issuer_host}"

  create_provider   = var.existing_oidc_provider_arn == null
  oidc_provider_arn = local.create_provider ? aws_iam_openid_connect_provider.this[0].arn : var.existing_oidc_provider_arn

  # Reused provider's issuer, normalized identically (the IAM API returns
  # the URL scheme-less; trimprefix tolerates either form).
  existing_provider_host = local.create_provider ? null : replace(trimprefix(data.aws_iam_openid_connect_provider.existing[0].url, "https://"), "//+$/", "")

  role_name = coalesce(var.role_name, var.name)
}

# No thumbprint_list: IAM retrieves the CA thumbprint itself and ignores
# supplied thumbprints for issuers behind publicly trusted CAs.
resource "aws_iam_openid_connect_provider" "this" {
  count = local.create_provider ? 1 : 0

  url            = local.issuer_url
  client_id_list = var.oidc_audiences

  tags = merge(var.tags, { Name = var.name })
}

# When reusing a provider, read it back so the preconditions below can
# verify the caller's issuer and audiences match what is registered.
data "aws_iam_openid_connect_provider" "existing" {
  count = local.create_provider ? 0 : 1

  arn = var.existing_oidc_provider_arn
}

data "aws_iam_policy_document" "assume_role" {
  statement {
    sid     = "AtlassianJsmOpsWebIdentity"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:aud"
      values   = var.oidc_audiences
    }

    dynamic "condition" {
      for_each = length(var.oidc_subjects) > 0 ? [1] : []

      content {
        test     = var.oidc_subject_match
        variable = "${local.issuer_host}:sub"
        values   = var.oidc_subjects
      }
    }
  }
}

resource "aws_iam_role" "this" {
  name                 = local.role_name
  path                 = var.role_path
  assume_role_policy   = data.aws_iam_policy_document.assume_role.json
  max_session_duration = var.max_session_duration
  permissions_boundary = var.permissions_boundary_arn
  description          = "Assumed by Atlassian JSM Operations via OIDC federation."

  tags = merge(var.tags, { Name = local.role_name })

  lifecycle {
    precondition {
      condition = var.allow_unscoped_subjects || (
        length(var.oidc_subjects) > 0 &&
        !(var.oidc_subject_match == "StringLike" && contains(var.oidc_subjects, "*"))
      )
      error_message = "oidc_subjects is empty (or a bare \"*\" wildcard under StringLike), so the trust policy would accept any subject with a matching audience — a cross-tenant risk if Atlassian's audience is not unique to your site. Pin the sub value(s) from the JSM Ops wizard, or set allow_unscoped_subjects = true to accept the risk."
    }

    precondition {
      condition     = local.create_provider ? true : local.existing_provider_host == local.issuer_host
      error_message = "existing_oidc_provider_arn points at a provider whose issuer does not match oidc_issuer_url. The trust policy's condition keys would never match and the role could never be assumed."
    }

    precondition {
      condition = local.create_provider ? true : (
        length(setsubtract(var.oidc_audiences, data.aws_iam_openid_connect_provider.existing[0].client_id_list)) == 0
      )
      error_message = "The reused OIDC provider does not have every value in oidc_audiences registered in its client_id_list. IAM rejects tokens whose aud is not registered on the provider, before the trust policy is evaluated — add the audience to the existing provider first."
    }
  }
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = var.managed_policy_arns

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_iam_role_policy" "inline" {
  count = var.inline_policy_json != null ? 1 : 0

  name   = "${local.role_name}-permissions"
  role   = aws_iam_role.this.id
  policy = var.inline_policy_json
}
