using System.Net;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Azure.Functions.Worker.Http;
using Microsoft.Extensions.Logging;

namespace Contoso.Platform.Functions;

public sealed class HealthFunction(ILogger<HealthFunction> logger)
{
    [Function("FunctionHealth")]
    public HttpResponseData Run([HttpTrigger(AuthorizationLevel.Anonymous, "get", Route = "health")] HttpRequestData request)
    {
        logger.LogInformation("Function health endpoint invoked at {TimestampUtc}.", DateTimeOffset.UtcNow);
        var response = request.CreateResponse(HttpStatusCode.OK);
        response.Headers.Add("Content-Type", "application/json; charset=utf-8");
        response.WriteString("{\"status\":\"Healthy\",\"component\":\"functions\"}");
        return response;
    }
}
