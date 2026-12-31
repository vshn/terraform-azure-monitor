variable "resource_group_name" {
  type        = string
  description = "Name of the resource group to deploy into"
}

variable "action_group_name" {
  type        = string
  description = "Name of the Azure Monitor action group"
}

variable "action_group_short_name" {
  type        = string
  description = "Short name for the action group (max 12 characters)"
  validation {
    condition     = length(var.action_group_short_name) <= 12
    error_message = "action_group_short_name must be 12 characters or fewer."
  }
}

variable "webhook_receivers" {
  type        = map(string)
  description = "Webhook receivers of the action group. Every alert is sent to all of them."
  sensitive   = true
  validation {
    condition     = length(var.webhook_receivers) > 0
    error_message = "At least one webhook receiver is required."
  }
}

variable "alerts" {
  type = map(object({
    description              = string
    scopes                   = list(string)
    metric_namespace         = string
    metric_name              = string
    aggregation              = string
    operator                 = string
    threshold                = number
    severity                 = optional(number, 2)
    window_size              = optional(string, "PT5M")
    frequency                = optional(string, "PT1M")
    tags                     = optional(map(string), {})
    webhook_properties       = optional(map(string), {})
    target_resource_type     = optional(string, null)
    target_resource_location = optional(string, null)
    dimensions = optional(list(object({
      name     = string
      operator = string
      values   = list(string)
    })), [])
    skip_metric_validation = optional(bool, false)
  }))
  description = "Map of metric alerts to create. The map key is used as the alert name."
  default     = {}
}

variable "activity_log_alerts" {
  type = map(object({
    description        = optional(string, null)
    scopes             = list(string)
    category           = string
    operation_name     = optional(string, null)
    caller             = optional(string, null)
    statuses           = optional(list(string), null)
    levels             = optional(list(string), null)
    sub_statuses       = optional(list(string), null)
    resource_id        = optional(string, null)
    resource_ids       = optional(list(string), null)
    resource_types     = optional(list(string), null)
    resource_groups    = optional(list(string), null)
    resource_providers = optional(list(string), null)
    resource_health = optional(object({
      current  = optional(list(string), null)
      previous = optional(list(string), null)
      reason   = optional(list(string), null)
    }), null)
    service_health = optional(object({
      events    = optional(list(string), null)
      locations = optional(list(string), null)
      services  = optional(list(string), null)
    }), null)
    tags               = optional(map(string), {})
    webhook_properties = optional(map(string), {})
  }))
  description = "Map of activity log alerts to create. The map key is used as the alert name. All alerts are attached to the module's action group. `category` supports e.g. `Administrative` and `ResourceHealth`."
  default     = {}
}
