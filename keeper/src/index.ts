import pino from "pino";
import { loadConfig } from "./config.js";
import { makeClients } from "./rpc.js";
import { openSink } from "./db.js";
import { Keeper } from "./tick.js";

const log = pino({
  level: process.env.LOG_LEVEL ?? "info",
  transport: process.env.NODE_ENV === "production" ? undefined : { target: "pino-pretty" },
});

async function main() {
  const cfg = loadConfig();
  log.info({ chain: cfg.deployment.chainId, users: cfg.managedUsers.length }, "keeper starting");

  const { publicClient, walletClient } = makeClients(cfg);
  const sink = await openSink(cfg.databaseUrl, "keeper.log");
  const keeper = new Keeper(publicClient, walletClient, cfg.deployment, cfg.managedUsers, sink, log);

  const shutdown = async () => {
    log.info("keeper shutting down");
    await sink.close();
    process.exit(0);
  };
  process.on("SIGINT", shutdown);
  process.on("SIGTERM", shutdown);

  // Run one immediate tick, then loop on interval.
  await keeper.tickOnce().catch((e) => log.error({ err: (e as Error).message }, "initial tick failed"));
  setInterval(() => {
    keeper.tickOnce().catch((e) => log.error({ err: (e as Error).message }, "tick failed"));
  }, cfg.tickIntervalMs);
}

main().catch((e) => {
  log.fatal({ err: (e as Error).message, stack: (e as Error).stack }, "keeper crashed");
  process.exit(1);
});
