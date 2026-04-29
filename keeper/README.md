# helm/keeper

Off-chain tick loop. Reads price + trove + venue state, computes 1h realized BTC vol,
and calls `HelmExecutor.tick(user, volBps)` when the simulated state changes.

## Run

```bash
cp .env.example .env
# RPC_URLS — comma-separated; viem `fallback` rotates through them
# KEEPER_PRIVATE_KEY — pays gas; has zero on-chain power beyond that
# DEPLOYMENTS_FILE — path to the chain-id JSON written by forge script
# MANAGED_USERS — comma-separated trove-owner addresses
# DATABASE_URL — optional; falls back to ./keeper.log JSONL
# TICK_INTERVAL_S — default 30

npm install
npm run start    # tsx watch in dev, plain tsx in prod
```

## What it does, per tick

1. Read `priceFeed.lastGoodPrice()` and push to a per-user `VolatilityTracker`.
2. For each managed user:
   - Read `executor.accounts(user)` — bail if inactive or `lastTickAt + MIN_TICK_INTERVAL > now`.
   - `simulateContract` the `tick` call to learn the resulting state.
   - If the simulation returns `HEALTHY` and the breaker is not tripped, only record the
     snapshot — don't burn gas on a no-op tx.
   - Otherwise, send the tx, wait for the receipt, then record.
3. Append a `TickRecord` to the sink (Postgres if `DATABASE_URL`, else `./keeper.log`).

## Failure modes

| Failure | Behavior |
| --- | --- |
| RPC down | viem `fallback` rotates; retry every interval. |
| Tx revert | Logged at `WARN`; recorded with `error`. Next tick retries. |
| Process crash | Idempotent — no on-chain state ties to the keeper PID. Restart resumes. |
| Two keepers running | First-to-land wins; the other gets `TickTooSoon` and no-ops. |

## Volatility math

`VolatilityTracker` keeps the last 1h of `(timestamp, price)` samples. On each query it
computes the stddev of log-returns across the window, expressed in bps. <3 samples → 0
(conservative — won't trip the breaker on cold start).
