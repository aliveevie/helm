import type { Address } from "viem";
import deployments from "../deployments.json";

export type Deployment = {
  registry: Address;
  executor: Address;
  breaker: Address;
  adapter: Address;
  musd: Address;
  borrowerOps: Address;
  troveManager: Address;
  priceFeed: Address;
  vault: Address;
  chainId: number;
};

export const deployment = deployments as Deployment;

export const registryAbi = [
  {
    type: "function",
    name: "setPolicy",
    stateMutability: "nonpayable",
    inputs: [
      {
        name: "policy",
        type: "tuple",
        components: [
          { name: "owner", type: "address" },
          { name: "targetICR", type: "uint256" },
          { name: "minICR", type: "uint256" },
          { name: "maxDeployedBps", type: "uint256" },
          { name: "allowedVenues", type: "address[]" },
          { name: "maxPerVenueBps", type: "uint256" },
          { name: "volatilityCircuitBps", type: "uint256" },
          { name: "venueHealthFloor", type: "uint256" },
          { name: "nonce", type: "uint256" },
          { name: "deadline", type: "uint256" },
        ],
      },
      { name: "signature", type: "bytes" },
    ],
    outputs: [],
  },
  {
    type: "function",
    name: "revokePolicy",
    stateMutability: "nonpayable",
    inputs: [],
    outputs: [],
  },
  {
    type: "function",
    name: "nonces",
    stateMutability: "view",
    inputs: [{ name: "", type: "address" }],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "hasPolicy",
    stateMutability: "view",
    inputs: [{ name: "owner", type: "address" }],
    outputs: [{ type: "bool" }],
  },
  {
    type: "function",
    name: "getPolicy",
    stateMutability: "view",
    inputs: [{ name: "owner", type: "address" }],
    outputs: [
      {
        type: "tuple",
        components: [
          { name: "owner", type: "address" },
          { name: "targetICR", type: "uint256" },
          { name: "minICR", type: "uint256" },
          { name: "maxDeployedBps", type: "uint256" },
          { name: "allowedVenues", type: "address[]" },
          { name: "maxPerVenueBps", type: "uint256" },
          { name: "volatilityCircuitBps", type: "uint256" },
          { name: "venueHealthFloor", type: "uint256" },
          { name: "nonce", type: "uint256" },
          { name: "deadline", type: "uint256" },
        ],
      },
    ],
  },
] as const;

export const executorAbi = [
  { type: "function", name: "initialize", stateMutability: "nonpayable", inputs: [], outputs: [] },
  {
    type: "function",
    name: "depositIdle",
    stateMutability: "nonpayable",
    inputs: [{ name: "amount", type: "uint256" }],
    outputs: [],
  },
  {
    type: "function",
    name: "withdrawIdle",
    stateMutability: "nonpayable",
    inputs: [{ name: "amount", type: "uint256" }],
    outputs: [],
  },
  { type: "function", name: "emergencyUnwind", stateMutability: "nonpayable", inputs: [], outputs: [] },
  { type: "function", name: "revokeHelm", stateMutability: "nonpayable", inputs: [], outputs: [] },
  {
    type: "function",
    name: "accounts",
    stateMutability: "view",
    inputs: [{ name: "", type: "address" }],
    outputs: [
      { name: "active", type: "bool" },
      { name: "linkedAt", type: "uint64" },
      { name: "lastTickAt", type: "uint64" },
      { name: "idleMUSD", type: "uint256" },
    ],
  },
  {
    type: "function",
    name: "deployedMUSDOf",
    stateMutability: "view",
    inputs: [{ name: "user", type: "address" }],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "event",
    name: "Ticked",
    inputs: [
      { name: "owner", type: "address", indexed: true },
      { name: "state", type: "uint8" },
      { name: "icr", type: "uint256" },
      { name: "deployedMUSD", type: "uint256" },
      { name: "mintedMUSD", type: "uint256" },
      { name: "venueHealthMin", type: "uint256" },
      { name: "volatilityBps", type: "uint256" },
      { name: "breakerTripped", type: "bool" },
    ],
  },
] as const;

export const troveManagerAbi = [
  {
    type: "function",
    name: "getCurrentICR",
    stateMutability: "view",
    inputs: [
      { name: "borrower", type: "address" },
      { name: "price", type: "uint256" },
    ],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "getTroveColl",
    stateMutability: "view",
    inputs: [{ name: "borrower", type: "address" }],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "getTroveDebt",
    stateMutability: "view",
    inputs: [{ name: "borrower", type: "address" }],
    outputs: [{ type: "uint256" }],
  },
] as const;

export const priceFeedAbi = [
  { type: "function", name: "lastGoodPrice", stateMutability: "view", inputs: [], outputs: [{ type: "uint256" }] },
] as const;

export const erc20Abi = [
  {
    type: "function",
    name: "balanceOf",
    stateMutability: "view",
    inputs: [{ name: "account", type: "address" }],
    outputs: [{ type: "uint256" }],
  },
  {
    type: "function",
    name: "approve",
    stateMutability: "nonpayable",
    inputs: [
      { name: "spender", type: "address" },
      { name: "amount", type: "uint256" },
    ],
    outputs: [{ type: "bool" }],
  },
  {
    type: "function",
    name: "allowance",
    stateMutability: "view",
    inputs: [
      { name: "owner", type: "address" },
      { name: "spender", type: "address" },
    ],
    outputs: [{ type: "uint256" }],
  },
] as const;

export const breakerAbi = [
  {
    type: "function",
    name: "isTripped",
    stateMutability: "view",
    inputs: [{ name: "user", type: "address" }],
    outputs: [{ type: "bool" }],
  },
  {
    type: "function",
    name: "stateOf",
    stateMutability: "view",
    inputs: [{ name: "user", type: "address" }],
    outputs: [
      {
        type: "tuple",
        components: [
          { name: "tripped", type: "bool" },
          { name: "trippedAt", type: "uint64" },
          { name: "reason", type: "uint8" },
          { name: "signal", type: "uint256" },
          { name: "lastVolTs", type: "uint64" },
          { name: "lastHealthTs", type: "uint64" },
          { name: "lastIcrTs", type: "uint64" },
        ],
      },
    ],
  },
  { type: "function", name: "reset", stateMutability: "nonpayable", inputs: [], outputs: [] },
] as const;
