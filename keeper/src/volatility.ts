/**
 * Rolling 1-hour realized volatility of BTC, expressed in basis points.
 *
 * We sample the PriceFeed every keeper tick, store (timestamp, price) points, and compute
 * the stddev of log-returns across the last hour of samples. This is the number the
 * executor's policy compares `volatilityCircuitBps` against.
 *
 * On a cold start (<3 samples) we return 0 — the breaker threshold lives on the policy,
 * so 0 is conservative (won't trip).
 */

export type PricePoint = { t: number; price: bigint };

const WINDOW_MS = 60 * 60 * 1000;

export class VolatilityTracker {
  private points: PricePoint[] = [];

  push(t: number, price: bigint) {
    if (price === 0n) return;
    this.points.push({ t, price });
    const cutoff = t - WINDOW_MS;
    while (this.points.length > 0 && this.points[0]!.t < cutoff) this.points.shift();
  }

  /** Realized vol over the stored window, annualised-irrelevant — expressed in bps. */
  computeBps(): number {
    if (this.points.length < 3) return 0;
    const returns: number[] = [];
    for (let i = 1; i < this.points.length; i++) {
      const p0 = Number(this.points[i - 1]!.price) / 1e18;
      const p1 = Number(this.points[i]!.price) / 1e18;
      if (p0 <= 0 || p1 <= 0) continue;
      returns.push(Math.log(p1 / p0));
    }
    if (returns.length < 2) return 0;
    const mean = returns.reduce((a, b) => a + b, 0) / returns.length;
    const variance =
      returns.reduce((s, r) => s + (r - mean) * (r - mean), 0) / (returns.length - 1);
    const stddev = Math.sqrt(variance);
    // Stddev of log-returns over the window ≈ realized vol. Convert to bps.
    return Math.round(stddev * 10_000);
  }

  size(): number {
    return this.points.length;
  }
}
