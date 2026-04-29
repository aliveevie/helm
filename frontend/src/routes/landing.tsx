import { Link } from "react-router-dom";
import { Anchor, ArrowRight, Shield, Zap, Activity } from "lucide-react";

export function Landing() {
  return (
    <div className="min-h-screen flex flex-col">
      <header className="h-14 border-b border-border flex items-center px-6">
        <Link to="/" className="flex items-center gap-2">
          <Anchor size={18} className="text-primary" />
          <span className="font-semibold tracking-tight">Helm</span>
        </Link>
      </header>
      <div className="flex-1 flex items-center justify-center px-6">
        <div className="max-w-2xl text-center">
          <span className="chip text-accent border-accent/30 bg-accent/10 mb-6">
            Bitcoin Track · Mezo Hackathon
          </span>
          <h1 className="text-5xl font-semibold tracking-tight leading-tight">
            Autonomous MUSD risk manager for your Mezo Trove.
          </h1>
          <p className="mt-4 text-muted text-lg leading-relaxed">
            Sign one policy. Helm keeps your position within bounds, deploys idle MUSD,
            and defends against liquidation and venue-level exploits — without another
            signature from you.
          </p>
          <div className="mt-8 flex items-center justify-center gap-3">
            <Link to="/setup" className="btn btn-primary">
              Get started <ArrowRight size={14} />
            </Link>
            <a
              href="https://github.com/mezo-org"
              target="_blank"
              rel="noreferrer"
              className="btn"
            >
              Read the docs
            </a>
          </div>
          <div className="mt-16 grid grid-cols-3 gap-6 text-left">
            <Feature
              Icon={Shield}
              title="Signed policy"
              sub="A single EIP-712 typed-data signature bounds everything the keeper can do."
            />
            <Feature
              Icon={Zap}
              title="Circuit breaker"
              sub="Three signals — BTC volatility, venue health, trove ICR — trigger a full unwind."
            />
            <Feature
              Icon={Activity}
              title="Reconstructible"
              sub="Every keeper action emits an on-chain event tagged with your policy hash."
            />
          </div>
        </div>
      </div>
    </div>
  );
}

function Feature({ Icon, title, sub }: { Icon: typeof Shield; title: string; sub: string }) {
  return (
    <div>
      <div className="h-9 w-9 rounded-md bg-surface border border-border flex items-center justify-center text-primary">
        <Icon size={16} />
      </div>
      <h3 className="mt-3 font-semibold text-fg">{title}</h3>
      <p className="text-sm text-muted mt-1">{sub}</p>
    </div>
  );
}
