using Azure.Identity;
using Azure.Security.KeyVault.Secrets;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddApplicationInsightsTelemetry();
var vaultUri = builder.Configuration["KeyVault:VaultUri"];
if (!string.IsNullOrWhiteSpace(vaultUri))
{
    builder.Services.AddSingleton(new SecretClient(new Uri(vaultUri), new DefaultAzureCredential()));
}

var app = builder.Build();
app.UseHttpsRedirection();

app.MapGet("/", () => Results.Ok(new
{
    service = "azure-appservice-functions-prove-it",
    status = "running",
    runtime = Environment.Version.ToString(),
    timestampUtc = DateTimeOffset.UtcNow
}));

app.MapGet("/health/live", () => Results.Ok(new { status = "Healthy", check = "live" }))
   .WithName("Liveness");

app.MapGet("/health/ready", async (IServiceProvider services, ILogger<Program> logger) =>
{
    var secrets = services.GetService<SecretClient>();
    if (secrets is null) return Results.Ok(new { status = "Healthy", keyVault = "not-configured" });
    try
    {
        await foreach (var _ in secrets.GetPropertiesOfSecretsAsync().AsPages()) { break; }
        return Results.Ok(new { status = "Healthy", keyVault = "reachable" });
    }
    catch (Exception ex)
    {
        logger.LogError(ex, "Key Vault readiness check failed.");
        return Results.StatusCode(StatusCodes.Status503ServiceUnavailable);
    }
}).WithName("Readiness");

app.MapGet("/api/operations", (IConfiguration configuration) => Results.Ok(new
{
    environment = app.Environment.EnvironmentName,
    deploymentSlot = Environment.GetEnvironmentVariable("WEBSITE_SLOT_NAME") ?? "production",
    featureFlag = configuration.GetValue("Features:ShowOperations", true),
    keyVaultSettingConfigured = !string.IsNullOrWhiteSpace(configuration["Features:SecretMessage"]),
    generatedAtUtc = DateTimeOffset.UtcNow
}));

app.Run();

public partial class Program { }
