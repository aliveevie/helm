import { useQuery } from "@tanstack/react-query";
import { usePublicClient } from "wagmi";
import type { Address } from "viem";

import { deployment, troveManagerAbi, priceFeedAbi } from "@/lib/contracts";

export type TroveState = {
  coll: bigint;
  debt: bigint;
  price: bigint;
  icr: bigint;
};

export function useTrove(user: Address | undefined) {
  const publicClient = usePublicClient();

  return useQuery({
    queryKey: ["trove", user],
    enabled: Boolean(user && publicClient),
    refetchInterval: 15_000,
    queryFn: async (): Promise<TroveState> => {
      if (!user || !publicClient) throw new Error("no client");
      const [coll, debt, price] = await Promise.all([
        publicClient.readContract({
          address: deployment.troveManager,
          abi: troveManagerAbi,
          functionName: "getTroveColl",
          args: [user],
        }) as Promise<bigint>,
        publicClient.readContract({
          address: deployment.troveManager,
          abi: troveManagerAbi,
          functionName: "getTroveDebt",
          args: [user],
        }) as Promise<bigint>,
        publicClient.readContract({
          address: deployment.priceFeed,
          abi: priceFeedAbi,
          functionName: "lastGoodPrice",
        }) as Promise<bigint>,
      ]);
      const icr = (await publicClient.readContract({
        address: deployment.troveManager,
        abi: troveManagerAbi,
        functionName: "getCurrentICR",
        args: [user, price],
      })) as bigint;
      return { coll, debt, price, icr };
    },
  });
}
