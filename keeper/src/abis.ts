// Minimal ABI fragments. Only the functions/events Helm's keeper reads or writes.

export const executorAbi = [
  {
    type: "function",
    name: "tick",
    stateMutability: "nonpayable",
    inputs: [
      { name: "user", type: "address" },
      { name: "volatilityBps", type: "uint256" },
    ],
    outputs: [
      {
        type: "tuple",
        components: [
          { name: "state", type: "uint8" },
          { name: "icr", type: "uint256" },
          { name: "deployedMUSD", type: "uint256" },
          { name: "mintedMUSD", type: "uint256" },
          { name: "venueHealthMin", type: "uint256" },
          { name: "volatilityBps", type: "uint256" },
          { name: "breakerTripped", type: "bool" },
        ],
      },
    ],
  },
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
    name: "MIN_TICK_INTERVAL",
    stateMutability: "view",
    inputs: [],
    outputs: [{ type: "uint256" }],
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
      { name: "state", type: "uint8", indexed: false },
      { name: "icr", type: "uint256", indexed: false },
      { name: "deployedMUSD", type: "uint256", indexed: false },
      { name: "mintedMUSD", type: "uint256", indexed: false },
      { name: "venueHealthMin", type: "uint256", indexed: false },
      { name: "volatilityBps", type: "uint256", indexed: false },
      { name: "breakerTripped", type: "bool", indexed: false },
    ],
  },
] as const;

export const priceFeedAbi = [
  { type: "function", name: "lastGoodPrice", stateMutability: "view", inputs: [], outputs: [{ type: "uint256" }] },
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
    name: "getTroveDebt",
    stateMutability: "view",
    inputs: [{ name: "borrower", type: "address" }],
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
] as const;

export const adapterAbi = [
  { type: "function", name: "healthScore", stateMutability: "view", inputs: [], outputs: [{ type: "uint256" }] },
] as const;
