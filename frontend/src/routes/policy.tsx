import { useEffect, useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import { useAccount, usePublicClient, useWalletClient } from "wagmi";
import { FileSignature } from "lucide-react";

import { Button } from "@/components/ui/Button";
import { Card, CardTitle } from "@/components/ui/Card";
import { deployment, registryAbi } from "@/lib/contracts";
import { typedDataFor, type RiskPolicy } from "@/lib/eip712";
import { fmtPct, fmtBps } from "@/lib/format";
import { usePolicy } from "@/hooks/usePolicy";

type Field = {
  key: keyof Omit<RiskPolicy, "owner" | "allowedVenues" | "nonce" | "deadline">;
  label: string;
  hint: string;
  scale: "wad" | "bps";
};

const fields: Field[] = [
  { key: "targetICR", label: "Target ICR", hint: "Where Helm aims when rebalancing", scale: "wad" },
  { key: "minICR", label: "Min ICR", hint: "Floor — breach triggers DEFEND or breaker", scale: "wad" },
  { key: "maxDeployedBps", label: "Max deployed", hint: "% of minted MUSD allowed deployed", scale: "bps" },
  { key: "maxPerVenueBps", label: "Max per venue", hint: "Concentration cap per venue", scale: "bps" },
  { key: "volatilityCircuitBps", label: "Volatility circuit", hint: "1h realized vol threshold", scale: "bps" },
  { key: "venueHealthFloor", label: "Venue health floor", hint: "Minimum acceptable health score", scale: "wad" },
];

function fromInput(scale: Field["scale"], v: string): bigint {
  if (scale === "wad") {
    const n = Number(v) / 100; // input is "%"
    return BigInt(Math.round(n * 1e18));
  }
  const n = Number(v); // input is "%"
  return BigInt(Math.round(n * 100));
}

function toInput(scale: Field["scale"], v: bigint): string {
  if (scale === "wad") return ((Number(v) / 1e18) * 100).toFixed(2);
  return (Number(v) / 100).toFixed(2);
}

export function PolicyEditor() {
  const { address, isConnected } = useAccount();
  const publicClient = usePublicClient();
  const { data: wallet } = useWalletClient();
  const policy = usePolicy(address);
  const nav = useNavigate();

  const [form, setForm] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);

  useEffect(() => {
    if (!policy.data?.has) return;
    const p = policy.data.policy;
    const f: Record<string, string> = {};
    for (const fld of fields) f[fld.key] = toInput(fld.scale, p[fld.key]);
    setForm(f);
  }, [policy.data?.has]);

  const ready = useMemo(() => fields.every((f) => form[f.key] !== undefined && form[f.key] !== ""), [form]);

  async function save() {
    if (!address || !wallet || !publicClient || !policy.data) return;
    setBusy(true);
    setErr(null);
    try {
      const next: RiskPolicy = {
        owner: address,
        allowedVenues: policy.data.has ? policy.data.policy.allowedVenues : [deployment.adapter],
        targetICR: fromInput("wad", form.targetICR ?? "0"),
        minICR: fromInput("wad", form.minICR ?? "0"),
        maxDeployedBps: fromInput("bps", form.maxDeployedBps ?? "0"),
        maxPerVenueBps: fromInput("bps", form.maxPerVenueBps ?? "0"),
        volatilityCircuitBps: fromInput("bps", form.volatilityCircuitBps ?? "0"),
        venueHealthFloor: fromInput("wad", form.venueHealthFloor ?? "0"),
        nonce: policy.data.nonce,
        deadline: BigInt(Math.floor(Date.now() / 1000) + 60 * 60),
      };
      const typed = typedDataFor(deployment.chainId, deployment.registry, next);
      const sig = await wallet.signTypedData({ ...typed, account: address });
      const hash = await wallet.writeContract({
        address: deployment.registry,
        abi: registryAbi,
        functionName: "setPolicy",
        args: [next, sig],
      });
      await publicClient.waitForTransactionReceipt({ hash });
      await policy.refetch();
      nav("/dashboard");
    } catch (e) {
      setErr((e as Error).message);
    } finally {
      setBusy(false);
    }
  }

  if (!isConnected) {
    return <p className="text-muted">Connect a wallet to edit your policy.</p>;
  }
  if (!policy.data?.has) {
    return (
      <Card>
        <CardTitle>No policy yet</CardTitle>
        <p className="text-sm text-muted">Sign a policy via the Setup flow first.</p>
      </Card>
    );
  }

  const p = policy.data.policy;
  return (
    <div className="max-w-3xl mx-auto">
      <h1 className="text-2xl font-semibold mb-1">Policy editor</h1>
      <p className="text-muted text-sm mb-6">
        Re-signing replaces your active policy on the next block. Helm reads the live policy on every tick.
      </p>

      <Card>
        <CardTitle>Risk parameters</CardTitle>
        <div className="grid grid-cols-2 gap-x-6 gap-y-4">
          {fields.map((f) => (
            <label key={f.key} className="flex flex-col gap-1">
              <span className="label">{f.label}</span>
              <div className="flex gap-2 items-center">
                <input
                  className="input flex-1"
                  value={form[f.key] ?? ""}
                  onChange={(e) => setForm((s) => ({ ...s, [f.key]: e.target.value }))}
                />
                <span className="text-xs text-muted">%</span>
              </div>
              <span className="text-xs text-muted">
                {f.hint} · current {f.scale === "wad" ? fmtPct(p[f.key]) : fmtBps(p[f.key])}
              </span>
            </label>
          ))}
        </div>
        <div className="divider my-6" />
        <Button variant="primary" disabled={!ready || busy} onClick={save}>
          <FileSignature size={14} /> {busy ? "Signing…" : "Sign & save"}
        </Button>
        {err && <p className="text-danger text-sm mt-3">{err}</p>}
      </Card>
    </div>
  );
}
