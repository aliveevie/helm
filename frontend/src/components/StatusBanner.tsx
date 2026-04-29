import { Shield, AlertTriangle, Activity, Ban } from "lucide-react";
import { Chip } from "./ui/Chip";

type Status = "healthy" | "watching" | "tripped" | "inactive";

const reasonLabels = ["None", "Volatility", "Venue health", "ICR"];

export function StatusBanner({
  status,
  reason,
  signal,
  trippedAt,
}: {
  status: Status;
  reason?: number;
  signal?: bigint;
  trippedAt?: number;
}) {
  const cfg = {
    healthy: { tone: "ok" as const, Icon: Shield, label: "Healthy", sub: "All signals nominal." },
    watching: { tone: "warn" as const, Icon: Activity, label: "Watching", sub: "Within policy but approaching a threshold." },
    tripped: { tone: "accent" as const, Icon: AlertTriangle, label: "Circuit breaker tripped", sub: reason != null ? `Reason: ${reasonLabels[reason]}` : "" },
    inactive: { tone: "muted" as const, Icon: Ban, label: "Inactive", sub: "Helm is not managing this wallet." },
  }[status];

  const { Icon } = cfg;

  return (
    <div className="card flex items-center gap-4">
      <div
        className={
          "h-10 w-10 rounded-md flex items-center justify-center " +
          (status === "healthy"
            ? "bg-ok/10 text-ok"
            : status === "watching"
            ? "bg-warn/10 text-warn"
            : status === "tripped"
            ? "bg-accent/10 text-accent"
            : "bg-surface2 text-muted")
        }
      >
        <Icon size={18} />
      </div>
      <div className="flex-1">
        <div className="flex items-center gap-2">
          <span className="font-semibold text-fg">{cfg.label}</span>
          <Chip tone={cfg.tone}>{status.toUpperCase()}</Chip>
        </div>
        <p className="text-sm text-muted mt-0.5">{cfg.sub}</p>
      </div>
      {status === "tripped" && signal !== undefined && signal > 0n ? (
        <div className="text-right">
          <div className="label">Signal</div>
          <div className="mono text-sm text-fg" data-num>
            {signal.toString()}
          </div>
          {trippedAt ? (
            <div className="text-xs text-muted">
              {new Date(trippedAt * 1000).toLocaleTimeString()}
            </div>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}
