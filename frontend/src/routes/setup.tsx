import { useState } from "react";
import { useNavigate } from "react-router-dom";
import { useAccount, useConnect, usePublicClient, useWalletClient } from "wagmi";
import { Check, Wallet, FileSignature, Play } from "lucide-react";

import { Button } from "@/components/ui/Button";
import { Card, CardTitle } from "@/components/ui/Card";
import { deployment, registryAbi, executorAbi, erc20Abi } from "@/lib/contracts";
import { tierPresets, typedDataFor, type RiskPolicy, type Tier } from "@/lib/eip712";
import { parseMUSD, fmtMUSD, fmtBps, fmtPct } from "@/lib/format";
import { useTrove } from "@/hooks/useTrove";
import { usePolicy } from "@/hooks/usePolicy";

export function Setup() {
  const { address, isConnected } = useAccount();
  const { connect, connectors } = useConnect();
  const publicClient = usePublicClient();
  const { data: wallet } = useWalletClient();
  const nav = useNavigate();

  const trove = useTrove(address);
  const policy = usePolicy(address);

  const [tier, setTier] = useState<Tier>("balanced");
  const [deposit, setDeposit] = useState("1000");
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);

  const steps: { key: string; title: string; done: boolean }[] = [
    { key: "connect", title: "Connect wallet", done: isConnected },
    {
      key: "trove",
      title: "Mezo Trove detected",
      done: Boolean(trove.data && (trove.data.coll > 0n || trove.data.debt > 0n)),
    },
    { key: "policy", title: "Sign policy & initialize", done: Boolean(policy.data?.has) },
  ];

  async function signAndInitialize() {
    if (!address || !wallet || !publicClient) return;
    setBusy(true);
    setErr(null);
    try {
      const nonce = policy.data?.nonce ?? 0n;
      const deadline = BigInt(Math.floor(Date.now() / 1000) + 60 * 60);
      const preset = tierPresets[tier];
      const riskPolicy: RiskPolicy = {
        owner: address,
        allowedVenues: [deployment.adapter],
        nonce,
        deadline,
        ...preset,
      };
      const typed = typedDataFor(deployment.chainId, deployment.registry, riskPolicy);
      const signature = await wallet.signTypedData({ ...typed, account: address });

      const setPolicyHash = await wallet.writeContract({
        address: deployment.registry,
        abi: registryAbi,
        functionName: "setPolicy",
        args: [riskPolicy, signature],
      });
      await publicClient.waitForTransactionReceipt({ hash: setPolicyHash });

      const initHash = await wallet.writeContract({
        address: deployment.executor,
        abi: executorAbi,
        functionName: "initialize",
      });
      await publicClient.waitForTransactionReceipt({ hash: initHash });

      // Approve + deposit idle.
      const depAmt = parseMUSD(deposit || "0");
      if (depAmt > 0n) {
        const apprHash = await wallet.writeContract({
          address: deployment.musd,
          abi: erc20Abi,
          functionName: "approve",
          args: [deployment.executor, depAmt],
        });
        await publicClient.waitForTransactionReceipt({ hash: apprHash });
        const depHash = await wallet.writeContract({
          address: deployment.executor,
          abi: executorAbi,
          functionName: "depositIdle",
          args: [depAmt],
        });
        await publicClient.waitForTransactionReceipt({ hash: depHash });
      }

      nav("/dashboard");
    } catch (e) {
      setErr((e as Error).message);
    } finally {
      setBusy(false);
    }
  }

  async function seedDemoTrove() {
    if (!address || !wallet || !publicClient) return;
    setBusy(true);
    setErr(null);
    try {
      const coll = 1_000000000000000000n; // 1 BTC
      const debt = 20_000_000000000000000000n; // 20,000 MUSD
      const setTroveHash = await wallet.writeContract({
        address: deployment.troveManager,
        abi: [
          {
            type: "function",
            name: "setTrove",
            stateMutability: "nonpayable",
            inputs: [
              { name: "borrower", type: "address" },
              { name: "coll", type: "uint256" },
              { name: "debt", type: "uint256" },
            ],
            outputs: [],
          },
        ] as const,
        functionName: "setTrove",
        args: [address, coll, debt],
      });
      await publicClient.waitForTransactionReceipt({ hash: setTroveHash });
      const mintHash = await wallet.writeContract({
        address: deployment.musd,
        abi: [
          {
            type: "function",
            name: "mint",
            stateMutability: "nonpayable",
            inputs: [
              { name: "to", type: "address" },
              { name: "amount", type: "uint256" },
            ],
            outputs: [],
          },
        ] as const,
        functionName: "mint",
        args: [address, debt],
      });
      await publicClient.waitForTransactionReceipt({ hash: mintHash });
      await trove.refetch();
    } catch (e) {
      setErr((e as Error).message);
    } finally {
      setBusy(false);
    }
  }

  const preset = tierPresets[tier];

  return (
    <div className="max-w-2xl mx-auto">
      <h1 className="text-2xl font-semibold mb-1">Setup</h1>
      <p className="text-muted text-sm mb-8">Three steps to hand the wheel to Helm.</p>

      <ol className="flex flex-col gap-3 mb-8">
        {steps.map((s, i) => (
          <li
            key={s.key}
            className={
              "flex items-center gap-3 p-3 rounded-md border " +
              (s.done ? "border-ok/30 bg-ok/5" : "border-border bg-surface")
            }
          >
            <span
              className={
                "h-6 w-6 rounded-full flex items-center justify-center text-xs mono " +
                (s.done ? "bg-ok/20 text-ok" : "bg-surface2 text-muted")
              }
            >
              {s.done ? <Check size={12} /> : i + 1}
            </span>
            <span className={s.done ? "text-fg" : "text-muted"}>{s.title}</span>
          </li>
        ))}
      </ol>

      {!isConnected && (
        <Card>
          <CardTitle>Connect a wallet</CardTitle>
          <p className="text-sm text-muted mb-4">
            Helm supports any EVM wallet. On mainnet we'll route through Mezo Passport for Bitcoin-wallet support.
          </p>
          <Button variant="primary" onClick={() => connectors[0] && connect({ connector: connectors[0] })}>
            <Wallet size={14} /> Connect
          </Button>
        </Card>
      )}

      {isConnected && !(trove.data && trove.data.coll > 0n) && (
        <Card>
          <CardTitle>Open or import a Trove</CardTitle>
          <p className="text-sm text-muted mb-4">
            On mainnet we'd redirect to Mezo's borrow UI. For local testing, seed a demo Trove with 1 BTC
            collateral / 20,000 MUSD debt against the running mocks.
          </p>
          <Button onClick={seedDemoTrove} disabled={busy}>
            <Play size={14} /> Seed demo Trove
          </Button>
        </Card>
      )}

      {isConnected && trove.data && trove.data.coll > 0n && !policy.data?.has && (
        <Card>
          <CardTitle>Pick a risk tier</CardTitle>
          <div className="grid grid-cols-3 gap-2 mb-6">
            {(["conservative", "balanced", "aggressive"] as Tier[]).map((t) => (
              <button
                key={t}
                onClick={() => setTier(t)}
                className={
                  "text-left p-3 rounded-md border transition-colors " +
                  (tier === t ? "border-primary/50 bg-primary/5" : "border-border hover:border-border/80")
                }
              >
                <div className="text-fg font-medium capitalize">{t}</div>
                <div className="text-xs text-muted mt-1">
                  target {fmtPct(tierPresets[t].targetICR)} · deploy {fmtBps(tierPresets[t].maxDeployedBps)}
                </div>
              </button>
            ))}
          </div>
          <div className="grid grid-cols-3 gap-4 text-sm mb-6">
            <div>
              <div className="label">Min ICR</div>
              <div className="mono" data-num>
                {fmtPct(preset.minICR)}
              </div>
            </div>
            <div>
              <div className="label">Vol. circuit</div>
              <div className="mono" data-num>
                {fmtBps(preset.volatilityCircuitBps)}
              </div>
            </div>
            <div>
              <div className="label">Health floor</div>
              <div className="mono" data-num>
                {fmtPct(preset.venueHealthFloor)}
              </div>
            </div>
          </div>
          <label className="flex flex-col gap-1 mb-4">
            <span className="label">Initial MUSD to manage</span>
            <input className="input w-40" value={deposit} onChange={(e) => setDeposit(e.target.value)} />
            <span className="text-xs text-muted">
              Balance will be pulled from your wallet after you approve. Available:{" "}
              {trove.data?.debt ? fmtMUSD(trove.data.debt) : "—"} MUSD minted on Trove.
            </span>
          </label>
          <Button variant="primary" onClick={signAndInitialize} disabled={busy}>
            <FileSignature size={14} /> {busy ? "Signing…" : "Sign policy & activate"}
          </Button>
          {err && <p className="text-danger text-sm mt-3">{err}</p>}
        </Card>
      )}
    </div>
  );
}
