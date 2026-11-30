variable "project_id" {
  type        = string
  description = "GCP project ID"
}

variable "namespace_name" {
  type        = string
  description = "Temporal Cloud namespace name, unique in the account, e.g. \"jd-ha-demo\" (the account suffix is added by Temporal)"
}

variable "primary_region" {
  type        = string
  default     = "gcp-us-east4"
  description = "Temporal Cloud region that starts as active. Must be a GCP region that supports Multi-region Replication with replica_region."
}

variable "replica_region" {
  type        = string
  default     = "gcp-us-central1"
  description = "Temporal Cloud replica region"
}

variable "retention_days" {
  type    = number
  default = 7
}

variable "api_key_ttl_hours" {
  type        = number
  default     = 2160 # 90 days
  description = "Lifetime of the generated service-account API keys"
}

variable "failover_custom_role" {
  type        = bool
  default     = false
  description = <<-EOT
    true: the failover key gets account Read plus a Custom Role with only cloud.namespace.get and
    cloud.namespace.failoverRegion on this namespace (least privilege; Custom Roles are pre-release
    and may need to be enabled on the account). false: the failover key gets Namespace Admin.
  EOT
}

variable "namespace_tags" {
  type        = map(string)
  default     = {}
  description = "Tags to put on the namespace, e.g. { owner = \"jane.doe\" }. Set in terraform.tfvars."
}
