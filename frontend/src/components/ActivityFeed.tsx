import { Card, CardTitle } from "./ui/Card";
import { fmtPct, fmtMUSD, shortHash } from "@/lib/format";
import type { ActivityItem } from "@/hooks/useActivity";

const stateLabel = ["Healthy", "Rebalance", "Defend", "Circuit break"];
const stateTone: Record<number, string> = {
  0: "text-ok",
  1: "text-primary",
  2: "text-warn",
  3: "text-accent",
};

export function ActivityFeed({ items }: { items: ActivityItem[] }) {
  return (
    <Card>
      <CardTitle>Activity</CardTitle>
      {items.length === 0 ? (
        <p className="text-sm text-muted">No keeper actions yet. Helm ticks every 30 seconds.</p>
      ) : (
        <ul className="flex flex-col divide-y divide-border -my-3">
          {items.slice(0, 20).map((item) => (
            <li key={item.txHash} className="py-3 flex items-center gap-4 text-sm">
              <span className={`w-24 font-medium ${stateTone[item.state] ?? "text-fg"}`}>{stateLabel[item.state]}</span>
              <span className="text-muted mono" data-num>
                ICR {fmtPct(item.icr)}
              </span>
              <span className="text-muted mono" data-num>
                {fmtMUSD(item.deployedMUSD)} MUSD deployed
              </span>
              <span className="flex-1" />
              <span className="text-muted mono text-xs">block {item.blockNumber.toString()}</span>
              <span className="text-muted mono text-xs">{shortHash(item.txHash)}</span>
            </li>
          ))}
        </ul>
      )}
    </Card>
  );
}
