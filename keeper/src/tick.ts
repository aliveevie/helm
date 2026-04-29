import type { Address, PublicClient, WalletClient } from "viem";
import { BaseError } from "viem";
import type { Logger } from "pino";

import { executorAbi, priceFeedAbi, breakerAbi } from "./abis.js";
import type { Deployment } from "./config.js";
import { VolatilityTracker } from "./volatility.js";
import type { Sink, TickRecord } from "./db.js";

export class Keeper {
  private readonly trackers = new Map<Address, VolatilityTracker>();

  constructor(
    private readonly publicClient: PublicClient,
    private readonly walletClient: WalletClient,
    private readonly deployment: Deployment,
    private readonly managed: Address[],
    private readonly sink: Sink,
    private readonly log: Logger,
  ) {
    for (const u of managed) this.trackers.set(u, new VolatilityTracker());
  }

  async tickOnce(): Promise<void> {
    const price = (await this.publicClient.readContract({
      address: this.deployment.priceFeed,
      abi: priceFeedAbi,
      functionName: "lastGoodPrice",
    })) as bigint;
    const now = Date.now();

    await Promise.all(this.managed.map((u) => this.tickUser(u, price, now)));
  }

  private async tickUser(user: Address, price: bigint, now: number): Promise<void> {
    const tracker = this.trackers.get(user)!;
    tracker.push(now, price);
    const volBps = BigInt(tracker.computeBps());

    const accountRaw = await this.publicClient.readContract({
      address: this.deployment.executor,
      abi: executorAbi,
      functionName: "accounts",
      args: [user],
    });
    // viem returns an object when ABI outputs are named; tuple otherwise. Handle both.
    const arr = accountRaw as unknown as readonly [boolean, bigint, bigint, bigint] | undefined;
    const obj = accountRaw as unknown as
      | { active: boolean; linkedAt: bigint; lastTickAt: bigint; idleMUSD: bigint }
      | undefined;
    const active = Array.isArray(arr) ? arr[0] : obj?.active;
    const lastTickAtBn = Array.isArray(arr) ? arr[2] : obj?.lastTickAt ?? 0n;
    if (!active) {
      this.log.debug({ user }, "user not active, skipping");
      return;
    }
    const lastTickAt = Number(lastTickAtBn);
    const [minInterval, latestBlock] = await Promise.all([
      this.publicClient.readContract({
        address: this.deployment.executor,
        abi: executorAbi,
        functionName: "MIN_TICK_INTERVAL",
      }) as Promise<bigint>,
      this.publicClient.getBlock({ blockTag: "latest" }),
    ]);
    const blockTs = Number(latestBlock.timestamp);
    if (lastTickAt + Number(minInterval) > blockTs) {
      this.log.debug(
        { user, lastTickAt, minInterval: Number(minInterval), blockTs },
        "too soon since last tick (block time)",
      );
      return;
    }

    try {
      const { request, result } = await this.publicClient.simulateContract({
        address: this.deployment.executor,
        abi: executorAbi,
        functionName: "tick",
        args: [user, volBps],
        account: this.walletClient.account!,
      });
      const tripped = (await this.publicClient.readContract({
        address: this.deployment.breaker,
        abi: breakerAbi,
        functionName: "isTripped",
        args: [user],
      })) as boolean;

      const report = result as {
        state: number;
        icr: bigint;
        deployedMUSD: bigint;
        mintedMUSD: bigint;
        venueHealthMin: bigint;
        volatilityBps: bigint;
        breakerTripped: boolean;
      };

      // Skip the tx if nothing needs to change — record the snapshot so the dashboard sees
      // status, but avoid burning gas. States: 0=HEALTHY, 1=REBALANCE, 2=DEFEND, 3=CIRCUIT_BREAK.
      const noopHealthy = report.state === 0 && !tripped;
      const noopTripped = tripped && report.deployedMUSD === 0n;
      if (noopHealthy || noopTripped) {
        await this.record(user, now, report, null, undefined);
        return;
      }

      // Mezo Testnet's eth_estimateGas under-counts on the first call. Estimate explicitly
      // and double it as a safety margin — gas is BTC-priced and ticks consume <1M anyway.
      const estimated = await this.publicClient.estimateContractGas({
        address: this.deployment.executor,
        abi: executorAbi,
        functionName: "tick",
        args: [user, volBps],
        account: this.walletClient.account!,
      });
      const gasLimit = estimated * 2n;
      const hash = await this.walletClient.writeContract({ ...request, gas: gasLimit });
      const receipt = await this.publicClient.waitForTransactionReceipt({ hash });
      if (receipt.status !== "success") {
        await this.record(user, now, report, hash, "on-chain revert");
        this.log.warn({ user, hash, gasUsed: receipt.gasUsed.toString() }, "tick reverted on-chain");
        return;
      }
      await this.record(user, now, report, hash, undefined);
      this.log.info(
        { user, state: report.state, icr: report.icr.toString(), hash },
        "tick landed",
      );
    } catch (err) {
      const message = err instanceof BaseError ? err.shortMessage : (err as Error).message;
      this.log.warn({ user, err: message }, "tick failed");
      await this.record(user, now, null, null, message);
    }
  }

  private async record(
    user: Address,
    now: number,
    report: {
      state: number;
      icr: bigint;
      deployedMUSD: bigint;
      mintedMUSD: bigint;
      venueHealthMin: bigint;
      volatilityBps: bigint;
      breakerTripped: boolean;
    } | null,
    txHash: string | null,
    error: string | undefined,
  ) {
    const r: TickRecord = {
      user,
      at: now,
      state: report?.state ?? -1,
      icr: (report?.icr ?? 0n).toString(),
      deployedMUSD: (report?.deployedMUSD ?? 0n).toString(),
      mintedMUSD: (report?.mintedMUSD ?? 0n).toString(),
      venueHealthMin: (report?.venueHealthMin ?? 0n).toString(),
      volatilityBps: (report?.volatilityBps ?? 0n).toString(),
      breakerTripped: report?.breakerTripped ?? false,
      txHash,
      error,
    };
    await this.sink.record(r);
  }
}
