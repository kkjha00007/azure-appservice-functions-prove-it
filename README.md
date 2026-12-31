# Azure App Service + Azure Functions — Prove It

A production-minded Azure reference implementation for the **Show Your Work: Azure App Service and Functions** skills assessment. It contains a C#/.NET 10 Web API hosted on Azure App Service, a .NET 10 isolated Azure Functions app, Bicep infrastructure, GitHub Actions CI/CD, automated tests, operational guidance, and architecture documentation.

> **Important:** This is a deployable starter, not proof that Azure resources have already been deployed. Run the build, tests, infrastructure deployment, and live smoke checks in your own GitHub/Azure accounts before submitting. Do not claim a deployment or dashboard is live until you have verified it.

## What is included

| Assessment requirement | Implementation |
|---|---|
| App Service web app/API | Minimal API in `src/Contoso.Platform.Api`; .NET 10 Linux App Service |
| Azure Functions app | .NET 10 isolated worker, HTTP health function, five-minute timer heartbeat |
| Deployment configuration | GitHub Actions build/test and manual Azure deployment workflows; Bicep IaC |
| Staging slots | App Service `staging` slot; deploy, health-check, then optional slot swap |
| Key Vault | System-assigned managed identities and Key Vault Secrets User RBAC; no secret values committed |
| Scaling | P1v3 App Service plan with 1–3 instance CPU autoscale; Functions Elastic Premium EP1 |
| Application Insights | Shared workspace-based Application Insights resource plus a provisioned Azure Monitor Workbook with failure, exception, and heartbeat queries |
| Operational decisions | `docs/operations.md` and `docs/architecture.md` |
| Tests | xUnit API smoke tests; CI build and test job |

## Architecture

See [architecture diagram and trust boundaries](docs/architecture.md). The main flow is:

1. GitHub Actions authenticates to Azure using OpenID Connect (OIDC) workload identity federation.
2. Bicep provisions App Service, a staging slot, Functions Premium, Storage, Key Vault, Log Analytics, and Application Insights.
3. The API package is deployed to the staging slot and health-checked before optional promotion.
4. The Functions package is deployed to the Function App and checked through its HTTP health endpoint.
5. App Service and Functions use managed identities for Key Vault; the Functions host also uses identity-based Storage access.

## Technology choices

- **.NET 10 LTS / C#**: supported by Azure Functions v4 isolated worker. The in-process Functions model reached end of support on November 10, 2026, so this project deliberately uses isolated worker. See [Microsoft's .NET isolated worker guide](https://learn.microsoft.com/azure/azure-functions/dotnet-isolated-process-guide).
- **Azure Functions v4 isolated worker**: keeps the application process independent from the Functions host and supports current .NET LTS versions.
- **App Service Standard/Premium**: deployment slots require an eligible App Service tier; default is P1v3.
- **Functions Elastic Premium EP1**: avoids the Linux Consumption limitation for .NET 10+ and provides pre-warmed capacity. The sample uses Windows for the Function App.
- **Managed identity + RBAC**: avoids storing Key Vault credentials or a Storage account key in source control or app settings.
- **Bicep**: repeatable, reviewable infrastructure as code.
- **OIDC**: avoids long-lived Azure publish-profile credentials in GitHub.

## Repository layout

```text
.
├── .github/workflows/
│   ├── codeql.yml
│   ├── ci.yml
│   └── deploy.yml
├── docs/
├── infra/
├── scripts/
├── src/
└── tests/
```

## Prerequisites

- .NET 10 SDK
- Azure CLI and Bicep CLI (`az bicep install`)
- An Azure subscription with permission to create resources and role assignments
- A GitHub repository under your own account
- An Azure service principal/app registration configured for GitHub OIDC

## Run locally

```bash
dotnet --info
dotnet restore
dotnet build -c Release
dotnet test -c Release
```

Or run `./scripts/validate-local.sh` from the repository root. To run the API use `dotnet run --project src/Contoso.Platform.Api`. To run Functions locally, install Azure Functions Core Tools v4, copy `local.settings.sample.json` to `local.settings.json`, then run `func start` from the Functions project directory.

## Deploy to Azure

1. Create a dedicated resource group, for example `rg-azure-prove-it`.
2. Validate and deploy `infra/main.bicep` using Azure CLI. Review the template and `infra/main.bicepparam.example` first.
3. Create a Key Vault secret named `FeatureMessage` after deployment so the Key Vault reference can resolve.
4. Configure an Entra ID app registration/service principal and federated credential for `repo:<OWNER>/<REPOSITORY>:ref:refs/heads/main`.
5. Add GitHub Actions secrets `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`; add variables `AZURE_RESOURCE_GROUP`, `AZURE_LOCATION`, and `AZURE_NAME_PREFIX`.
6. Run **Actions → deploy-azure → Run workflow**. Deploy infrastructure first, then deploy the API to staging and Functions. Promote the staging slot only after reviewing the health check and telemetry.

Do not commit secrets, publish profiles, storage keys, or local settings.

## API endpoints

| Endpoint | Purpose |
|---|---|
| `GET /` | Service metadata and runtime version |
| `GET /health/live` | Process liveness probe |
| `GET /health/ready` | Readiness; checks Key Vault reachability when configured |
| `GET /api/operations` | Environment, slot name, and feature flag sample |
| `GET /api/health` (Functions) | Function App HTTP health check |

## CI/CD and tests

The CI workflow restores dependencies, builds both applications, runs xUnit API smoke tests, publishes both projects, and uploads the publish outputs as workflow artifacts. The manual deployment workflow uses GitHub OIDC, optionally deploys Bicep, deploys the API to the staging slot, probes staging, deploys Functions, probes its HTTP endpoint, and optionally swaps the slot.

Automated tests cover API metadata, liveness, and operations metadata. Function HTTP and timer behavior are post-deployment smoke checks. Run `API_BASE_URL=https://<webapp>.azurewebsites.net FUNCTION_BASE_URL=https://<functionapp>.azurewebsites.net ./scripts/smoke-test.sh` after deployment.

## Observability

The Bicep template provisions workspace-based Application Insights and an Azure Monitor Workbook named **Azure App Service and Functions - Operations**. It includes failed requests, exceptions by cloud role, and Function heartbeat queries. See [operations runbook](docs/operations.md) for KQL queries, scaling settings, rollout/rollback, and cost notes.

## Before submitting the assessment

1. Run CI and capture a successful workflow run.
2. Deploy to your Azure subscription and verify both live endpoints.
3. Capture the App Service staging slot, Key Vault identity/RBAC, autoscale profile, Function App, and Application Insights views.
4. Update this README with actual resource names, deployed URLs, screenshots, and test run link.
5. Be transparent about what is deployed versus what is only defined in Bicep.

## Cleanup

```bash
az group delete --name rg-azure-prove-it --yes --no-wait
```

Confirm the group contains no unrelated resources first.

## License

MIT — see `LICENSE`.
