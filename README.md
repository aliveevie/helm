<div align="center">

# ⚓ Helm

### Autonomous MUSD risk management for Bitcoin holders.

**Sign one policy. Helm keeps your Mezo position within bounds, deploys idle MUSD, and defends against liquidation and venue-level exploits — without another signature from you.**

[![Live App](https://img.shields.io/badge/▶%20Live%20App-helm.ibxlab.com-1f6feb?style=for-the-badge&logoColor=white)](https://helm.ibxlab.com/)
[![Demo Video](https://img.shields.io/badge/■%20Demo%20Video-YouTube-ff0000?style=for-the-badge&logo=youtube&logoColor=white)](https://youtu.be/lEJHRc2C2-Y)
[![Source](https://img.shields.io/badge/◆%20Source-GitHub-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/aliveevie/helm)

[![Solidity](https://img.shields.io/badge/Solidity-0.8.28-363636?style=flat-square&logo=solidity)](https://soliditylang.org)
[![Foundry](https://img.shields.io/badge/Foundry-tested-ff7e33?style=flat-square)](https://book.getfoundry.sh)
[![Invariants](https://img.shields.io/badge/Invariants-6%20%C3%97%2050k-2ea043?style=flat-square)](#security-model)
[![Mezo Testnet](https://img.shields.io/badge/Mezo%20Testnet-Live-f7931a?style=flat-square&logo=bitcoin)](https://explorer.test.mezo.org)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](#license)

</div>

---

## Why Helm exists

Mezo unlocked Bitcoin's productive capital — borrow MUSD against BTC at a 1% fixed rate, never sell your Bitcoin. But productive capital still requires *active management*:

> A 15% overnight BTC drawdown can liquidate a position while the borrower sleeps. A compromised yield venue can drain collateral, not just yield. Today the only safe options are *don't borrow* or *stay glued to the chart*.

Helm closes the gap. A risk policy is just code — sign it once, and an autonomous keeper enforces it on-chain, forever, with **no privileged role and no admin keys**.

---

## How it works

```
   ┌────────────┐    sign EIP-712    ┌──────────────────────┐
   │   User     │ ─────────────────▶ │  HelmPolicyRegistry  │
   └────────────┘                    └──────────┬───────────┘
         │                                      │ getPolicy(user)
         │ depositIdle(MUSD)                    ▼
         │                          ┌────────────────────────┐
         └────────────────────────▶ │     HelmExecutor       │
                                    │  read · evaluate · act │
                                    └────┬───────┬───────────┘
                                         │       │
              ┌──────────────────────────┘       └────────────────┐
              ▼                                                   ▼
   ┌──────────────────────┐                       ┌──────────────────────────┐
   │  HelmCircuitBreaker  │                       │   Venue Adapter (4626)   │
   │  vol · health · ICR  │                       │  Mezo Savings · others   │
   └──────────────────────┘                       └──────────────────────────┘
                       ▲
                       │ tick(user, volBps)  every 30s
              ┌────────┴─────────┐
              │  Off-chain       │
              │  Keeper (viem)   │
              └──────────────────┘
```

**Four steps for the user:**

1. **Sign** — an EIP-712 typed-data risk policy (target ICR, min ICR, max deployment, allowed venues, vol circuit, health floor). Replay-protected with nonce + deadline.
2. **Deposit** — minted MUSD lands in the executor as *idle* balance.
3. **Helm acts** — the off-chain keeper ticks every 30 seconds. The executor reads price + trove + venue health, evaluates the state machine (`HEALTHY → REBALANCE → DEFEND → CIRCUIT_BREAK`), and acts within the signed policy.
4. **Revoke any time** — `emergencyUnwind()` returns funds; `revokeHelm()` cuts the keeper off.

---

## Repository layout

```
helm/
├── contracts/      Foundry workspace
│   ├── src/        HelmPolicyRegistry · HelmExecutor · HelmCircuitBreaker · adapters
│   └── test/       Unit + 6-property invariant suite (40 runs × 50,000 calls)
├── keeper/         Node 20 + viem — autonomous tick loop
│   └── src/        RPC fallback, volatility tracker, Postgres / JSONL sink
├── frontend/       Vite + React + Tailwind + wagmi
│   └── src/        Landing · Setup · Dashboard · Policy editor · Unwind
├── scripts/        End-to-end demo seeders (Anvil + testnet)
└── architecture.md System design — state machine, security model, invariants
```

---

## Components

| Layer | What it does | Status |
| --- | --- | --- |
| `HelmPolicyRegistry` | EIP-712 typed-data store, ECDSA recovery, replay-protected | ✓ |
| `HelmExecutor` | Read · evaluate · act loop. Per-user venue set, idle/deployed accounting | ✓ |
| `HelmCircuitBreaker` | 3-input hysteresis (vol · venue health · ICR), owner-only reset | ✓ |
| `MUSDSavingsVaultAdapter` | ERC-4626-shaped venue wrapper, peg + TVL health scoring | ✓ |
| Unit + invariant tests | 28 unit, 6 architectural invariants, 8 properties total | ✓ 8 / 8 passing |
| Off-chain keeper | viem · gas-aware · receipt-checked · RPC fallback rotation | ✓ |
| Web app | 5 routes, EIP-712 signing flow, live ICR chart, activity feed | ✓ |

---

## Run it locally

> Requires **Node 20+**, **Foundry** ([install](https://book.getfoundry.sh/getting-started/installation)), and **jq**.

### 1 — Contracts

```bash
git clone https://github.com/aliveevie/helm.git
cd helm/contracts
forge install
forge test                                                # unit + invariants
```

In a second shell, start a local chain and deploy:

```bash
anvil --chain-id 31611 --block-time 2 &

PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
USE_MOCKS=true \
forge script script/Deploy.s.sol:Deploy \
  --rpc-url http://127.0.0.1:8545 --broadcast

cp deployments/31611.json ../frontend/src/deployments.json
```

Seed the demo position (1 BTC collateral, 20 000 MUSD debt, balanced policy, idle deposit):

```bash
cd ..
bash scripts/seed-alice.sh
```

### 2 — Keeper

```bash
cd keeper
cp .env.example .env
# Edit:
#   RPC_URLS=http://127.0.0.1:8545
#   KEEPER_PRIVATE_KEY=0x...        (any funded local key)
#   MANAGED_USERS=0x...             (the seeded user's address)
#   DEPLOYMENTS_FILE=../contracts/deployments/31611.json

npm install
npm run start
```

The keeper ticks every 30 seconds, skipping no-op states to conserve gas, and writes a `TickRecord` per tick to Postgres (if `DATABASE_URL` is set) or `./keeper.log`.

### 3 — Frontend

```bash
cd ../frontend
npm install
npm run dev      # http://localhost:5173
```

Connect MetaMask to `http://127.0.0.1:8545` (chain id `31611`). The Dashboard will pick up the seeded position; the activity feed renders live keeper ticks.

---

## Deploy to Mezo Testnet

```bash
cd contracts

PRIVATE_KEY=0x... \
USE_MOCKS=true \
forge script script/Deploy.s.sol:Deploy \
  --rpc-url https://rpc.test.mezo.org --broadcast --legacy --slow
```

> The `--slow` flag is required on Mezo's Cosmos-EVM stack — parallel-nonce submission produces *invalid sequence* errors otherwise.

Set `USE_MOCKS=false` to point Helm at existing Mezo testnet primitives. Required env vars in that mode: `MUSD_ADDRESS`, `BORROWER_OPS_ADDRESS`, `TROVE_MANAGER_ADDRESS`, `PRICE_FEED_ADDRESS`, `SAVINGS_VAULT_ADDRESS`. Optional: `PEG_REPORTER_ADDRESS`.

Faucet: <https://mezo.org/faucet>

---

## Security model

The keeper has **no privileged role**. Its only on-chain power is paying gas. Every state-changing call passes through `HelmExecutor.tick`, which reads the user's signed policy from the registry and gates every action against it.

This is enforced by:

- **6 architectural invariants** at 40 runs × 50 000 calls (see `contracts/test/invariant/HelmInvariants.t.sol`):
  1. `deployedWithinCap` — total deployed ≤ minted × `maxDeployedBps`
  2. `perVenueWithinCap` — any single venue ≤ minted × `maxPerVenueBps`
  3. `icrOrBreaker` — ICR ≥ minICR–ε after the keeper has reacted at the current price
  4. `trippedMeansNoDeploy` — when tripped, deployed == 0
  5. `onlyOwnerResets` — breaker.executor is immutable; only owner can reset
  6. `noFundsAtSink` — no funds reach addresses outside `allowedVenues`
- **28 unit tests** covering the keeper-can't-drain path, ICR floor, all three breaker trip causes, emergency unwind, and revocation.

There is **no admin upgrade key**. Migration happens via the user signing a new policy.

---

## Tech stack

| Layer | Stack |
| --- | --- |
| Smart contracts | Solidity 0.8.28 · Foundry · OpenZeppelin · ECDSA · EIP-712 |
| Off-chain keeper | Node 20 · TypeScript · viem · pino · Postgres (optional) |
| Web app | Vite · React 18 · TypeScript · Tailwind · wagmi · TanStack Query · Recharts |
| Target chain | Mezo Testnet (chain id `31611`) — Cosmos-EVM |

---

## Project links

- **Live app** — <https://helm.ibxlab.com/>
- **Demo video** — <https://youtu.be/lEJHRc2C2-Y>
- **Source** — <https://github.com/aliveevie/helm>
- **System design** — [`architecture.md`](./architecture.md)

---

## License

MIT
