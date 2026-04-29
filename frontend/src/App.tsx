import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { WagmiProvider } from "wagmi";
import { BrowserRouter, Routes, Route } from "react-router-dom";

import { wagmiConfig } from "@/lib/wagmi";
import { AppShell } from "@/components/AppShell";
import { Landing } from "@/routes/landing";
import { Setup } from "@/routes/setup";
import { Dashboard } from "@/routes/dashboard";
import { PolicyEditor } from "@/routes/policy";
import { Unwind } from "@/routes/unwind";

const queryClient = new QueryClient({
  defaultOptions: { queries: { staleTime: 10_000 } },
});

export default function App() {
  return (
    <WagmiProvider config={wagmiConfig}>
      <QueryClientProvider client={queryClient}>
        <BrowserRouter>
          <Routes>
            <Route path="/" element={<Landing />} />
            <Route element={<AppShell />}>
              <Route path="/setup" element={<Setup />} />
              <Route path="/dashboard" element={<Dashboard />} />
              <Route path="/policy" element={<PolicyEditor />} />
              <Route path="/unwind" element={<Unwind />} />
            </Route>
          </Routes>
        </BrowserRouter>
      </QueryClientProvider>
    </WagmiProvider>
  );
}
