#!/usr/bin/env bash
# Applies the namespace HA settings the Terraform provider does not manage:
#   passive poller forwarding = disabled  (Active/Hot-Passive: only active-region workers get tasks)
# Idempotent: safe to run repeatedly. Requires the `temporal cloud` CLI extension, jq, and
# TEMPORAL_CLOUD_API_KEY (the same account-level key Terraform uses).
#
# A new HA namespace takes a few minutes to provision, and other namespace changes (search
# attributes, tags) briefly put it back into an updating state. Temporal Cloud rejects HA updates
# until the namespace is active, so this waits for that and retries a rejected update.
#
# Usage: scripts/ha-settings.sh <namespace>.<account>
# Optional: HA_SETTINGS_TIMEOUT_SECONDS (default 1200), HA_SETTINGS_POLL_SECONDS (default 15)
set -euo pipefail

ns="${1:?usage: ha-settings.sh <namespace>.<account>}"
: "${TEMPORAL_CLOUD_API_KEY:?TEMPORAL_CLOUD_API_KEY must be set}"
timeout="${HA_SETTINGS_TIMEOUT_SECONDS:-1200}"
poll="${HA_SETTINGS_POLL_SECONDS:-15}"
deadline=$((SECONDS + timeout))

namespace_state() {
  temporal cloud namespace get --api-key "$TEMPORAL_CLOUD_API_KEY" --namespace "$ns" -o json 2>/dev/null |
    jq -r '.state // empty' 2>/dev/null || true
}

wait_until_active() {
  local state
  while true; do
    state="$(namespace_state)"
    [ "$state" = "RESOURCE_STATE_ACTIVE" ] && return 0
    if [ "$SECONDS" -ge "$deadline" ]; then
      echo "Timed out after ${timeout}s waiting for $ns to become active (state: ${state:-unknown})" >&2
      exit 1
    fi
    echo "Waiting for $ns to become active (state: ${state:-not visible yet})..."
    sleep "$poll"
  done
}

while true; do
  wait_until_active
  if output="$(temporal cloud namespace ha update \
    --api-key "$TEMPORAL_CLOUD_API_KEY" \
    --namespace "$ns" \
    --passive-poller-forwarding disabled \
    --idempotent 2>&1)"; then
    echo "$output"
    break
  fi
  # Another change can start between the state check and the update; wait and try again.
  if echo "$output" | grep -q "not in active state" && [ "$SECONDS" -lt "$deadline" ]; then
    echo "Namespace became busy before the update was applied; retrying..."
    sleep "$poll"
    continue
  fi
  echo "$output" >&2
  exit 1
done

temporal cloud namespace ha get --api-key "$TEMPORAL_CLOUD_API_KEY" --namespace "$ns"
