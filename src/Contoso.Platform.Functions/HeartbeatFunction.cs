using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Logging;

namespace Contoso.Platform.Functions;

public sealed class HeartbeatFunction(ILogger<HeartbeatFunction> logger)
{
    [Function("OperationalHeartbeat")]
    public void Run([TimerTrigger("0 */5 * * * *")] TimerInfo timer)
    {
        logger.LogInformation("Operational heartbeat. IsPastDue={IsPastDue}; Next={NextRun}.",
            timer.IsPastDue, timer.ScheduleStatus?.Next);
    }
}
