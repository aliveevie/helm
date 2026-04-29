import { useState } from "react";
import { useNavigate } from "react-router-dom";
import { useAccount, usePublicClient, useWalletClient } from "wagmi";
import { ShieldOff, RotateCcw, AlertTriangle } from "lucide-react";

import { Button } from "@/components/ui/Button";
import { Card, CardTitle } from "@/components/ui/Card";
import { deployment, executorAbi, breakerAbi } from "@/lib/contracts";
import { fmtMUSD } from "@/lib/format";
import { useHelmDeployment } from "@/hooks/useDeployment";

export function Unwind() {
  const { address, isConnected } = useAccount();
  const publicClient = usePublicClient();
  const { data: wallet } = useWalletClient();
  const state = useHelmDeployment(address);
  const nav = useNavigate();

  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);

  async function call(name: "emergencyUnwind" | "revokeHelm" | "reset") {
    if (!address || !wallet || !publicClient) return;
    setBusy(name);
    setErr(null);
    try {
      const target = name === "reset" ? deployment.breaker : deployment.executor;
      const abi = name === "reset" ? breakerAbi : executorAbi;
      const fnName = name === "reset" ? "reset" : name;
      const hash = await wallet.writeContract({
        address: target,
        abi,
        functionName: fnName as never,
        args: [] as never,
      });
      await publicClient.waitForTransactionReceipt({ hash });
      await state.refetch();
      if (name === "revokeHelm") nav("/setup");
    } catch (e) {
      setErr((e as Error).message);
    } finally {
      setBusy(null);
    }
  }

  if (!isConnected) return <p className="text-muted">Connect a wallet first.</p>;

  const total = (state.data?.idleMUSD ?? 0n) + (state.data?.deployedMUSD ?? 0n);

  return (
    <div className="max-w-2xl mx-auto">
      <h1 className="text-2xl font-semibold mb-1">Unwind</h1>
      <p className="text-muted text-sm mb-6">Manual overrides. All callable only by the policy owner.</p>

      <Card>
        <CardTitle>Emergency unwind</CardTitle>
        <p className="text-sm text-muted mb-4">
          Withdraws every venue position back to idle, then transfers all idle MUSD to your wallet. Helm stays
          active; you can deposit again later.
        </p>
        <div className="grid grid-cols-2 gap-4 mb-4 text-sm">
          <div>
            <div className="label">Currently managed</div>
            <div className="mono" data-num>
              {fmtMUSD(total)} MUSD
            </div>
          </div>
          <div>
            <div className="label">Of which deployed</div>
            <div className="mono" data-num>
              {fmtMUSD(state.data?.deployedMUSD ?? 0n)} MUSD
            </div>
          </div>
        </div>
        <Button variant="danger" disabled={busy !== null || total === 0n} onClick={() => call("emergencyUnwind")}>
          <AlertTriangle size={14} /> {busy === "emergencyUnwind" ? "Unwinding…" : "Emergency unwind"}
        </Button>
      </Card>

      <div className="h-3" />

      <Card>
        <CardTitle>Reset breaker</CardTitle>
        <p className="text-sm text-muted mb-4">
          Clears a tripped breaker. The next keeper tick will re-evaluate against your policy and act
          accordingly — there's no auto-redeploy until the underlying signal is healthy.
        </p>
        <Button disabled={busy !== null || !state.data?.tripped} onClick={() => call("reset")}>
          <RotateCcw size={14} /> {busy === "reset" ? "Resetting…" : "Reset breaker"}
        </Button>
      </Card>

      <div className="h-3" />

      <Card>
        <CardTitle>Revoke Helm</CardTitle>
        <p className="text-sm text-muted mb-4">
          Cancels Helm's authority over your wallet, returns all funds, and deactivates the account. To
          re-enable, you'd start over at Setup.
        </p>
        <Button variant="danger" disabled={busy !== null} onClick={() => call("revokeHelm")}>
          <ShieldOff size={14} /> {busy === "revokeHelm" ? "Revoking…" : "Revoke Helm"}
        </Button>
      </Card>

      {err && <p className="text-danger text-sm mt-4">{err}</p>}
    </div>
  );
}
