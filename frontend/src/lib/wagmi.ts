import { http, createConfig } from "wagmi";
import { injected } from "wagmi/connectors";
import { anvil, mezoMainnet, mezoTestnet } from "./chains";

// @mezo-org/passport would swap in here once the package is pinned — its API is a
// RainbowKit connector list, which drops into `connectors` identically.
export const wagmiConfig = createConfig({
  chains: [mezoTestnet, mezoMainnet, anvil],
  connectors: [injected({ shimDisconnect: true })],
  transports: {
    [mezoTestnet.id]: http(),
    [mezoMainnet.id]: http(),
    [anvil.id]: http(import.meta.env.VITE_RPC_URL ?? "http://127.0.0.1:8545"),
  },
  ssr: false,
});

declare module "wagmi" {
  interface Register {
    config: typeof wagmiConfig;
  }
}
