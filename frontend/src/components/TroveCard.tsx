import { Card, CardTitle, Field } from "./ui/Card";
import { fmtBtc, fmtMUSD, fmtPct, WAD } from "@/lib/format";

export function TroveCard({ coll, debt, icr, minICR }: { coll: bigint; debt: bigint; icr: bigint; minICR: bigint }) {
  const hasTrove = coll > 0n || debt > 0n;
  const distToLiq =
    hasTrove && icr > minICR ? ((icr - minICR) * 10000n) / WAD : 0n;

  return (
    <Card>
      <CardTitle>Trove</CardTitle>
      {hasTrove ? (
        <div className="grid grid-cols-2 gap-4">
          <Field label="Collateral">{fmtBtc(coll)} BTC</Field>
          <Field label="Debt">{fmtMUSD(debt)} MUSD</Field>
          <Field label="ICR">{fmtPct(icr)}</Field>
          <Field label="Distance to liq.">
            {distToLiq > 0n ? `+${(Number(distToLiq) / 100).toFixed(2)}%` : "—"}
          </Field>
        </div>
      ) : (
        <p className="text-sm text-muted">No Trove detected for this wallet on the active network.</p>
      )}
    </Card>
  );
}
