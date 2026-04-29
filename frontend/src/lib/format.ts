export const WAD = 10n ** 18n;

export function fmtWad(v: bigint, digits = 2, wad = WAD): string {
  const neg = v < 0n;
  const abs = neg ? -v : v;
  const whole = abs / wad;
  const fracFull = abs % wad;
  const pad = wad.toString().length - 1;
  const fracStr = fracFull.toString().padStart(pad, "0").slice(0, digits);
  return (neg ? "-" : "") + whole.toString() + (digits > 0 ? "." + fracStr : "");
}

export function fmtBtc(v: bigint): string {
  return fmtWad(v, 8);
}

export function fmtMUSD(v: bigint): string {
  return fmtWad(v, 2);
}

export function fmtPct(wadRatio: bigint): string {
  const scaled = (wadRatio * 10000n) / WAD;
  const whole = scaled / 100n;
  const frac = (scaled % 100n).toString().padStart(2, "0");
  return `${whole}.${frac}%`;
}

export function fmtBps(bps: bigint | number): string {
  const n = typeof bps === "bigint" ? Number(bps) : bps;
  return `${(n / 100).toFixed(2)}%`;
}

export function shortHash(hash: string, chars = 6): string {
  if (hash.length <= chars * 2 + 2) return hash;
  return `${hash.slice(0, chars + 2)}…${hash.slice(-chars)}`;
}

export function shortAddr(addr: string): string {
  return shortHash(addr, 4);
}

export function parseMUSD(input: string): bigint {
  const [whole, frac = ""] = input.split(".");
  const padded = (frac + "0".repeat(18)).slice(0, 18);
  return BigInt(whole || "0") * WAD + BigInt(padded || "0");
}
