# Operations runbook

The Bicep deployment creates an Azure Monitor Workbook named **Azure App Service and Functions - Operations** in the `global` location, linked to the workspace-based Application Insights component. Open it from Azure Monitor → Workbooks or the Application Insights resource.

## Health and diagnostics
| Component | Signal | Expected |
|---|---|---|
| App Service | `GET /health/live` | HTTP 200 while process is alive |
| App Service | `GET /health/ready` | HTTP 200; 503 if configured Key Vault cannot be reached |
| Functions | `GET /api/health` | HTTP 200 |
| Functions | `OperationalHeartbeat` | Information log every five minutes |
| Both | Application Insights | Requests, dependencies, traces and exceptions |

## Useful Application Insights queries

**API failures (last 24 hours)**
```kusto
requests
| where timestamp > ago(24h)
| where success == false
| summarize failures=count() by name, resultCode
| order by failures desc
```

**Exceptions by cloud role**
```kusto
exceptions
| where timestamp > ago(24h)
| summarize count() by cloud_RoleName, type
| order by count_ desc
```

**Function heartbeat traces**
```kusto
traces
| where timestamp > ago(24h)
| where message has "Operational heartbeat"
| project timestamp, cloud_RoleName, message
| order by timestamp desc
```

## Deployment and rollback
1. Deploy API to `staging`.
2. Confirm `/health/live` and `/health/ready` return 200.
3. Validate `/api/operations` and review Application Insights traces.
4. Set `promote_slot=true` only after validation; workflow swaps staging to production.
5. If production is unhealthy, swap production and staging back using `az webapp deployment slot swap --resource-group <rg> --name <app> --slot staging --target-slot production`.

## Scaling choices
- App Service starts at one P1v3 instance to support deployment slots and always-on workloads. Bicep configures Azure Monitor autoscale from 1 to 3 instances: scale out above 70% average CPU over 10 minutes, and scale in below 30% over 15 minutes. Revisit thresholds after collecting a representative load baseline.
- Functions use Elastic Premium EP1 with one pre-warmed instance. Premium is selected for predictable startup and .NET 10 compatibility; tune minimum/maximum elastic instances from execution duration, concurrency, and latency telemetry.
- Storage is Standard_LRS for a non-critical demo. Use zone-redundant or geo-redundant storage when the workload's RPO/RTO requires it.

## Key Vault setup
The deployment grants the API, staging slot, and Functions identities the Key Vault Secrets User role. The Functions identity also receives Blob Data Owner, Queue Data Contributor, and Table Data Contributor on its storage account so the Functions host can use identity-based storage settings rather than an account key. To create a sample secret:
```bash
az keyvault secret set --vault-name <keyVaultName> --name SampleApiKey --value '<replace-with-a-real-secret>'
```
Do not commit secret values. The API's Key Vault readiness probe checks vault reachability; app code should retrieve named secrets only when a feature actually needs them.

## Cost and production caveats
This is an assessment reference architecture, not a cost-optimized always-free deployment. App Service P1v3 and Functions EP1 incur ongoing charges. Delete the resource group after assessment if you no longer need it. Add private endpoints, restricted network access, alert rules, dashboards, backup/restore validation, and a formal change approval process before production use.
