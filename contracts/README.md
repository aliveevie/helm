# helm/contracts

Foundry workspace for Helm's on-chain layer.

## Layout

```
src/
├── HelmPolicyRegistry.sol       EIP-712 typed-data store, replay-protected
├── HelmExecutor.sol             read / evaluate / act loop, per-user venue set
├── HelmCircuitBreaker.sol       3-input hysteresis, owner-only reset
├── adapters/
│   └── MUSDSavingsVaultAdapter.sol   ERC-4626-shaped wrapper, peg + TVL health
├── interfaces/                  Mezo-surface interfaces (BO, TM, PriceFeed, MUSD)
└── libs/PolicyLib.sol           policy hash + validation
test/
├── HelmBase.t.sol               shared deploy fixture
├── HelmPolicyRegistry.t.sol     9 tests
├── HelmCircuitBreaker.t.sol     8 tests
├── HelmExecutor.t.sol          11 tests
├── invariant/                   8 properties (architecture §5.5)
└── mocks/                       MockMUSD, MockPriceFeed, MockTroveManager,
                                 MockBorrowerOperations, MockSavingsVault, MockPegReporter
script/Deploy.s.sol              chain-agnostic deploy with mocks-on/mocks-off modes
```

## Commands

```bash
forge install                                                              # one-time
forge test                                                                 # unit + invariants
FOUNDRY_INVARIANT_RUNS=40 FOUNDRY_INVARIANT_DEPTH=1250 forge test          # 40 × 50k

# deploy
PRIVATE_KEY=0x... USE_MOCKS=true \
  forge script script/Deploy.s.sol:Deploy --rpc-url $RPC --broadcast --legacy
```

## The six invariants

`test/invariant/HelmInvariants.t.sol` mirrors architecture.md §5.5:

1. `invariant_deployedWithinCap` — total deployed ≤ minted × `maxDeployedBps`
2. `invariant_perVenueWithinCap` — any single venue ≤ minted × `maxPerVenueBps`
3. `invariant_icrOrBreaker` — ICR ≥ minICR-ε after the keeper has reacted at the current price
4. `invariant_trippedMeansNoDeploy` — when tripped, deployed == 0
5. `invariant_onlyOwnerResets` — breaker.executor is immutable; only owner can reset
6. `invariant_noFundsAtSink` — no funds reach addresses outside `allowedVenues`

Plus `invariant_fundAccounting` (sanity) and `invariant_callSummary` (telemetry).

All eight pass at 40 runs × 50,000 calls.

## Verifying contracts on Mezo Explorer

Mezo's explorer uses Blockscout. After a broadcast, run:

```bash
forge verify-contract \
  --verifier blockscout \
  --verifier-url https://explorer.test.mezo.org/api \
  $ADDRESS \
  src/HelmPolicyRegistry.sol:HelmPolicyRegistry
```

Repeat for each of the four Helm contracts.
