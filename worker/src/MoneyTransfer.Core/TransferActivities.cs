using Temporalio.Activities;

namespace MoneyTransfer.Core;

/// <summary>
/// Placeholder transfer steps. Each one records which region ran it, which is what the demo shows.
/// </summary>
public class TransferActivities(string region)
{
    public string Region { get; } = region;

    [Activity("Withdraw")]
    public StepResult Withdraw(StepInput input) => Run("Withdraw", input);

    [Activity("Deposit")]
    public StepResult Deposit(StepInput input) => Run("Deposit", input);

    private StepResult Run(string step, StepInput input)
    {
        // Make API call here.

        ActivityExecutionContext.Current.MetricMeter
            .CreateCounter<long>(AppMetricNames.TransferSteps.Name, description: AppMetricNames.TransferSteps.Description)
            .Add(1, new Dictionary<string, object> { ["step"] = step.ToLowerInvariant() });

        return new StepResult(step, Region);
    }
}
