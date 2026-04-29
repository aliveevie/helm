import { useQuery } from "@tanstack/react-query";
import { usePublicClient } from "wagmi";
import type { AbiEvent, Address, Log } from "viem";

import { deployment, executorAbi } from "@/lib/contracts";

export type ActivityItem = {
  txHash: string;
  blockNumber: bigint;
  state: number;
  icr: bigint;
  deployedMUSD: bigint;
  mintedMUSD: bigint;
  breakerTripped: boolean;
};

/**
 * Reads the last ~5000 blocks of Ticked events for the user. On mainnet this would be
 * backed by a Goldsky subgraph or a custom indexer (see architecture.md §8); direct RPC
 * log queries are fine for the hackathon testnet.
 */
export function useActivity(user: Address | undefined) {
  const publicClient = usePublicClient();

  return useQuery({
    queryKey: ["activity", user],
    enabled: Boolean(user && publicClient),
    refetchInterval: 15_000,
    queryFn: async (): Promise<ActivityItem[]> => {
      if (!user || !publicClient) throw new Error("no client");
      const latest = await publicClient.getBlockNumber();
      const from = latest > 5000n ? latest - 5000n : 0n;
      const tickedEvent = executorAbi.find(
        (e) => e.type === "event" && "name" in e && e.name === "Ticked",
      ) as AbiEvent;
      const logs = (await publicClient.getLogs({
        address: deployment.executor,
        event: tickedEvent,
        args: { owner: user } as Record<string, unknown>,
        fromBlock: from,
        toBlock: "latest",
      })) as (Log & { args: Record<string, unknown> })[];

      return logs
        .map((l) => {
          const a = l.args as Record<string, unknown>;
          return {
            txHash: l.transactionHash ?? "",
            blockNumber: l.blockNumber ?? 0n,
            state: Number(a.state ?? 0),
            icr: BigInt((a.icr as bigint | string | undefined) ?? 0n),
            deployedMUSD: BigInt((a.deployedMUSD as bigint | string | undefined) ?? 0n),
            mintedMUSD: BigInt((a.mintedMUSD as bigint | string | undefined) ?? 0n),
            breakerTripped: Boolean(a.breakerTripped),
          };
        })
        .reverse();
    },
  });
}
