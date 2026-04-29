import { Line, LineChart, ReferenceLine, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { Card, CardTitle } from "./ui/Card";

export type IcrPoint = { t: number; icr: number };

export function IcrChart({
  data,
  minIcrPct = 150,
  mcrPct = 110,
}: {
  data: IcrPoint[];
  minIcrPct?: number;
  mcrPct?: number;
}) {
  return (
    <Card className="h-[260px] flex flex-col">
      <CardTitle>ICR · last 24h</CardTitle>
      <div className="flex-1 min-h-0">
        <ResponsiveContainer width="100%" height="100%">
          <LineChart data={data} margin={{ top: 8, right: 8, left: -16, bottom: 8 }}>
            <XAxis
              dataKey="t"
              tickFormatter={(v: number) => new Date(v).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
              stroke="#4A5566"
              fontSize={11}
            />
            <YAxis domain={[mcrPct - 20, "auto"]} stroke="#4A5566" fontSize={11} tickFormatter={(v) => `${v}%`} />
            <Tooltip
              contentStyle={{ background: "#14171C", border: "1px solid #1E2329", fontSize: 12 }}
              formatter={(value: number) => [`${value.toFixed(2)}%`, "ICR"]}
              labelFormatter={(v) => new Date(v as number).toLocaleString()}
            />
            <ReferenceLine y={minIcrPct} stroke="#F5A524" strokeDasharray="4 4" label={{ value: "min ICR", fill: "#F5A524", fontSize: 10, position: "insideBottomRight" }} />
            <ReferenceLine y={mcrPct} stroke="#E5484D" strokeDasharray="4 4" label={{ value: "MCR", fill: "#E5484D", fontSize: 10, position: "insideBottomRight" }} />
            <Line type="monotone" dataKey="icr" stroke="#00B8A3" strokeWidth={2} dot={false} isAnimationActive={false} />
          </LineChart>
        </ResponsiveContainer>
      </div>
    </Card>
  );
}
