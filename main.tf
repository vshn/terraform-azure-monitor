resource "azurerm_monitor_action_group" "this" {
  name                = var.action_group_name
  resource_group_name = var.resource_group_name
  short_name          = var.action_group_short_name

  dynamic "webhook_receiver" {
    for_each = nonsensitive(toset(keys(var.webhook_receivers)))
    content {
      name                    = webhook_receiver.value
      service_uri             = var.webhook_receivers[webhook_receiver.value]
      use_common_alert_schema = true
    }
  }
}

resource "azurerm_monitor_metric_alert" "this" {
  for_each = var.alerts

  name                     = each.key
  resource_group_name      = var.resource_group_name
  scopes                   = each.value.scopes
  tags                     = each.value.tags
  target_resource_type     = each.value.target_resource_type
  target_resource_location = each.value.target_resource_location
  description              = each.value.description
  severity                 = each.value.severity
  window_size              = each.value.window_size
  frequency                = each.value.frequency

  criteria {
    metric_namespace = each.value.metric_namespace
    metric_name      = each.value.metric_name
    aggregation      = each.value.aggregation
    operator         = each.value.operator
    threshold        = each.value.threshold

    dynamic "dimension" {
      for_each = each.value.dimensions
      content {
        name     = dimension.value.name
        operator = dimension.value.operator
        values   = dimension.value.values
      }
    }

    skip_metric_validation = each.value.skip_metric_validation
  }

  action {
    action_group_id    = azurerm_monitor_action_group.this.id
    webhook_properties = each.value.webhook_properties
  }
}

resource "azurerm_monitor_activity_log_alert" "this" {
  for_each = var.activity_log_alerts

  name                = each.key
  resource_group_name = var.resource_group_name
  location            = "global"
  scopes              = each.value.scopes
  description         = each.value.description
  tags                = each.value.tags

  criteria {
    category           = each.value.category
    caller             = each.value.caller
    operation_name     = each.value.operation_name
    statuses           = each.value.statuses
    levels             = each.value.levels
    sub_statuses       = each.value.sub_statuses
    resource_id        = each.value.resource_id
    resource_ids       = each.value.resource_ids
    resource_types     = each.value.resource_types
    resource_groups    = each.value.resource_groups
    resource_providers = each.value.resource_providers

    dynamic "resource_health" {
      for_each = each.value.resource_health == null ? [] : [each.value.resource_health]
      content {
        current  = resource_health.value.current
        previous = resource_health.value.previous
        reason   = resource_health.value.reason
      }
    }

    dynamic "service_health" {
      for_each = each.value.service_health == null ? [] : [each.value.service_health]
      content {
        events    = service_health.value.events
        locations = service_health.value.locations
        services  = service_health.value.services
      }
    }
  }

  action {
    action_group_id    = azurerm_monitor_action_group.this.id
    webhook_properties = each.value.webhook_properties
  }
}
