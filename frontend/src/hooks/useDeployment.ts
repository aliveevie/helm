import { useQuery } from "@tanstack/react-query";
import { usePublicClient } from "wagmi";
import type { Address } from "viem";

import { deployment, executorAbi, breakerAbi } from "@/lib/contracts";

export type DeploymentState = {
  active: boolean;
  idleMUSD: bigint;
  deployedMUSD: bigint;
  tripped: boolean;
  reason: number;
  signal: bigint;
  trippedAt: number;
};

export function useHelmDeployment(user: Address | undefined) {
  const publicClient = usePublicClient();

  return useQuery({
    queryKey: ["deployment", user],
    enabled: Boolean(user && publicClient),
    refetchInterval: 15_000,
    queryFn: async (): Promise<DeploymentState> => {
      if (!user || !publicClient) throw new Error("no client");
      const [accountRaw, deployed, breakerState] = await Promise.all([
        publicClient.readContract({
          address: deployment.executor,
          abi: executorAbi,
          functionName: "accounts",
          args: [user],
        }),
        publicClient.readContract({
          address: deployment.executor,
          abi: executorAbi,
          functionName: "deployedMUSDOf",
          args: [user],
        }) as Promise<bigint>,
        publicClient.readContract({
          address: deployment.breaker,
          abi: breakerAbi,
          functionName: "stateOf",
          args: [user],
        }) as Promise<{
          tripped: boolean;
          trippedAt: bigint;
          reason: number;
          signal: bigint;
          lastVolTs: bigint;
          lastHealthTs: bigint;
          lastIcrTs: bigint;
        }>,
      ]);
      // viem returns an object when ABI outputs are named; tuple otherwise. Handle both.
      const arr = accountRaw as unknown as readonly [boolean, bigint, bigint, bigint] | undefined;
      const obj = accountRaw as unknown as
        | { active: boolean; linkedAt: bigint; lastTickAt: bigint; idleMUSD: bigint }
        | undefined;
      const active = Array.isArray(arr) ? arr[0] : Boolean(obj?.active);
      const idleMUSD = Array.isArray(arr) ? arr[3] : obj?.idleMUSD ?? 0n;
      return {
        active,
        idleMUSD,
        deployedMUSD: deployed,
        tripped: breakerState.tripped,
        reason: breakerState.reason,
        signal: breakerState.signal,
        trippedAt: Number(breakerState.trippedAt),
      };
    },
  });
}
