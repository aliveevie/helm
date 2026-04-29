import { Card, CardTitle, Field } from "./ui/Card";
import { fmtMUSD } from "@/lib/format";

export function DeploymentCard({
  active,
  idleMUSD,
  deployedMUSD,
  venueName = "MUSD Savings Vault",
}: {
  active: boolean;
  idleMUSD: bigint;
  deployedMUSD: bigint;
  venueName?: string;
}) {
  const total = idleMUSD + deployedMUSD;
  return (
    <Card>
      <CardTitle>Deployment</CardTitle>
      {active ? (
        <>
          <div className="grid grid-cols-3 gap-4">
            <Field label="Total managed">{fmtMUSD(total)} MUSD</Field>
            <Field label="Deployed">{fmtMUSD(deployedMUSD)} MUSD</Field>
            <Field label="Idle">{fmtMUSD(idleMUSD)} MUSD</Field>
          </div>
          <div className="divider my-4" />
          <div className="flex items-center justify-between text-sm">
            <span className="text-muted">{venueName}</span>
            <span className="mono" data-num>
              {fmtMUSD(deployedMUSD)} MUSD
            </span>
          </div>
        </>
      ) : (
        <p className="text-sm text-muted">
          Not yet initialized with Helm. Sign a policy and initialize on the Setup page.
        </p>
      )}
    </Card>
  );
}
