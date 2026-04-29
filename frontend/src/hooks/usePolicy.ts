import { useQuery } from "@tanstack/react-query";
import { usePublicClient } from "wagmi";
import type { Address } from "viem";

import { deployment, registryAbi } from "@/lib/contracts";
import type { RiskPolicy } from "@/lib/eip712";

export function usePolicy(user: Address | undefined) {
  const publicClient = usePublicClient();

  return useQuery({
    queryKey: ["policy", user],
    enabled: Boolean(user && publicClient),
    refetchInterval: 15_000,
    queryFn: async (): Promise<{ has: boolean; policy: RiskPolicy; nonce: bigint }> => {
      if (!user || !publicClient) throw new Error("no client");
      const [has, policy, nonce] = await Promise.all([
        publicClient.readContract({
          address: deployment.registry,
          abi: registryAbi,
          functionName: "hasPolicy",
          args: [user],
        }) as Promise<boolean>,
        publicClient.readContract({
          address: deployment.registry,
          abi: registryAbi,
          functionName: "getPolicy",
          args: [user],
        }) as Promise<RiskPolicy>,
        publicClient.readContract({
          address: deployment.registry,
          abi: registryAbi,
          functionName: "nonces",
          args: [user],
        }) as Promise<bigint>,
      ]);
      return { has, policy, nonce };
    },
  });
}
