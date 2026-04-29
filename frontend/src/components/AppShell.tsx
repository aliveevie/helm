import { Link, NavLink, Outlet, useNavigate } from "react-router-dom";
import { useAccount, useConnect, useDisconnect } from "wagmi";
import { Anchor, LogOut } from "lucide-react";
import { Button } from "./ui/Button";
import { shortAddr } from "@/lib/format";
import { cn } from "@/lib/utils";

export function AppShell() {
  const { address, isConnected, connector } = useAccount();
  const { connect, connectors } = useConnect();
  const { disconnect } = useDisconnect();
  const nav = useNavigate();

  return (
    <div className="min-h-screen flex flex-col">
      <header className="h-14 border-b border-border flex items-center px-6 gap-6">
        <Link to="/dashboard" className="flex items-center gap-2 text-fg">
          <Anchor size={18} className="text-primary" />
          <span className="font-semibold tracking-tight">Helm</span>
        </Link>
        <nav className="flex gap-1 text-sm">
          {[
            ["/dashboard", "Dashboard"],
            ["/policy", "Policy"],
            ["/unwind", "Unwind"],
          ].map(([href, label]) => (
            <NavLink
              key={href}
              to={href}
              className={({ isActive }) =>
                cn(
                  "px-3 h-9 flex items-center rounded-md transition-colors",
                  isActive ? "bg-surface text-fg" : "text-muted hover:text-fg",
                )
              }
            >
              {label}
            </NavLink>
          ))}
        </nav>
        <div className="flex-1" />
        {isConnected ? (
          <div className="flex items-center gap-3">
            <span className="mono text-sm text-muted">{shortAddr(address ?? "")}</span>
            <span className="text-xs text-muted">via {connector?.name}</span>
            <Button variant="ghost" onClick={() => disconnect()} aria-label="Disconnect">
              <LogOut size={14} />
            </Button>
          </div>
        ) : (
          <Button
            variant="primary"
            onClick={() => {
              const connector = connectors[0];
              if (connector) connect({ connector });
              else nav("/setup");
            }}
          >
            Connect
          </Button>
        )}
      </header>
      <main className="flex-1 px-6 py-8 max-w-6xl mx-auto w-full">
        <Outlet />
      </main>
    </div>
  );
}
