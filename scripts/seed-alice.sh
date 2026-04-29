#!/usr/bin/env bash
# Seed alice (anvil account 0) with a trove, mint MUSD, sign her policy via cast,
# initialize the executor, and deposit idle. Drives the keeper end-to-end without
# the frontend.
#
# usage: bash scripts/seed-alice.sh [DEPLOYMENTS_JSON]

set -euo pipefail

RPC="${RPC:-http://127.0.0.1:8545}"
DEP="${1:-contracts/deployments/31611.json}"

# Defaults to anvil account 0; override ALICE_PK to use a different signer (e.g. on testnet).
ALICE_PK="${ALICE_PK:-0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80}"
ALICE="$(cast wallet address --private-key "$ALICE_PK")"
echo "alice: $ALICE"

REGISTRY=$(jq -r .registry "$DEP")
EXECUTOR=$(jq -r .executor "$DEP")
ADAPTER=$(jq -r .adapter "$DEP")
MUSD=$(jq -r .musd "$DEP")
TM=$(jq -r .troveManager "$DEP")
CHAIN=$(jq -r .chainId "$DEP")

COLL="1000000000000000000"          # 1 BTC
DEBT="20000000000000000000000"      # 20,000 MUSD

echo "→ seeding trove (coll=1 BTC, debt=20k MUSD)"
cast send "$TM" "setTrove(address,uint256,uint256)" "$ALICE" "$COLL" "$DEBT" \
  --private-key "$ALICE_PK" --rpc-url "$RPC" >/dev/null

echo "→ minting MUSD to alice"
cast send "$MUSD" "mint(address,uint256)" "$ALICE" "$DEBT" \
  --private-key "$ALICE_PK" --rpc-url "$RPC" >/dev/null

NONCE=$(cast call "$REGISTRY" "nonces(address)(uint256)" "$ALICE" --rpc-url "$RPC")
DEADLINE=$(($(date +%s) + 3600))

echo "→ signing risk policy (balanced tier)"
DOMAIN="{\"name\":\"Helm\",\"version\":\"1\",\"chainId\":$CHAIN,\"verifyingContract\":\"$REGISTRY\"}"
TYPED="{
  \"domain\":$DOMAIN,
  \"primaryType\":\"RiskPolicy\",
  \"types\":{
    \"EIP712Domain\":[
      {\"name\":\"name\",\"type\":\"string\"},
      {\"name\":\"version\",\"type\":\"string\"},
      {\"name\":\"chainId\",\"type\":\"uint256\"},
      {\"name\":\"verifyingContract\",\"type\":\"address\"}
    ],
    \"RiskPolicy\":[
      {\"name\":\"owner\",\"type\":\"address\"},
      {\"name\":\"targetICR\",\"type\":\"uint256\"},
      {\"name\":\"minICR\",\"type\":\"uint256\"},
      {\"name\":\"maxDeployedBps\",\"type\":\"uint256\"},
      {\"name\":\"allowedVenues\",\"type\":\"address[]\"},
      {\"name\":\"maxPerVenueBps\",\"type\":\"uint256\"},
      {\"name\":\"volatilityCircuitBps\",\"type\":\"uint256\"},
      {\"name\":\"venueHealthFloor\",\"type\":\"uint256\"},
      {\"name\":\"nonce\",\"type\":\"uint256\"},
      {\"name\":\"deadline\",\"type\":\"uint256\"}
    ]
  },
  \"message\":{
    \"owner\":\"$ALICE\",
    \"targetICR\":\"2500000000000000000\",
    \"minICR\":\"1600000000000000000\",
    \"maxDeployedBps\":\"7500\",
    \"allowedVenues\":[\"$ADAPTER\"],
    \"maxPerVenueBps\":\"7500\",
    \"volatilityCircuitBps\":\"1500\",
    \"venueHealthFloor\":\"700000000000000000\",
    \"nonce\":\"$NONCE\",
    \"deadline\":\"$DEADLINE\"
  }
}"
SIG=$(cast wallet sign --private-key "$ALICE_PK" --data "$TYPED")

echo "→ submitting setPolicy"
cast send "$REGISTRY" \
  "setPolicy((address,uint256,uint256,uint256,address[],uint256,uint256,uint256,uint256,uint256),bytes)" \
  "($ALICE,2500000000000000000,1600000000000000000,7500,[$ADAPTER],7500,1500,700000000000000000,$NONCE,$DEADLINE)" \
  "$SIG" \
  --private-key "$ALICE_PK" --rpc-url "$RPC" >/dev/null

echo "→ initializing executor"
cast send "$EXECUTOR" "initialize()" --private-key "$ALICE_PK" --rpc-url "$RPC" >/dev/null

echo "→ approving executor for MUSD"
cast send "$MUSD" "approve(address,uint256)" "$EXECUTOR" "$DEBT" \
  --private-key "$ALICE_PK" --rpc-url "$RPC" >/dev/null

echo "→ depositing 20,000 MUSD as idle"
cast send "$EXECUTOR" "depositIdle(uint256)" "$DEBT" \
  --private-key "$ALICE_PK" --rpc-url "$RPC" >/dev/null

echo "✓ alice ready. account state:"
cast call "$EXECUTOR" "accounts(address)(bool,uint64,uint64,uint256)" "$ALICE" --rpc-url "$RPC"
