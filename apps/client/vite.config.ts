import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    port: 5174,
    proxy: {
      "/metrics-socket": { target: "ws://127.0.0.1:4000", ws: true },
      "/admin/api": { target: "http://127.0.0.1:4000" },
    },
  },
});
