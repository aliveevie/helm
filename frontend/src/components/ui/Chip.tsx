import type { HTMLAttributes } from "react";
import { cn } from "@/lib/utils";

type Tone = "ok" | "warn" | "danger" | "muted" | "accent";

export function Chip({
  tone = "muted",
  className,
  ...rest
}: HTMLAttributes<HTMLSpanElement> & { tone?: Tone }) {
  const tones: Record<Tone, string> = {
    ok: "text-ok border-ok/30 bg-ok/10",
    warn: "text-warn border-warn/30 bg-warn/10",
    danger: "text-danger border-danger/30 bg-danger/10",
    muted: "text-muted border-border bg-surface2",
    accent: "text-accent border-accent/30 bg-accent/10",
  };
  return <span className={cn("chip", tones[tone], className)} {...rest} />;
}
