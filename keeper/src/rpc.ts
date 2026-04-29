import { createPublicClient, createWalletClient, http, fallback, type PublicClient, type WalletClient } from "viem";
import { privateKeyToAccount } from "viem/accounts";
import type { Config } from "./config.js";
import { chainFor } from "./chain.js";

export function makeClients(cfg: Config): { publicClient: PublicClient; walletClient: WalletClient } {
  const chain = chainFor(cfg.deployment.chainId);
  const transport = fallback(cfg.rpcUrls.map((url) => http(url, { retryCount: 3, timeout: 10_000 })));
  const account = privateKeyToAccount(cfg.keeperPrivateKey);
  const publicClient = createPublicClient({ chain, transport });
  const walletClient = createWalletClient({ chain, transport, account });
  return { publicClient, walletClient };
}
