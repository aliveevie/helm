import type { Config } from "tailwindcss";

export default {
  content: ["./index.html", "./src/**/*.{ts,tsx}"],
  theme: {
    extend: {
      colors: {
        bg: "#0B0D10",
        surface: "#14171C",
        surface2: "#191D23",
        border: "#1E2329",
        muted: "#8B949E",
        fg: "#E6EDF3",
        accent: "#F7931A",
        primary: "#00B8A3",
        danger: "#E5484D",
        ok: "#30A46C",
        warn: "#F5A524",
      },
      fontFamily: {
        sans: ["Inter", "system-ui", "sans-serif"],
        mono: ["JetBrains Mono", "ui-monospace", "monospace"],
      },
      boxShadow: {
        card: "0 1px 0 rgba(255,255,255,0.02) inset, 0 1px 2px rgba(0,0,0,0.4)",
      },
    },
  },
  plugins: [],
} satisfies Config;
