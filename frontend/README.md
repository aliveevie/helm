# helm/frontend

Vite + React + TS + Tailwind + wagmi. Five routes per architecture §7.3.

## Run

```bash
npm install
npm run dev      # http://localhost:5173
npm run build    # production bundle to dist/
npm run typecheck
```

Wire to a deployment by copying the JSON written by `forge script`:

```bash
cp ../contracts/deployments/31611.json src/deployments.json
```

For non-default RPC, set `VITE_RPC_URL` and `VITE_CHAIN_ID` before `npm run dev`.

## Routes

- `/` — landing page (single CTA → Setup)
- `/setup` — connect → trove detect/seed → tier + sign + deposit
- `/dashboard` — status banner, trove card, deployment card, ICR chart, policy card, activity feed
- `/policy` — advanced editor; re-signs and submits a fresh `setPolicy`
- `/unwind` — emergencyUnwind / resetBreaker / revokeHelm

## Wallet integration

The wagmi config currently uses `injected` (MetaMask, browser wallets). The architecture
calls for `@mezo-org/passport` which adds Bitcoin-wallet support via RainbowKit. When that
package is pinned for your build, swap the connector list in `src/lib/wagmi.ts` — the
rest of the app is connector-agnostic.

## Reads

All on-chain reads go through TanStack Query with a 15s `refetchInterval`, matching the
architecture's polling cadence. There is no separate "mock mode" — the hooks read live
from the deployed contracts referenced by `deployments.json`. On local anvil, the mocks
fill in for the Mezo surface.
