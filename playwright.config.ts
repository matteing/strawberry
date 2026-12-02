import { defineConfig } from "@playwright/test";
export default defineConfig({
  testDir: "apps/jamos/tests",
  use: {
    baseURL: "http://127.0.0.1:4187",
    channel: process.env.JAMOS_BROWSER_CHANNEL || undefined,
  },
  webServer: {
    command:
      "npm run dev -w @strawberry/jamos -- --host 127.0.0.1 --port 4187 --strictPort",
    url: "http://127.0.0.1:4187",
    reuseExistingServer: !process.env.CI,
  },
});
