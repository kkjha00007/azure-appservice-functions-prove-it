@description('Globally unique, lowercase resource name prefix (3-18 chars recommended).')
@minLength(3)
@maxLength(18)
param namePrefix string = 'azproveit'
@description('Azure region for all resources.')
param location string = resourceGroup().location
@description('App Service SKU. Standard or higher is required for deployment slots.')
@allowed([ 'S1' 'P1v3' 'P2v3' ])
param appServiceSku string = 'P1v3'
@description('Function Premium plan SKU.')
@allowed([ 'EP1' 'EP2' ])
param functionSku string = 'EP1'
var suffix = uniqueString(resourceGroup().id)
var webName = '${namePrefix}-web-${suffix}'
var functionName = '${namePrefix}-fn-${suffix}'
var planName = '${namePrefix}-plan-${suffix}'
var functionPlanName = '${namePrefix}-funcplan-${suffix}'
var storageName = toLower(take(replace('${namePrefix}st${suffix}', '-', ''), 24))
var vaultName = '${namePrefix}-kv-${suffix}'
var workspaceName = '${namePrefix}-law-${suffix}'
var appInsightsName = '${namePrefix}-appi-${suffix}'
resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: workspaceName
  location: location
  properties: { retentionInDays: 30, features: { enableLogAccessUsingOnlyResourcePermissions: true } }
  sku: { name: 'PerGB2018' }
}
resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  kind: 'web'
  properties: { Application_Type: 'web', WorkspaceResourceId: workspace.id, IngestionMode: 'LogAnalytics' }
}
resource operationsWorkbook 'Microsoft.Insights/workbooks@2022-04-01' = {
  name: guid(appInsights.id, 'azure-prove-it-operations-workbook')
  location: 'global'
  kind: 'shared'
  properties: {
    displayName: 'Azure App Service and Functions - Operations'
    category: 'workbook'
    sourceId: appInsights.id
    version: '1.0'
    serializedData: string({
      version: 'Notebook/1.0'
      items: [
        { type: 1, content: { json: string({ version: 'KqlItem/1.0', title: 'Failed requests - last 24 hours', query: 'requests | where timestamp > ago(24h) | where success == false | summarize failures=count() by name, resultCode | order by failures desc', size: 0, queryType: 0, resourceType: 'microsoft.insights/components' }) } }
        { type: 1, content: { json: string({ version: 'KqlItem/1.0', title: 'Exceptions by cloud role', query: 'exceptions | where timestamp > ago(24h) | summarize count() by cloud_RoleName, type | order by count_ desc', size: 0, queryType: 0, resourceType: 'microsoft.insights/components' }) } }
        { type: 1, content: { json: string({ version: 'KqlItem/1.0', title: 'Function operational heartbeat', query: 'traces | where timestamp > ago(24h) | where message has "Operational heartbeat" | project timestamp, cloud_RoleName, message | order by timestamp desc', size: 0, queryType: 0, resourceType: 'microsoft.insights/components' }) } }
      ]
    })
  }
}
resource vault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: vaultName
  location: location
  properties: { tenantId: subscription().tenantId, sku: { family: 'A', name: 'standard' }, enableRbacAuthorization: true, enablePurgeProtection: true, enableSoftDelete: true, publicNetworkAccess: 'Enabled', networkAcls: { bypass: 'AzureServices', defaultAction: 'Allow' } }
}
resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageName
  location: location
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: { minimumTlsVersion: 'TLS1_2', allowBlobPublicAccess: false, supportsHttpsTrafficOnly: true, allowSharedKeyAccess: true }
}
resource appPlan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: planName
  location: location
  sku: { name: appServiceSku, capacity: 1 }
  kind: 'linux'
  properties: { reserved: true }
}
resource web 'Microsoft.Web/sites@2023-12-01' = {
  name: webName
  location: location
  kind: 'app,linux'
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: appPlan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'DOTNETCORE|10.0'
      alwaysOn: true
      ftpsState: 'Disabled'
      minTlsVersion: '1.2'
      http20Enabled: true
      healthCheckPath: '/health/ready'
      appSettings: [
        { name: 'ASPNETCORE_ENVIRONMENT', value: 'Production' }
        { name: 'KeyVault__VaultUri', value: vault.properties.vaultUri }
        { name: 'Features__SecretMessage', value: '@Microsoft.KeyVault(SecretUri=${vault.properties.vaultUri}secrets/FeatureMessage)' }
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights.properties.ConnectionString }
        { name: 'WEBSITE_RUN_FROM_PACKAGE', value: '1' }
      ]
    }
  }
}
resource staging 'Microsoft.Web/sites/slots@2023-12-01' = {
  parent: web
  name: 'staging'
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: appPlan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'DOTNETCORE|10.0'
      alwaysOn: true
      ftpsState: 'Disabled'
      minTlsVersion: '1.2'
      healthCheckPath: '/health/ready'
      appSettings: [
        { name: 'ASPNETCORE_ENVIRONMENT', value: 'Staging' }
        { name: 'KeyVault__VaultUri', value: vault.properties.vaultUri }
        { name: 'Features__SecretMessage', value: '@Microsoft.KeyVault(SecretUri=${vault.properties.vaultUri}secrets/FeatureMessage)' }
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights.properties.ConnectionString }
        { name: 'WEBSITE_RUN_FROM_PACKAGE', value: '1' }
      ]
    }
  }
  dependsOn: [ web ]
}
resource functionPlan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: functionPlanName
  location: location
  kind: 'elastic'
  sku: { name: functionSku, tier: 'ElasticPremium', capacity: 1 }
  properties: { reserved: false }
}
resource functionApp 'Microsoft.Web/sites@2023-12-01' = {
  name: functionName
  location: location
  kind: 'functionapp'
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: functionPlan.id
    httpsOnly: true
    siteConfig: {
      minTlsVersion: '1.2'
      netFrameworkVersion: 'v10.0'
      alwaysOn: true
      use32BitWorkerProcess: false
      ftpsState: 'Disabled'
      appSettings: [
        { name: 'FUNCTIONS_EXTENSION_VERSION', value: '~4' }
        { name: 'FUNCTIONS_WORKER_RUNTIME', value: 'dotnet-isolated' }
        { name: 'WEBSITE_RUN_FROM_PACKAGE', value: '1' }
        { name: 'AzureWebJobsStorage__accountName', value: storage.name }
        { name: 'AzureWebJobsStorage__credential', value: 'managedidentity' }
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights.properties.ConnectionString }
        { name: 'KeyVault__VaultUri', value: vault.properties.vaultUri }
      ]
    }
  }
}
resource webKvRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, web.identity.principalId, 'kv-secrets-user-web')
  scope: vault
  properties: { roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4633458b-17de-408a-b874-0445c86b69e6'), principalId: web.identity.principalId, principalType: 'ServicePrincipal' }
}
resource slotKvRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, staging.identity.principalId, 'kv-secrets-user-slot')
  scope: vault
  properties: { roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4633458b-17de-408a-b874-0445c86b69e6'), principalId: staging.identity.principalId, principalType: 'ServicePrincipal' }
}
resource functionKvRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, functionApp.identity.principalId, 'kv-secrets-user-function')
  scope: vault
  properties: { roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4633458b-17de-408a-b874-0445c86b69e6'), principalId: functionApp.identity.principalId, principalType: 'ServicePrincipal' }
}
resource functionBlobRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storage.id, functionApp.identity.principalId, 'storage-blob-data-owner')
  scope: storage
  properties: { roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'b7e6dc6d-f1e8-4753-8033-0f276bb0955b'), principalId: functionApp.identity.principalId, principalType: 'ServicePrincipal' }
}
resource functionQueueRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storage.id, functionApp.identity.principalId, 'storage-queue-data-contributor')
  scope: storage
  properties: { roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '974c5e8b-45b9-4653-ba55-5f855dd0fb88'), principalId: functionApp.identity.principalId, principalType: 'ServicePrincipal' }
}
resource functionTableRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storage.id, functionApp.identity.principalId, 'storage-table-data-contributor')
  scope: storage
  properties: { roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '0a9a7e1f-b9d0-4cc4-a60d-0319b160aaa3'), principalId: functionApp.identity.principalId, principalType: 'ServicePrincipal' }
}
resource appAutoscale 'Microsoft.Insights/autoscaleSettings@2022-10-01' = {
  name: '${planName}-autoscale'
  location: location
  properties: {
    enabled: true
    targetResourceUri: appPlan.id
    profiles: [
      {
        name: 'CPU-based scale'
        capacity: { minimum: '1', maximum: '3', default: '1' }
        rules: [
          { metricTrigger: { metricName: 'CpuPercentage', metricResourceUri: appPlan.id, timeGrain: 'PT1M', statistic: 'Average', timeWindow: 'PT10M', timeAggregation: 'Average', operator: 'GreaterThan', threshold: 70 }, scaleAction: { direction: 'Increase', type: 'ChangeCount', value: '1', cooldown: 'PT5M' } }
          { metricTrigger: { metricName: 'CpuPercentage', metricResourceUri: appPlan.id, timeGrain: 'PT1M', statistic: 'Average', timeWindow: 'PT15M', timeAggregation: 'Average', operator: 'LessThan', threshold: 30 }, scaleAction: { direction: 'Decrease', type: 'ChangeCount', value: '1', cooldown: 'PT10M' } }
        ]
      }
    ]
  }
}
output webAppName string = web.name
output webAppUrl string = 'https://${web.properties.defaultHostName}'
output stagingUrl string = 'https://${web.name}-staging.azurewebsites.net'
output functionAppName string = functionApp.name
output functionAppUrl string = 'https://${functionApp.properties.defaultHostName}'
output keyVaultName string = vault.name
output appInsightsName string = appInsights.name
output operationsWorkbookId string = operationsWorkbook.id
output storageAccountName string = storage.name
