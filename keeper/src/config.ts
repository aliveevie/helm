import "dotenv/config";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import type { Address } from "viem";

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

export type Config = {
  rpcUrls: string[];
  keeperPrivateKey: `0x${string}`;
  deployment: Deployment;
  managedUsers: Address[];
  databaseUrl: string | undefined;
  tickIntervalMs: number;
};

function required(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`missing env ${name}`);
  return v;
}

export function loadConfig(): Config {
  const rpcUrls = required("RPC_URLS")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);

  const depPath = resolve(process.cwd(), required("DEPLOYMENTS_FILE"));
  const deployment = JSON.parse(readFileSync(depPath, "utf8")) as Deployment;

  const managedUsers = required("MANAGED_USERS")
    .split(",")
    .map((s) => s.trim().toLowerCase() as Address)
    .filter(Boolean);

  return {
    rpcUrls,
    keeperPrivateKey: required("KEEPER_PRIVATE_KEY") as `0x${string}`,
    deployment,
    managedUsers,
    databaseUrl: process.env.DATABASE_URL || undefined,
    tickIntervalMs: Number(process.env.TICK_INTERVAL_S ?? 30) * 1000,
  };
}
