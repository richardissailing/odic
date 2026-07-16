variable "name" {
  description = "Base name for the IAM role and OIDC provider resources."
  type        = string
  default     = "atlassian-jsm-ops"
}

variable "oidc_issuer_url" {
  description = <<-EOT
    OIDC issuer URL shown in the JSM Operations "Connect AWS account" wizard
    (Atlassian issues this per tenant). Must start with https://. A trailing
    slash is tolerated and normalized away.
  EOT
  type        = string

  validation {
    condition     = can(regex("^https://([a-z0-9-]+\\.)+[a-z0-9-]{2,}(:[0-9]{1,5})?(/[^<>\\s]*)?$", var.oidc_issuer_url))
    error_message = "oidc_issuer_url must be a lowercase https:// URL with a real hostname — replace any <...> placeholder with the value from the JSM Ops wizard."
  }
}

variable "oidc_audiences" {
  description = "Audience (client ID) values from the JSM Operations connect wizard. Tokens must carry one of these aud claims to assume the role. Usually a single value; a second entry supports audience rotation."
  type        = list(string)

  validation {
    condition     = length(var.oidc_audiences) > 0 && alltrue([for a in var.oidc_audiences : length(a) > 0 && !strcontains(a, "<") && !strcontains(a, ">")])
    error_message = "oidc_audiences must contain at least one non-empty value with no <...> placeholders — copy the audience from the JSM Ops wizard."
  }
}

variable "oidc_subjects" {
  description = <<-EOT
    Allowed values for the token's sub claim, from the JSM Ops wizard. This is
    what pins the role to YOUR Atlassian site — without it, any token with a
    matching audience is trusted. Required unless allow_unscoped_subjects is
    explicitly set to true.
  EOT
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for s in var.oidc_subjects : length(s) > 0 && !strcontains(s, "<") && !strcontains(s, ">")])
    error_message = "oidc_subjects entries must be non-empty and contain no <...> placeholders."
  }
}

variable "allow_unscoped_subjects" {
  description = "Set to true to explicitly accept a trust policy that does not pin the subject (empty oidc_subjects, or a bare \"*\" wildcard under StringLike). Only safe if Atlassian guarantees the audience is unique to your tenant."
  type        = bool
  default     = false
}

variable "oidc_subject_match" {
  description = "How to match oidc_subjects: StringEquals for exact values, StringLike if the values contain wildcards (*)."
  type        = string
  default     = "StringEquals"

  validation {
    condition     = contains(["StringEquals", "StringLike"], var.oidc_subject_match)
    error_message = "oidc_subject_match must be StringEquals or StringLike."
  }
}

variable "existing_oidc_provider_arn" {
  description = "ARN of an already-created IAM OIDC provider for this issuer. When set, the module reuses it instead of creating one (an AWS account allows only one provider per issuer URL). The provider's issuer must match oidc_issuer_url and its client_id_list must already contain every oidc_audiences value — both are enforced by preconditions."
  type        = string
  default     = null
}

variable "managed_policy_arns" {
  description = "Managed policies to attach to the role, keyed by a stable label of your choice (map keys must be known at plan time; values may be ARNs created in the same apply). Example: { cloudwatch-read = \"arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess\" }."
  type        = map(string)
  default     = {}
}

variable "inline_policy_json" {
  description = "Optional inline IAM policy JSON granting the role exactly what JSM Ops needs. Use instead of (or alongside) managed_policy_arns for least privilege."
  type        = string
  default     = null
}

variable "role_name" {
  description = "Explicit IAM role name. Defaults to var.name when null."
  type        = string
  default     = null
}

variable "role_path" {
  description = "Path for the IAM role. Must begin and end with /."
  type        = string
  default     = "/"

  validation {
    condition     = startswith(var.role_path, "/") && endswith(var.role_path, "/")
    error_message = "role_path must begin and end with /, e.g. \"/\" or \"/integrations/\"."
  }
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds for the role (3600-43200)."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional permissions boundary ARN for the role."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to all resources created by this module (a reused OIDC provider is not modified, so it keeps its own tags)."
  type        = map(string)
  default     = {}
}
