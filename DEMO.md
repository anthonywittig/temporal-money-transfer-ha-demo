# Demo Run of Show (~10 min)

**Screens:** the dashboard (`http://localhost:3000`) on the left, and the Temporal Cloud UI on the right showing the namespace's workflows. Keep a terminal handy for the CLI failover backup.

## Before you go on (T–15 min)

- [ ] `temporal cloud namespace ha get ...` shows one active region and `PassivePollerForwarding disabled`
- [ ] `kubectl get pods -n ha-demo` is Ready in **both** clusters
- [ ] Dashboard is up. Both region cards say **replication: healthy**, and the failover button is enabled.
- [ ] The badge shows the region you want to start from. If it doesn't, fail over now and wait about 90s for it to complete.
- [ ] Start 10 transfers as a smoke test. They finish in about 20s: 10s of starts, plus the 10s pause.
- [ ] Finish rehearsing at least **10 minutes** before you go on. The chart and the Crossed regions count cover the last 10 minutes, so earlier runs would still be on screen.
- [ ] Set **Transfers** to **130**.

## 1. Set the scene (2 min)

> "Here's a money transfer workflow: withdraw, a 10-second pause, then deposit. It runs on Temporal Cloud in **two GCP regions**, us-east4 and us-central1. The namespace is replicated asynchronously from the active region to the replica."

Point at the region cards:

> "We run identical .NET workers in a GKE cluster in **each** region. This is the *Active/Hot-Passive* pattern. The standby workers are connected and warm, but Temporal only hands tasks to the region that's active. That's the *passive poller forwarding = disabled* setting."

## 2. Automatic vs manual failover (2 min, talk only)

- **Automatic:** Temporal Cloud watches its own health signals: reachability, RPC and persistence latency, error rates. If a region degrades, it fails the namespace over for you. The RTO target is 20 minutes and the RPO is under 1 minute. Once the region is healthy again, Temporal fails back automatically.
- **Manual:** you decide when. It's used for failover drills, region migrations, and outages that only *you* can see, like your own app tier going down. Temporal won't fail over for an outage it can't detect.
- *"Same mechanism either way. Today we press the button."*

## 3. Load (1 min)

Click **Start transfers**.

> "The dashboard starts one transfer per second, 130 in all. Each one withdraws right away and deposits 10 seconds later, so we get a steady stream of about two steps per second."

Point at the chart line for the active region (us-east4 is green, us-central1 is blue) as it climbs to a flat plateau, and at the in-flight count.

## 4. Fail over (2 min)

When the line has been flat for a few seconds, about **30s after Start**, click **Fail over to gcp-us-central1**. There's no confirmation dialog: the failover starts on the click.

> "The badge goes amber while the failover runs. Temporal tries a graceful handoff first: it drains replication, then switches."

Watch for:
- An amber **failover started** line on the chart, right at the click.
- The east line drops to zero and the central line picks up the stream at the same rate. Those are the warm workers taking over, with no restart and no config change.
- The badge flips to **gcp-us-central1**, about 45–50s after the click.
- An amber **failover completed** line, about 85s after the click. Central is still processing at full rate when it lands.
- The in-flight count drains, and **Crossed regions** shows the transfers that withdrew in east and deposited in central, about 9 per failover.

**Timing (measured):** the batch keeps starting transfers until about 130s and drains about 10s later. The chart trails real time by 15–30s, since Managed Prometheus data arrives late and the chart averages over 10s. So the lines move a little after the badge does.

## 5. Prove it (2 min)

Click the **Crossed regions** number. It opens the Temporal Cloud UI filtered to `CrossRegion = true`. Open any of those transfers and show the result:

```json
{ "withdraw": { "region": "gcp-us-east4" }, "deposit": { "region": "gcp-us-central1" } }
```

> "Started in one region, finished in the other. One withdraw, one deposit. Nothing lost, nothing doubled, and nobody touched the workers."

The workflow records the regions as search attributes, so in the UI you can also filter by `WithdrawRegion = "gcp-us-east4" AND DepositRegion = "gcp-us-central1"`.

## 6. And back (1 min, optional)

Start another batch, wait about 30s, and click **Fail over to gcp-us-east4**. It's the same button in the other direction, and it's also how you reset the demo.

If you'd rather fail over from the Temporal Cloud UI (Namespace → Trigger a failover), the dashboard still draws the amber lines, as long as `TEMPORAL_AUDIT_API_KEY` is set in `dashboard/.env`.

## If something goes wrong

| Symptom | Do |
|---|---|
| Failover button disabled ("replica … is not ready") | The replica is still syncing, which is common right after the namespace is created. Talk through slides and check again in a minute. |
| Button errors out | Fail over from the terminal: `temporal cloud namespace ha failover --namespace $NS --region <target>`. It asks you to confirm; add `--auto-confirm` to skip the prompt in scripts. |
| Chart empty or lagging | Managed Prometheus lags 15–30s. Narrate from the badge and the in-flight count. |
| No amber lines after a Cloud UI failover | `TEMPORAL_AUDIT_API_KEY` isn't set. Failovers from the dashboard button still get their lines. |
| A pod is crash-looping | `kubectl -n ha-demo logs deploy/money-transfer-worker`. Standby pods log nothing after startup; their polls are refused quietly. |
