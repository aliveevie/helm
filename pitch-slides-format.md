---
marp: true
theme: default
paginate: true
size: 16:9
---

<!-- 11 slides. Target: 3 min pitch + 1 min demo + 1 min Q&A.
     Render with Marp: `marp pitch-slides-format.md -o pitch.pdf`.
     Slide separator is `---`. Speaker notes are HTML comments inside each slide. -->

# Helm

**Sign once. Never get liquidated.**

Autonomous MUSD risk management for Bitcoin holders.

*Mezo Hackathon 2026 — Bank on Bitcoin Track*

<!-- Hook (15s): Today every BTC-backed loan is a babysitting job. Helm makes it a one-time signature. Hi, I'm Ibrahim — let me show you why this wins the Bitcoin track. -->

---

## The problem

Every Bitcoin-backed loan today is a **babysitting job**.

- BTC drops 15% overnight → you wake up liquidated
- Yield venue gets exploited → you lose collateral, not just yield
- The only safe options: don't borrow, or stay glued to the chart

**Mezo unlocked Bitcoin's productive capital. But it left risk management to humans.**

<!-- Problem (25s): Mezo did the hard part — 1% MUSD borrowing against BTC. But productive capital still requires active management, and active management is what kills retail. We're solving the layer above MUSD. -->

---

## The insight

A risk policy is just code.

> Sign your rules once. Helm enforces them on-chain, autonomously, forever.

- *Target ICR · Min ICR · Max deployment · Allowed venues · Vol circuit · Health floor*
- One EIP-712 signature. Zero admin keys. Revoke at any moment.

<!-- Insight (20s): The risk decisions you'd make manually — keep ICR above 1.6, deploy at most 75% of debt, only into vaults I trust — those are inputs to a function. Sign the function once. The keeper runs it forever. -->

---

## How Helm works

1. **Sign** — EIP-712 typed-data risk policy (replay-protected, nonce + deadline)
2. **Deposit** — your minted MUSD lands in Helm's executor
3. **Helm acts** — keeper ticks every 30s: rebalances, defends ICR, deploys yield, trips breakers
4. **You revoke any time** — `emergencyUnwind()` or `revokeHelm()`, no permission needed

State machine: `HEALTHY → REBALANCE → DEFEND → CIRCUIT_BREAK`

<!-- How (40s): Walk through the four steps. Emphasize: the executor only ever moves funds within the policy you signed. Three lines of user journey. The hard part runs without them. -->

---

## Mezo integration — *the 30% criterion*

We don't *use* MUSD. We treat your MUSD position as a **managed asset**.

- Reads `BorrowerOperations`, `TroveManager`, `PriceFeed`, `MUSD` — full Mezo surface
- Mints, deploys, repays MUSD on your behalf within your signed policy
- ERC-4626 venue adapter — drop-in for any Mezo savings vault
- Per-user venue accounting **decoupled from policy** → safe unwinds even after policy change

<!-- Integration (35s): This is the slide that wins the highest-weighted criterion. Most teams will use MUSD as a balance. Helm uses MUSD as a position — mints, deploys, repays, all on-chain, all governed by user-signed policy. -->

---

## Proven live on Mezo Testnet

Both lifecycle states on-chain, explorer-visible — *right now*.

| State | Tx hash |
| --- | --- |
| REBALANCE | `0x8d0f65a4…c9bb` |
| CIRCUIT_BREAK | `0xd40dcd55…00e7` |

Frontend + keeper + contracts running against `rpc.test.mezo.org`.

<!-- Demo (60s): Switch to browser. Open explorer.test.mezo.org with one of the tx hashes pre-loaded. Show: this is a real REBALANCE on a real Mezo testnet position. Then move to dashboard and show the activity feed live-updating with keeper ticks. THIS IS THE KILL SHOT. -->

---

## Technical depth

- **Solidity 0.8.28 · Foundry** — 28 unit tests + **6 architecture invariants**
- **Invariant suite passes at 40 runs × 50,000 calls** — `deployedWithinCap`, `perVenueWithinCap`, `icrOrBreaker`, `trippedMeansNoDeploy`, `onlyOwnerResets`, `noFundsAtSink`
- **Hysteresis circuit breaker** — 3 inputs (volatility, venue health, ICR), owner-only reset
- **viem-based keeper** — gas-aware, no-op detection, receipt verification, RPC fallback rotation
- **No admin keys** — registry is signature-driven; breaker reset is the only privileged action

<!-- Tech (30s): For judges who code: invariant testing in a hackathon is rare. Six properties × 50k calls × 40 runs = 12 million randomized scenarios. Plus the keeper handles real-world failures: receipt status, gas under-estimation on Mezo, parallel-nonce sequencing. -->

---

## Why this wins the Bitcoin track

The track is *Borrowing & Leverage on BTC* **plus** *Risk management tools*. Helm is both — in one product.

- Most submissions will be lending UIs. **Helm is the layer above them.**
- Self-custodial · permissionless · no protocol admin
- The risk math runs on-chain. The keeper is replaceable. The user is sovereign.

<!-- Differentiation (20s): Don't compete on "another lending UI." Compete on the layer no one else is building — autonomous risk enforcement that survives the keeper, the frontend, and the team. -->

---

## Business viability

**Who pays:**
- *Retail BTC holders* — 5–15 bps fee on managed deployment, in exchange for never being liquidated
- *Treasuries* — institutional risk policies signed by multi-sig
- *Venue protocols* — Helm routes MUSD into their vaults; revenue-share via the adapter

**Market:** every Mezo trove is a candidate. Every Bitcoin holder weighing MUSD is the addressable market.

<!-- Business (25s): Three revenue streams that don't cannibalize each other. Retail = volume, treasuries = TVL, venues = distribution. The free tier (your own keeper) keeps it credible; the managed tier (our keeper + monitoring + notifications) is the product. -->

---

## What ships next

- Multi-venue routing across Mezo Earn, lending, LP positions
- Notifications on every state transition (telegram, email, webhook)
- Delegated keepers — run Helm for friends, DAOs, sub-accounts
- veMEZO governance over global policy floors

**The contracts and keeper that shipped during this hackathon are production-ready.**

<!-- Roadmap (20s): What's left isn't core — it's distribution. The risk engine is done. The next 6 months is product expansion across Mezo's growing venue surface. -->

---

# Helm

**Sign once. Never get liquidated.**

- Live on Mezo Testnet · all 6 invariants ✓ at 50k calls
- REBALANCE + CIRCUIT_BREAK on-chain · explorer-verifiable
- Open source · single dev · six weeks

**This is what self-custodial yield should look like.**

<!-- Close (15s): Pause. Eye contact. "This is what self-custodial yield should look like." Don't speak after the closing line — let it land. Then: questions? -->
