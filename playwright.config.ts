import { defineConfig } from "@playwright/test";

const galleryPort = Number(process.env.JAMOS_TEST_PORT || 4187);
const desktopPort = galleryPort + 1;
const origin = (port: number) => "http://127.0.0.1:" + port;
function server(script: string, port: number) {
  return {
    command:
      "npm run " +
      script +
      " -w @strawberry/client -- --host 127.0.0.1 --port " +
      port +
      " --strictPort",
    url: origin(port),
    reuseExistingServer: !process.env.CI,
  };
}
export default defineConfig({
  testDir: "apps/client/tests",
  use: { channel: process.env.JAMOS_BROWSER_CHANNEL || undefined },
  projects: [
    {
      name: "gallery",
      testMatch: "gallery.spec.ts",
      use: { baseURL: origin(galleryPort) },
    },
    {
      name: "desktop",
      testMatch: "desktop.spec.ts",
      use: { baseURL: origin(desktopPort) },
    },
  ],
  webServer: [server("dev:gallery", galleryPort), server("dev", desktopPort)],
});
