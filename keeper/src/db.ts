import { appendFile } from "node:fs/promises";
import { Pool } from "pg";

export type TickRecord = {
  user: string;
  at: number;
  state: number;
  icr: string;
  deployedMUSD: string;
  mintedMUSD: string;
  venueHealthMin: string;
  volatilityBps: string;
  breakerTripped: boolean;
  txHash: string | null;
  error?: string;
};

export interface Sink {
  record(r: TickRecord): Promise<void>;
  close(): Promise<void>;
}

class JsonlSink implements Sink {
  constructor(private readonly path: string) {}
  async record(r: TickRecord): Promise<void> {
    await appendFile(this.path, JSON.stringify(r) + "\n");
  }
  async close() {}
}

class PostgresSink implements Sink {
  constructor(private readonly pool: Pool) {}

  static async init(url: string): Promise<PostgresSink> {
    const pool = new Pool({ connectionString: url });
    await pool.query(`
      create table if not exists helm_ticks (
        id bigserial primary key,
        user_address text not null,
        at bigint not null,
        state int not null,
        icr numeric not null,
        deployed_musd numeric not null,
        minted_musd numeric not null,
        venue_health_min numeric not null,
        volatility_bps numeric not null,
        breaker_tripped boolean not null,
        tx_hash text,
        error text
      );
      create index if not exists helm_ticks_user_at on helm_ticks (user_address, at desc);
    `);
    return new PostgresSink(pool);
  }

  async record(r: TickRecord): Promise<void> {
    await this.pool.query(
      `insert into helm_ticks
        (user_address, at, state, icr, deployed_musd, minted_musd, venue_health_min, volatility_bps, breaker_tripped, tx_hash, error)
       values ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)`,
      [
        r.user,
        r.at,
        r.state,
        r.icr,
        r.deployedMUSD,
        r.mintedMUSD,
        r.venueHealthMin,
        r.volatilityBps,
        r.breakerTripped,
        r.txHash,
        r.error ?? null,
      ],
    );
  }

  async close() {
    await this.pool.end();
  }
}

export async function openSink(databaseUrl: string | undefined, fallbackPath: string): Promise<Sink> {
  if (databaseUrl) return PostgresSink.init(databaseUrl);
  return new JsonlSink(fallbackPath);
}
