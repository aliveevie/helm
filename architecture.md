# Helm — Autonomous MUSD Risk Manager

**Mezo Hackathon 2026 — Bank on Bitcoin (Bitcoin Track)**
Project lead: Ibrahim Abdulkarim (IBX Lab)

---

## 1. Executive Summary

Helm is an autonomous position manager for Mezo. A user opens or imports a Mezo Trove, signs a single EIP-712 **Risk Policy**, and Helm takes care of the rest: minting MUSD within policy bounds, deploying the borrowed MUSD into approved Mezo Earn venues, and actively defending the position against liquidation and deployed-venue anomalies through an on-chain circuit breaker.

The user never signs another transaction unless they want to modify the policy or manually unwind. Helm converts Mezo's "borrow at 1%, earn at 8%" thesis from a manual, error-prone workflow into a signed, bounded, autonomous service.

---

## 2. Problem Statement

Mezo enables any Bitcoin holder to borrow MUSD at a 1% fixed rate against BTC collateral. To realize the net-positive spread implied by the protocol's marketing, users must:

1. Open a Trove at the right collateral ratio.
2. Monitor BTC price continuously to avoid liquidation at 110% MCR.
3. Deploy the borrowed MUSD into a yield venue (MUSD Savings Vault, BTC/MUSD pool, etc.).
4. React quickly if BTC drops, top up collateral, or partially unwind to repay debt.
5. Recognize when a deployed venue is showing signs of exploit, depeg, or liquidity flight — and exit before losses compound.

In practice, (2)–(5) require around-the-clock attention that no retail user can sustain. The result is either over-collateralization (capital inefficiency) or forced liquidation (capital loss). The Velar PerpDEX drain on Mezo in February 2026 is a recent, specific example of the kind of venue-level event that leaves deployed MUSD exposed and that users are structurally unable to detect in time.

Helm closes both gaps in a single service.

---

## 3. System Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                           USER                                   │
│  Connects Bitcoin or EVM wallet via Mezo Passport                │
│  Signs ONE EIP-712 Risk Policy                                   │
└───────────────────────────┬─────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────────┐
│                      HELM FRONTEND                               │
│  Vite + React + TypeScript                                       │
│  wagmi + viem + RainbowKit (via @mezo-org/passport)              │
│  Dashboard / Policy Builder / Unwind Controls                    │
└─────────────┬───────────────────────────────────┬───────────────┘
              │                                   │
              ▼                                   ▼
┌──────────────────────────────┐     ┌──────────────────────────────┐
│   HELM KEEPER (off-chain)    │     │   HELM SMART CONTRACTS       │
│   Node.js worker             │     │   Solidity 0.8.28, Foundry   │
│                              │     │                              │
│   • Poll Mezo PriceFeed      │     │   HelmPolicyRegistry         │
│   • Read Trove state         │◀───▶│   HelmExecutor               │
│   • Read venue health        │     │   HelmCircuitBreaker         │
│   • Detect anomaly           │     │                              │
│   • Call Executor            │     │   (all talk to Mezo core:    │
│                              │     │    BorrowerOperations,       │
│                              │     │    TroveManager, MUSD,       │
│                              │     │    Mezo Earn vaults)         │
└──────────────────────────────┘     └──────────────────────────────┘
```

Helm's value is that every keeper action is authorized by a signed, on-chain policy. The keeper cannot act outside the policy bounds, and anyone can verify this from the chain.

---

## 4. Core Concepts

### 4.1 Risk Policy (EIP-712 typed data)

A user signs a single typed-data message that encodes their risk tolerance. This signature is stored on-chain in `HelmPolicyRegistry` and becomes the envelope every keeper action must fit inside.

```solidity
struct RiskPolicy {
    address owner;                  // Trove owner
    uint256 targetICR;              // Target individual collateralization ratio (wad, e.g. 2.5e18 = 250%)
    uint256 minICR;                 // Floor ICR; breach triggers defensive action (wad)
    uint256 maxDeployedBps;         // Max % of minted MUSD allowed deployed (basis points)
    address[] allowedVenues;        // Whitelist of Mezo Earn venues
    uint256 maxPerVenueBps;         // Max % of deployed MUSD in any single venue
    uint256 volatilityCircuitBps;   // BTC 1h realized vol threshold (basis points)
    uint256 venueHealthFloor;       // Minimum acceptable venue health score
    uint256 nonce;
    uint256 deadline;
}
```

The policy is the single source of truth. Three risk tiers ship by default — Conservative, Balanced, Aggressive — which pre-fill the fields; an Advanced mode exposes all fields.

### 4.2 The Autonomous Loop

On every keeper tick (target: every 30 seconds):

1. **Read** — `HelmExecutor` reads the current Trove ICR from `TroveManager`, deployed MUSD positions from each allowed venue, and current BTC price from Mezo's `PriceFeed`.
2. **Evaluate** — compare against the signed policy. Classify state as `HEALTHY`, `REBALANCE`, `DEFEND`, or `CIRCUIT_BREAK`.
3. **Act** —
   - `HEALTHY`: no-op.
   - `REBALANCE`: adjust deployed-vs-idle MUSD ratio toward policy target.
   - `DEFEND`: partial unwind from venues, repay debt to restore ICR above `minICR`.
   - `CIRCUIT_BREAK`: full unwind from all venues, sit in idle MUSD, stop acting until user resets.
4. **Emit** — every action emits an event with the policy hash, prior state, new state, and transaction hashes, so the dashboard and any third party can reconstruct Helm's behaviour.

### 4.3 Circuit Breaker

The circuit breaker is a hysteresis state machine with three inputs:

- **BTC volatility signal** — 1-hour realized volatility computed off-chain and submitted with a fresh price; trips at `volatilityCircuitBps`.
- **Venue health signal** — per-venue score combining TVL delta, withdrawal queue depth, and price deviation from the MUSD peg inside the venue's pool; trips at `venueHealthFloor`.
- **Trove ICR signal** — trips immediately if ICR crosses `minICR`.

Any input tripping moves the state machine to `CIRCUIT_BREAK`. The breaker does **not** auto-reset: only the policy owner can reset it, preventing the keeper from re-deploying into a venue that just recovered superficially. This directly mirrors the hysteresis patterns in PrrrGuard and VolAgent.

---

## 5. Smart Contract Layer

All Solidity 0.8.28, Foundry, `evm_version = london`, deployed to Mezo Testnet (Chain ID 31611) for the submission and to Mezo Mainnet (31612) post-judging.

### 5.1 `HelmPolicyRegistry`

Stores signed policies per user. Uses EIP-712 domain separator tied to the Helm contract address and chain ID. `setPolicy(RiskPolicy, signature)` verifies the signature with `ECDSA.recover` and writes to storage. Replay-protected by `nonce + deadline`. Emits `PolicySet(owner, policyHash)`.

### 5.2 `HelmExecutor`

The only contract that holds allowance to act on behalf of the user's Trove and deployed positions. Functions:

- `initialize(address trove, bytes32 policyHash)` — link an existing Trove to Helm.
- `tick()` — permissionless function the keeper calls; performs the read/evaluate/act loop. All logic lives behind `require` checks against the stored policy, so a malicious keeper can do nothing outside policy bounds.
- `emergencyUnwind()` — callable only by the policy owner; full unwind to idle MUSD.
- `revokeHelm()` — callable only by the policy owner; cancels Helm's ability to act and returns the user to manual control.

Internally the executor calls:
- `BorrowerOperations.adjustTrove` / `repayMUSD` / `addColl` for Trove side.
- Venue-specific `deposit` / `withdraw` adapters for yield side.

### 5.3 `HelmCircuitBreaker`

Holds state per user: `{ tripped, trippedAt, reason, lastSignalTimestamps }`. Exposes `checkAndUpdate(user, signals)` called by the executor on every tick. Separating this from the executor lets it be invariant-tested in isolation and lets a future version swap signal sources without redeploying the executor.

### 5.4 Venue Adapters

Thin wrappers around each supported Mezo Earn venue, implementing a common interface:

```solidity
interface IHelmVenueAdapter {
    function deposit(uint256 musdAmount) external returns (uint256 shares);
    function withdraw(uint256 shares) external returns (uint256 musdOut);
    function balanceOfInMUSD(address user) external view returns (uint256);
    function healthScore() external view returns (uint256); // 0..1e18
}
```

**MVP venue: MUSD Savings Vault only.** Adding a second adapter (BTC/MUSD pool) is a stretch goal, not a commitment.

### 5.5 Invariants (Foundry)

The invariant test suite asserts, for any sequence of user actions, keeper actions, and price moves:

1. Deployed MUSD across all venues never exceeds `maxDeployedBps` of minted MUSD.
2. No single venue holds more than `maxPerVenueBps` of deployed MUSD.
3. ICR never falls below `minICR - epsilon` except during a price move within a single block (where the executor has not yet had a chance to react).
4. When `CIRCUIT_BREAK` is tripped, no new deposit into any venue succeeds.
5. Only the policy owner can reset the breaker or revoke Helm.
6. The keeper address has zero ability to move funds to addresses not in `allowedVenues`.

Target: minimum 40 invariant runs, 50,000 calls each; plus a handler-based fuzz suite mirroring the PrrrGuard test layout.

---

## 6. Off-Chain Keeper

Node.js 20, TypeScript, viem for RPC. Single process, horizontally redundant (two instances, first-to-land wins; contract is idempotent).

### 6.1 Responsibilities

- Maintain a long-running WebSocket connection to a Mezo RPC provider (Boar, Imperator, Validation Cloud, or dRPC; configurable).
- For every Helm-managed user:
  - Poll Trove state and venue state every 30s.
  - Compute the 1-hour realized BTC volatility from the Mezo `PriceFeed` history.
  - Compute per-venue health scores.
  - Call `HelmExecutor.tick(user)` when any state change is needed.
- Push structured logs to a queryable store (Postgres) so the frontend can render history.

### 6.2 What the Keeper Cannot Do

The keeper has no privileged role on `HelmExecutor`. Its only power is gas payment. Every action must pass the on-chain policy check. This is the security model we lead with in the pitch.

### 6.3 Failure Modes

- **Keeper offline**: user's Trove is no worse off than a normal, unassisted Mezo user. They can still call `emergencyUnwind` or `revokeHelm` directly from the dashboard or any block explorer.
- **Keeper acts maliciously**: the on-chain policy refuses the call. Worst case: wasted gas.
- **RPC provider fails**: keeper is configured with three fallback RPCs and automatically rotates.

---

## 7. Frontend

### 7.1 Stack

- **Vite** + **React 18** + **TypeScript**.
- **React Router v6** for client-side routing (`/`, `/setup`, `/dashboard`, `/policy`, `/unwind`).
- **TanStack Query** (React Query) for all on-chain reads, with 15-second polling on dashboard views.
- **wagmi v2**, **viem**, and **RainbowKit** via **`@mezo-org/passport`** for wallet connection (Bitcoin + EVM wallets).
- **Tailwind CSS** + **shadcn/ui** for component primitives.
- **Recharts** for the ICR history chart.
- **lucide-react** for icons.

### 7.2 Project Layout

```
frontend/
├── index.html
├── vite.config.ts          # @vitejs/plugin-react, path aliases
├── tsconfig.json
├── tailwind.config.ts
└── src/
    ├── main.tsx            # Vite entrypoint; mounts <App />
    ├── App.tsx             # RouterProvider, WagmiProvider, QueryClientProvider, RainbowKitProvider
    ├── routes/
    │   ├── landing.tsx
    │   ├── setup.tsx
    │   ├── dashboard.tsx
    │   ├── policy.tsx
    │   └── unwind.tsx
    ├── components/
    │   ├── ui/             # shadcn primitives
    │   ├── StatusBanner.tsx
    │   ├── TroveCard.tsx
    │   ├── DeploymentCard.tsx
    │   ├── PolicyCard.tsx
    │   ├── IcrChart.tsx
    │   └── ActivityFeed.tsx
    ├── hooks/
    │   ├── useTrove.ts
    │   ├── useDeployment.ts
    │   ├── usePolicy.ts
    │   └── useActivity.ts
    ├── lib/
    │   ├── wagmi.ts        # wagmi config + mezo-testnet chain definition
    │   ├── eip712.ts       # RiskPolicy typed-data schema + signTypedData helper
    │   ├── contracts.ts    # ABIs, addresses per network
    │   └── mock.ts         # mocked chain reads; swap-once for real viem calls
    └── styles/
        └── globals.css     # Tailwind layers + design tokens
```

The `hooks/*` modules are structured so that swapping the mock module for real viem reads is a one-line change per hook post-MVP.

### 7.3 Pages

1. **Landing** — single-viewport hero. One CTA: *Get started* → `/setup`.
2. **Setup** — three-step linear flow: connect wallet → import or open Trove → pick risk tier and sign policy.
3. **Dashboard** — the main surface. Shows:
   - Status banner (Healthy / Watching / Tripped) with the specific signal that tripped it, if any.
   - Trove card: collateral BTC, debt MUSD, current ICR, distance-to-liquidation.
   - Deployment card: total deployed, per-venue breakdown, current yield.
   - Policy card: active tier, key parameters, *Modify* button.
   - ICR chart (last 24h with 180% min-ICR and 110% MCR reference lines).
   - Activity feed: every keeper action (tick, rebalance, defend, breaker event) with tx hash.
4. **Policy editor** — advanced users can fine-tune any field and re-sign.
5. **Unwind** — one-click emergency full unwind.

### 7.4 Design Language

- Dark-first interface. Background `#0B0D10`, surface `#14171C`, border `#1E2329`.
- Accent: Bitcoin orange used sparingly on the critical status pill only (`#F7931A`).
- Primary action colour: calm teal `#00B8A3`.
- Danger: `#E5484D`.
- Typography: Inter (UI), JetBrains Mono (numbers and hashes).
- Data is monospaced; BTC amounts shown to 8 decimals, MUSD to 2, percentages to 2.
- No gradients. No glassmorphism. No illustration. Financial software, not a crypto marketing site.

---

## 8. Data & Events

Every meaningful state transition emits a structured on-chain event:

- `PolicySet(owner, policyHash)`
- `TroveLinked(owner, trove)`
- `Rebalanced(owner, deployedBefore, deployedAfter, txHash)`
- `Defended(owner, icrBefore, icrAfter, repaidMUSD)`
- `CircuitBreakerTripped(owner, reason, signal)`
- `CircuitBreakerReset(owner)`
- `HelmRevoked(owner)`

The indexer (Goldsky subgraph or a simple custom indexer against RPC logs) ingests these into Postgres for the activity feed.

---

## 9. MVP Scope (6 Weeks)

**Must ship for submission:**
- Policy Registry with three preset tiers + Advanced.
- Executor with `tick`, `emergencyUnwind`, `revokeHelm`.
- Circuit Breaker with all three signals.
- MUSD Savings Vault adapter.
- Keeper running against Mezo Testnet.
- Vite + React dashboard with Setup, Dashboard, and Unwind pages.
- Foundry invariant suite meeting the six properties in §5.5.
- Deployed to Mezo Testnet, contracts verified on explorer.test.mezo.org.
- README and one-page deployment guide.

**Stretch, only if core is green:**
- Second venue adapter (BTC/MUSD pool).
- Telegram webhook for breaker events.
- Policy editor with live ICR simulation slider.

**Explicitly out of scope:**
- Cross-chain bridging of MUSD.
- Looping or recursive leverage.
- MEZO token integration beyond reading veMEZO boost if trivially available.
- Mobile app.

---

## 10. Build Timeline

| Week | Milestones |
| --- | --- |
| 1 | Repo scaffolding (contracts, keeper, Vite frontend). `HelmPolicyRegistry` + EIP-712 signing tested end-to-end. Dev env for both Hardhat and Foundry. Passport-based wallet connect in the Vite app shell. |
| 2 | `HelmExecutor` core loop (no breaker yet) against a mocked MUSD Savings Vault. Checkpoint 1 submission: architecture doc + policy signing demo. |
| 3 | Real MUSD Savings Vault adapter on testnet. Keeper v1: polls, evaluates, calls `tick`. Dashboard reads live data. |
| 4 | `HelmCircuitBreaker` with all three signals. Invariants 1–4 passing. Mid-hackathon checkpoint: video walkthrough of full loop. |
| 5 | Invariants 5–6 passing. Activity feed indexer. Polish: error states, empty states, explicit failure messaging in the UI. |
| 6 | Freeze. Pitch deck, submission video, final README, deployment to Mezo Testnet with verified contracts. |

---

## 11. Integration Points (Confirmed Against Mezo Docs)

| Component | Mezo primitive | Notes |
| --- | --- | --- |
| Wallet connect | `@mezo-org/passport` (RainbowKit + wagmi + viem) | Supports Bitcoin and EVM wallets. |
| Open / adjust / close Trove | `BorrowerOperations` | `openTrove`, `adjustTrove`, `closeTrove`, `addColl`, `repayMUSD`. Use `HintHelpers.getApproxHint` + `SortedTroves.findInsertPosition` for gas-efficient inserts. |
| Gasless action signatures | `BorrowerOperationsSignatures` (EIP-712 natively supported by MUSD) | Optional in MVP; used in stretch for fully-gasless flows. |
| Price & ICR | `TroveManager`, `PriceFeed` | ICR read per-Trove; price read for volatility computation. |
| Yield deployment | Mezo Earn — MUSD Savings Vault | Only venue in MVP. |
| RPC | Boar / Imperator / Validation Cloud / dRPC | Primary + two fallbacks in the keeper. |
| Network | Mezo Testnet (Chain ID 31611) for submission; Mainnet (31612) post-judging | Native gas is BTC, 18 decimals. |

---

## 12. Security Considerations

- **Policy signature verification** — OpenZeppelin ECDSA + EIP-712, replay-protected by nonce and deadline.
- **Upgradability** — Helm contracts are non-upgradable for the hackathon build. A migration path via new policy signatures is documented but not implemented.
- **Oracle dependence** — Helm reads Mezo's `PriceFeed` only; no independent oracle. A malicious or broken `PriceFeed` is a systemic Mezo risk that Helm inherits and cannot mitigate.
- **Keeper griefing** — rate-limited per user on-chain (`minTickInterval`) so a malicious keeper cannot drain user gas via sandwich ticks.
- **Venue adapter trust** — each adapter is audited in-house against a canonical venue interface; new venues ship behind a governance-timelocked allowlist post-hackathon.

---

## 13. Resources

- Supernormal Foundation — https://www.supernormal.foundation/
- Introducing Mezo Earn — https://mezo.org/blog/introducing-mezo-earn
- Introducing MEZO — https://mezo.org/blog/introducing-mezo
- MUSD Fixes Bitcoin — https://mezo.org/blog/musd-fixes-bitcoin/
- Mezo Developer Docs — https://mezo.org/docs/developers/
- Mezo GitHub — https://github.com/mezo-org/
- Mezo Passport (npm) — https://www.npmjs.com/package/@mezo-org/passport/v/0.1.0-dev.1
- Mezo Blog — https://mezo.org/blog

---

*End of architecture document.*
