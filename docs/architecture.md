# Architecture

```mermaid
flowchart LR
  U[Client / Reviewer] -->|HTTPS| W[Azure App Service API]
  U -->|HTTPS /api/health| F[Azure Functions v4 - .NET 10 isolated]
  W -->|Managed identity + RBAC| K[Azure Key Vault]
  F -->|Managed identity + RBAC| K
  W -->|Telemetry| AI[Application Insights]
  F -->|Telemetry| AI
  AI --> LAW[Log Analytics workspace]
  G[GitHub Actions - OIDC] -->|Bicep| AZ[Azure Resource Manager]
  G -->|Deploy package| S[App Service staging slot]
  S -->|Health check + approval| W
  G -->|Deploy package| F
  AZ --> W
  AZ --> F
  AZ --> K
  AZ --> AI
```

## Request paths
- API: `/`, `/health/live`, `/health/ready`, `/api/operations`.
- Functions: `/api/health`; timer heartbeat runs every five minutes.
- App Service staging is deployed first. A health probe runs before an optional slot swap.

## Trust boundaries
- GitHub authenticates to Azure through workload identity federation (OIDC); no publish profile is stored.
- App Service and Functions use system-assigned managed identities.
- Key Vault data access is granted with the built-in **Key Vault Secrets User** role at vault scope.
- HTTPS-only, TLS 1.2 minimum, FTPS disabled, and package-based deployment are configured.
