# monitoring

Creates Azure Monitor metric alerts and activity log alerts, and routes them to configurable webhooks (e.g. All Quiet, Opsgenie, PagerDuty) through a shared action group.

All alerts — metric and activity log — are sent to every webhook receiver of the module's action group using the common alert schema.

## Usage

```hcl
module "monitoring" {
  source = "git::https://github.com/vshn/terraform-azure-monitor.git?ref=vX.Y.Z"

  resource_group_name     = azurerm_resource_group.rg_cluster.name
  action_group_name       = "${terraform.workspace}-alerts"
  action_group_short_name = "alerts"

  webhook_receivers = {
    "VSHN All Quiet" = var.monitoring_allquiet_webhook_url
  }

  alerts = {
    "postgres-storage-warning" = {
      description      = "PostgreSQL storage usage above 80%"
      scopes           = [module.avm-postgresql-flexibleserver["server"].resource_id]
      metric_namespace = "Microsoft.DBforPostgreSQL/flexibleServers"
      metric_name      = "storage_percent"
      aggregation      = "Average"
      operator         = "GreaterThan"
      threshold        = 80
      severity         = 2
      webhook_properties = { tags = "OnCall,postgres,prod" }
    }
  }
}
```

### Activity log alerts and metric dimensions

```hcl
module "monitoring" {
  # ... as above ...

  alerts = {
    # Fires when a node reports Ready=False or stops reporting entirely
    # (status Unknown), for most of the evaluation window.
    # - The node dimension makes the alert fire (and name) each affected
    #   node instead of one cluster-wide alert.
    # - threshold 0.9 with Average aggregation means "unhealthy for ~90%
    #   of the window" - a single bad sample will not fire the alert. This
    #   relies on healthy nodes reporting 0; verify in the portal's metrics
    #   explorer before adopting (documented dimension values/casing vary).
    # - To deliberately cut noise during upgrades/drains, replace the
    #   status Include with `operator = "Exclude", values = ["True",
    #   "Unknown"]` - but note this then also misses dead nodes.
    "nodes-not-ready" = {
      description      = "Node condition Ready is False or Unknown for most of the window"
      scopes           = [module.cluster.resource_id]
      metric_namespace = "Microsoft.ContainerService/managedClusters"
      metric_name      = "kube_node_status_condition"
      aggregation      = "Average"
      operator         = "GreaterThan"
      threshold        = 0.9
      window_size      = "PT15M"
      severity         = 1
      dimensions = [
        {
          name     = "condition"
          operator = "Include"
          values   = ["Ready"]
        },
        {
          name     = "status"
          operator = "Include"
          values   = ["False", "Unknown"]
        },
        {
          name     = "node"
          operator = "Include"
          values   = ["*"]
        }
      ]
      webhook_properties = { tags = "OnCall" }
    }
  }

  activity_log_alerts = {
    # Control plane operations, e.g. auto-upgrade of the patch channel.
    "maintenance-cluster-upgrade-failed" = {
      description    = "AKS cluster operation failed (e.g. auto-upgrade, blocked drain)"
      scopes         = [module.cluster.resource_id]
      category       = "Administrative"
      operation_name = "Microsoft.ContainerService/managedClusters/write"
      statuses       = ["Failed"]
      webhook_properties = { tags = "OnCall,vega-maintenance" }
    }
    # Node pool operations, e.g. weekly node image updates. This is a
    # separate operation and needs its own alert.
    "maintenance-nodepool-upgrade-failed" = {
      description    = "AKS node pool operation failed (e.g. node image update, pool upgrade)"
      scopes         = [module.cluster.resource_id]
      category       = "Administrative"
      operation_name = "Microsoft.ContainerService/managedClusters/agentPools/write"
      statuses       = ["Failed"]
      webhook_properties = { tags = "OnCall,vega-maintenance" }
    }
    "cluster-resource-health" = {
      description = "AKS cluster resource health is degraded or unavailable"
      scopes      = [module.cluster.resource_id]
      category    = "ResourceHealth"
      resource_health = {
        current = ["Unavailable", "Degraded"]
      }
    }
  }
}
```

## Caveats

- **Service Health alerts ignore custom properties.** Alerts with `category = "ServiceHealth"` do not deliver `webhook_properties`, so tag-based routing downstream (e.g. All Quiet) does not work for them.
- **Activity log alerts do not auto-resolve.** Metric alerts resolve when the condition clears; activity log alerts fire per matching event and stay open downstream (e.g. in All Quiet, incidents may need to be closed by hand).
- **Fine-grained recommendation filters are not exposed.** Category `Recommendation` is accepted, but the provider's `recommendation_*` criteria filters are not plumbed through.
- **Operation names differ per operation.** `managedClusters/write` and `managedClusters/agentPools/write` are separate operations; a failed node pool upgrade does not match a `write`-only rule. Verify which operations an automated upgrade actually emits in your subscription's activity log before relying on it. Operation names are matched exactly (including casing) — use the canonical string from the activity log entry JSON (`operationName.value`).

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `resource_group_name` | `string` | — | Resource group to deploy into. |
| `action_group_name` | `string` | — | Name of the Azure Monitor action group. |
| `action_group_short_name` | `string` | — | Short name for the action group (max 12 characters). |
| `webhook_receivers` | `map(string)` | — | Webhook receivers of the action group, keyed by receiver name. Every alert is sent to all of them. Sensitive. At least one receiver is required. |
| `alerts` | `map(object)` | `{}` | Map of metric alerts to create. The map key is used as the alert name. |
| `activity_log_alerts` | `map(object)` | `{}` | Map of activity log alerts to create. The map key is used as the alert name. |

### Alert object attributes (`alerts`)

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `description` | `string` | — | Human-readable description of the alert. |
| `scopes` | `list(string)` | — | List of resource IDs to monitor. |
| `metric_namespace` | `string` | — | Azure resource namespace, e.g. `Microsoft.ContainerService/managedClusters`. |
| `metric_name` | `string` | — | Metric to evaluate, e.g. `kube_node_status_condition`. |
| `aggregation` | `string` | — | Aggregation type: `Average`, `Count`, `Maximum`, `Minimum`, `Total`. |
| `operator` | `string` | — | Comparison operator: `GreaterThan`, `LessThan`, `GreaterThanOrEqual`, `LessThanOrEqual`, `Equals`. |
| `threshold` | `number` | — | Threshold value that triggers the alert. |
| `severity` | `number` | `2` | Alert severity 0–4 (0 = critical, 4 = verbose). |
| `window_size` | `string` | `PT5M` | Evaluation window in ISO 8601 duration format. |
| `frequency` | `string` | `PT1M` | Evaluation frequency in ISO 8601 duration format. |
| `tags` | `map(string)` | `{}` | ARM resource tags on the alert rule. Visible in Azure only — **not** included in the common-alert-schema webhook payload, so these do **not** reach downstream receivers like All Quiet. |
| `webhook_properties` | `map(string)` | `{}` | Custom key/value pairs delivered in the webhook payload (under `data.customProperties` with the common alert schema). Use this to pass routing/tagging data, e.g. `{ tags = "vega-maintenance" }`. |
| `target_resource_type` | `string` | `null` | Target resource type of the resource(s) in `scopes`, for resources the provider can't resolve. |
| `target_resource_location` | `string` | `null` | Location of the resource(s) in `scopes`, for resources the provider can't resolve. |
| `dimensions` | `list(object)` | `[]` | Metric dimensions to filter on. Each entry: `name`, `operator` (`Include`, `Exclude`, `StartsWith`), `values`. |
| `skip_metric_validation` | `bool` | `false` | Skip metric validation, e.g. for custom or not-yet-emitted metrics. |

### Alert object attributes (`activity_log_alerts`)

All attributes are optional except `scopes` and `category`. The map key is used as the alert name. Singular criteria attributes of the Azure resource are not exposed; use the plural forms listed here.

| Name | Type | Description |
|------|------|-------------|
| `scopes` | `list(string)` | Resource IDs to scope the alert to: a subscription, resource group, or resource. A `resource_id` given in the criteria must be within one of these scopes. |
| `category` | `string` | Activity log category: `Administrative`, `Autoscale`, `Policy`, `Recommendation`, `ResourceHealth`, `Security` or `ServiceHealth`. |
| `description` | `string` | Human-readable description of the alert. |
| `operation_name` | `string` | Operation to alert on, of the form `<resourceProvider>/<resourceType>/<operation>`, e.g. `Microsoft.ContainerService/managedClusters/write`. |
| `caller` | `string` | Email address or Azure AD identifier of the user who performed the operation. |
| `statuses` | `list(string)` | Operation statuses to alert on, e.g. `Failed`, `Started`, `Succeeded`. |
| `levels` | `list(string)` | Severity levels to alert on: `Verbose`, `Informational`, `Warning`, `Error`, `Critical`. |
| `sub_statuses` | `list(string)` | Sub statuses of the event to alert on. |
| `resource_id` | `string` | Specific resource monitored by the alert, within `scopes`. |
| `resource_ids` | `list(string)` | List of specific resources monitored by the alert. Mutually exclusive with `resource_id`. |
| `resource_types` | `list(string)` | Resource types monitored by the alert. |
| `resource_groups` | `list(string)` | Resource groups monitored by the alert. |
| `resource_providers` | `list(string)` | Resource providers monitored by the alert. |
| `resource_health` | `object` | Fine-grained ResourceHealth settings (category `ResourceHealth`): `current` / `previous` (`Available`, `Degraded`, `Unavailable`, `Unknown`), `reason` (`PlatformInitiated`, `UserInitiated`, `Unknown`). |
| `service_health` | `object` | Fine-grained ServiceHealth settings (category `ServiceHealth`): `events` (`Incident`, `Maintenance`, `Informational`, `ActionRequired`, `Security`), `locations` (e.g. `Switzerland North`), `services`. |
| `tags` | `map(string)` | ARM resource tags on the alert rule. Not included in the webhook payload. |
| `webhook_properties` | `map(string)` | Custom key/value pairs delivered with the webhook payload — same routing mechanism as for metric alerts. **Not delivered for `ServiceHealth` alerts**, which ignore custom properties. |

## Outputs

| Name | Description |
|------|-------------|
| `action_group_id` | The ID of the action group. Useful for attaching additional alerts outside this module. |
