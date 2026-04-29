# Helm — Autonomous MUSD Risk Manager

Mezo Hackathon 2026 (Bitcoin Track). See [`architecture.md`](./architecture.md) for the
full design doc.

```
helm/
├── contracts/   Foundry — HelmPolicyRegistry, HelmExecutor, HelmCircuitBreaker, adapter
├── keeper/      Node 20 + viem — autonomous tick loop, RPC fallback, optional Postgres
└── frontend/    Vite + React + Tailwind + wagmi — Setup, Dashboard, Policy editor, Unwind
```

## What's implemented

| Layer | Status |
| --- | --- |
| `HelmPolicyRegistry` (EIP-712 + replay-protection) | ✅ |
| `HelmCircuitBreaker` (3-input hysteresis) | ✅ |
| `HelmExecutor` (read / evaluate / act loop, per-user venue set) | ✅ |
| `MUSDSavingsVaultAdapter` (ERC-4626-shaped wrapper, peg + TVL health) | ✅ |
| Foundry mocks for the Mezo surface | ✅ |
| Unit tests | ✅ 28 / 28 passing |
| Invariant suite (the six properties from architecture §5.5) | ✅ 8 / 8 at 40 × 50,000 calls |
| Deploy script (mocks or real Mezo addresses) | ✅ |
| Keeper (volatility tracker, RPC fallback, Postgres or JSONL sink) | ✅ |
| Frontend (Setup, Dashboard, Policy editor, Unwind) | ✅ |

## Quick start (local)

```bash
# 1. Contracts
cd contracts
forge install
forge test                                       # 36 tests, 8 invariants

anvil --chain-id 31611 &                         # in another shell
PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
USE_MOCKS=true \
forge script script/Deploy.s.sol:Deploy \
  --rpc-url http://127.0.0.1:8545 --broadcast

cp deployments/31611.json ../frontend/src/deployments.json

# 2. Keeper
cd ../keeper
cp .env.example .env                             # edit DEPLOYMENTS_FILE / MANAGED_USERS
npm install && npm run start

# 3. Frontend
cd ../frontend
npm install && npm run dev
```

Visit http://localhost:5173. Connect a wallet (MetaMask pointed at
`http://127.0.0.1:8545`, chain 31611). On Setup: seed the demo Trove → pick a tier →
sign → deposit. The keeper's loop will pick up the new account and start ticking.

## Deploying to Mezo Testnet

The deploy script supports both modes:

- **`USE_MOCKS=true` (default)** — deploys the full mock Mezo stack alongside Helm. Use
  this on local anvil. Useful on testnet too if Mezo's testnet primitives are not yet
  pinned for your build.
- **`USE_MOCKS=false`** — deploys only Helm and points it at existing Mezo testnet
  contracts. Required env vars: `MUSD_ADDRESS`, `BORROWER_OPS_ADDRESS`,
  `TROVE_MANAGER_ADDRESS`, `PRICE_FEED_ADDRESS`, `SAVINGS_VAULT_ADDRESS`. Optional:
  `PEG_REPORTER_ADDRESS`.

```bash
PRIVATE_KEY=0x... \
MEZO_TESTNET_RPC=https://rpc.test.mezo.org \
USE_MOCKS=true \
forge script script/Deploy.s.sol:Deploy \
  --rpc-url https://rpc.test.mezo.org --broadcast --legacy
```

Faucet for testnet BTC: https://mezo.org/faucet

## Security model — the one-liner

The keeper has no privileged role. Its only power is gas payment. Every action passes
through `HelmExecutor.tick`, which reads the user's signed policy from the registry and
gates every state-changing call on it. This is enforced by:

- **Foundry invariants** — 6 properties from architecture §5.5, fuzzed at 40 runs ×
  50k calls. See `contracts/test/invariant/HelmInvariants.t.sol`.
- **Unit tests** — keeper-can't-drain, ICR-floor, volatility/health/ICR breaker trips,
  emergency unwind, revoke. See `contracts/test/HelmExecutor.t.sol`.

## Real Mezo integration seams

These are the spots a Mezo integration engineer would touch:

| File | What to swap |
| --- | --- |
| `contracts/src/interfaces/IBorrowerOperations.sol` | `repayMUSDFor` / `addCollFor` are Helm-path methods. On mainnet, route through `BorrowerOperationsSignatures` (EIP-712-delegated `adjustTrove`). |
| `contracts/src/adapters/MUSDSavingsVaultAdapter.sol` | The vault is assumed ERC-4626-shaped. If Mezo's Savings Vault diverges, write a new adapter against `IHelmVenueAdapter`. |
| `frontend/src/lib/wagmi.ts` | Replace the `injected` connector list with the connector list `@mezo-org/passport` ships once the package is pinned. |
| `keeper/src/db.ts` | A Goldsky subgraph would replace the `Ticked`-event log scan in `frontend/src/hooks/useActivity.ts`. |
