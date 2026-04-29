import { Link } from "react-router-dom";
import { Settings2 } from "lucide-react";
import { Card, CardTitle, Field } from "./ui/Card";
import { fmtPct, fmtBps } from "@/lib/format";
import type { RiskPolicy } from "@/lib/eip712";

export function PolicyCard({ policy, tierName }: { policy: RiskPolicy; tierName?: string }) {
  return (
    <Card>
      <div className="flex items-center justify-between mb-4">
        <CardTitle className="mb-0">Policy {tierName ? `· ${tierName}` : ""}</CardTitle>
        <Link to="/policy" className="btn btn-ghost h-8 px-2 text-xs">
          <Settings2 size={14} /> Modify
        </Link>
      </div>
      <div className="grid grid-cols-2 gap-4">
        <Field label="Target ICR">{fmtPct(policy.targetICR)}</Field>
        <Field label="Min ICR">{fmtPct(policy.minICR)}</Field>
        <Field label="Max deployed">{fmtBps(policy.maxDeployedBps)}</Field>
        <Field label="Max per venue">{fmtBps(policy.maxPerVenueBps)}</Field>
        <Field label="Vol. circuit">{fmtBps(policy.volatilityCircuitBps)}</Field>
        <Field label="Health floor">{fmtPct(policy.venueHealthFloor)}</Field>
      </div>
    </Card>
  );
}
