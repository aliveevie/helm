import { useEffect, useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { useAccount } from "wagmi";

import { StatusBanner } from "@/components/StatusBanner";
import { TroveCard } from "@/components/TroveCard";
import { DeploymentCard } from "@/components/DeploymentCard";
import { PolicyCard } from "@/components/PolicyCard";
import { IcrChart, type IcrPoint } from "@/components/IcrChart";
import { ActivityFeed } from "@/components/ActivityFeed";
import { Button } from "@/components/ui/Button";

import { useTrove } from "@/hooks/useTrove";
import { useHelmDeployment } from "@/hooks/useDeployment";
import { usePolicy } from "@/hooks/usePolicy";
import { useActivity } from "@/hooks/useActivity";

export function Dashboard() {
  const { address, isConnected } = useAccount();
  const trove = useTrove(address);
  const state = useHelmDeployment(address);
  const policy = usePolicy(address);
  const activity = useActivity(address);

  // Local ICR timeline for the chart — buffered from live reads so the demo has movement
  // even when the keeper hasn't emitted an event yet.
  const [icrHistory, setIcrHistory] = useState<IcrPoint[]>([]);
  useEffect(() => {
    if (!trove.data) return;
    const now = Date.now();
    const icrPct = Number(trove.data.icr) / 1e16;
    setIcrHistory((prev) => {
      const next = [...prev, { t: now, icr: icrPct }];
      const cutoff = now - 24 * 60 * 60 * 1000;
      return next.filter((p) => p.t >= cutoff).slice(-512);
    });
  }, [trove.data?.icr]);

  const status = useMemo(() => {
    if (!state.data?.active) return "inactive" as const;
    if (state.data.tripped) return "tripped" as const;
    if (policy.data?.has && trove.data) {
      // Watching if ICR is within 10% of minICR.
      const icr = trove.data.icr;
      const minICR = policy.data.policy.minICR;
      if (icr > 0n && minICR > 0n && icr < (minICR * 110n) / 100n) return "watching" as const;
    }
    return "healthy" as const;
  }, [state.data, policy.data, trove.data]);

  if (!isConnected) {
    return (
      <div className="flex flex-col items-center justify-center py-24">
        <p className="text-muted">Connect a wallet to see your Helm dashboard.</p>
      </div>
    );
  }

  if (policy.data && !policy.data.has) {
    return (
      <div className="max-w-lg mx-auto text-center py-16">
        <h1 className="text-2xl font-semibold">No policy signed yet</h1>
        <p className="text-muted mt-2 mb-6">
          Sign a Helm risk policy to activate autonomous management for this wallet.
        </p>
        <Link to="/setup">
          <Button variant="primary">Go to setup</Button>
        </Link>
      </div>
    );
  }

  const p = policy.data?.policy;

  return (
    <div className="flex flex-col gap-4">
      <StatusBanner
        status={status}
        reason={state.data?.reason}
        signal={state.data?.signal}
        trippedAt={state.data?.trippedAt}
      />
      <div className="grid md:grid-cols-2 gap-4">
        <TroveCard
          coll={trove.data?.coll ?? 0n}
          debt={trove.data?.debt ?? 0n}
          icr={trove.data?.icr ?? 0n}
          minICR={p?.minICR ?? 0n}
        />
        <DeploymentCard
          active={Boolean(state.data?.active)}
          idleMUSD={state.data?.idleMUSD ?? 0n}
          deployedMUSD={state.data?.deployedMUSD ?? 0n}
        />
      </div>
      <div className="grid md:grid-cols-[2fr_1fr] gap-4">
        <IcrChart
          data={icrHistory}
          minIcrPct={p ? Number(p.minICR) / 1e16 : 150}
          mcrPct={110}
        />
        {p && <PolicyCard policy={p} />}
      </div>
      <ActivityFeed items={activity.data ?? []} />
    </div>
  );
}
