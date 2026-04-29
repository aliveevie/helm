import type { Address, Hex } from "viem";

export type RiskPolicy = {
  owner: Address;
  targetICR: bigint;
  minICR: bigint;
  maxDeployedBps: bigint;
  allowedVenues: Address[];
  maxPerVenueBps: bigint;
  volatilityCircuitBps: bigint;
  venueHealthFloor: bigint;
  nonce: bigint;
  deadline: bigint;
};

export const policyTypes = {
  RiskPolicy: [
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
} as const;

export function buildDomain(chainId: number, verifyingContract: Address) {
  return {
    name: "Helm",
    version: "1",
    chainId,
    verifyingContract,
  } as const;
}

export type TypedDataArgs = {
  domain: ReturnType<typeof buildDomain>;
  types: typeof policyTypes;
  primaryType: "RiskPolicy";
  message: RiskPolicy;
};

export function typedDataFor(chainId: number, verifyingContract: Address, policy: RiskPolicy): TypedDataArgs {
  return {
    domain: buildDomain(chainId, verifyingContract),
    types: policyTypes,
    primaryType: "RiskPolicy",
    message: policy,
  };
}

// Preset tiers. Values match the architecture doc's Conservative/Balanced/Aggressive framing.
export type Tier = "conservative" | "balanced" | "aggressive";

export const tierPresets: Record<Tier, Omit<RiskPolicy, "owner" | "allowedVenues" | "nonce" | "deadline">> = {
  conservative: {
    targetICR: 3_000000000000000000n,
    minICR: 1_800000000000000000n,
    maxDeployedBps: 5000n,
    maxPerVenueBps: 5000n,
    volatilityCircuitBps: 800n,
    venueHealthFloor: 850000000000000000n,
  },
  balanced: {
    targetICR: 2_500000000000000000n,
    minICR: 1_600000000000000000n,
    maxDeployedBps: 7500n,
    maxPerVenueBps: 7500n,
    volatilityCircuitBps: 1500n,
    venueHealthFloor: 700000000000000000n,
  },
  aggressive: {
    targetICR: 2_000000000000000000n,
    minICR: 1_500000000000000000n,
    maxDeployedBps: 9000n,
    maxPerVenueBps: 10000n,
    volatilityCircuitBps: 2500n,
    venueHealthFloor: 500000000000000000n,
  },
};

export type Signature = Hex;
