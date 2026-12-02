import { expect, test, type Page } from "@playwright/test";

async function strawberry(
  page: Page,
  initialUser: string | null,
  expiresAt: string | null = null,
  apps = ["mailbox"],
) {
  let user = initialUser;
  let readAt: string | null = null;
  let receipts = 0;
  const phrase = "Berries for " + (initialUser ?? "Ada");
  await page.route("**/admin/api/**", async (route) => {
    const path = new URL(route.request().url()).pathname;
    const method = route.request().method();

    if (path.endsWith("/session")) {
      if (method === "POST") {
        user = "Ada";
      }

      if (method === "DELETE") {
        user = null;
      }

      if (method !== "GET") {
        return route.fulfill({ status: 204 });
      }

      return route.fulfill({
        json: {
          user: user && { id: user, role: "regular", username: user },
          csrf: "fixture",
          expires_at: user ? expiresAt : null,
          apps: user ? apps : [],
        },
      });
    }

    if (!user) {
      return route.fulfill({ status: 401 });
    }

    if (path.endsWith("/events")) {
      return route.fulfill({
        contentType: "text/event-stream",
        body: "retry: 60000\n\n",
      });
    }

    const item = {
      id: "berry",
      phrase_text: phrase,
      sender_id: "Desk",
      recipient_id: user,
      sent_at: "2026-12-01T12:00:00Z",
      read_at: readAt,
    };

    if (path.endsWith("/messages")) {
      return route.fulfill({ json: { data: [item], next_cursor: null } });
    }

    if (path.endsWith("/read")) {
      if (method !== "PUT" || route.request().headers()["x-csrf-token"] !== "fixture") {
        return route.fulfill({ status: 403 });
      }

      receipts++;
      readAt = "2026-12-01T12:05:00Z";

      return route.fulfill({ json: { read_at: readAt } });
    }

    return route.fulfill({ json: item });
  });

  return {
    receiptCount: () => receipts,
    expire: () => {
      user = null;
    },
  };
}

test("sign-in restores a bookmarked message and logout removes private content", async ({
  page,
}) => {
  await strawberry(page, null);
  await page.goto("/mailbox/inbox/berry");
  const launcher = page.getByRole("navigation", { name: "Applications" });
  await expect(launcher).toHaveCount(0);
  await page.getByLabel("User name").fill("Ada");
  await page.getByLabel("Password").fill("sample");
  await page.getByRole("button", { name: "Log on", exact: true }).click();
  const detail = page.getByRole("article");
  await expect(detail.getByRole("heading")).toHaveText("Berries for Ada");
  await expect(detail.getByText("Read", { exact: true })).toBeVisible();
  await page.reload();
  await expect(detail.getByRole("heading")).toHaveText("Berries for Ada");
  await expect(launcher.getByRole("button", { name: "Log off" })).toHaveCount(0);
  const systemMenu = page.locator("summary").filter({ hasText: "JamOS" });
  await systemMenu.focus();
  await systemMenu.press("Enter");
  await page.keyboard.press("Tab");
  const logOff = page.getByRole("button", { name: "Log off" });
  await expect(logOff).toBeFocused();
  await logOff.press("Escape");
  await expect(systemMenu).toBeFocused();
  await systemMenu.click();
  await logOff.click();
  await expect(page.getByLabel("User name")).toBeVisible();
  await expect(launcher).toHaveCount(0);
  await page.goBack();
  await expect(page.getByLabel("User name")).toBeVisible();
  await expect(detail).toHaveCount(0);
});

test("listing an inbox is read-only until a recipient opens a message", async ({
  page,
}) => {
  const api = await strawberry(page, "Ada");
  await page.goto("/mailbox/inbox");
  const entry = page.getByRole("button", { name: "Berries for Ada Unread" });
  await expect(entry).toBeVisible();
  expect(api.receiptCount()).toBe(0);
  await entry.click();
  await expect(
    page.getByRole("article").getByText("Read", { exact: true }),
  ).toBeVisible();
  await expect(page.getByRole("button", { name: "Berries for Ada Read" })).toBeVisible();
});

test("expiry closes the private detail and preserves the bookmarked route", async ({
  page,
}) => {
  const start = new Date("2026-12-01T12:00:00Z");
  await page.clock.install({ time: start });
  const api = await strawberry(
    page,
    "Ada",
    new Date(start.getTime() + 60_000).toISOString(),
  );
  await page.goto("/mailbox/inbox/berry");
  await expect(
    page.getByRole("article").getByText("Read", { exact: true }),
  ).toBeVisible();
  api.expire();
  await page.clock.fastForward(60_001);
  await expect(page.getByLabel("User name")).toBeVisible();
  await expect(page.getByRole("article")).toHaveCount(0);
  await expect(page).toHaveURL(/\/mailbox\/inbox\/berry$/);
});

test("a message in the wrong folder cannot create a read receipt", async ({ page }) => {
  const api = await strawberry(page, "Ada");
  await page.goto("/mailbox/sent/berry");
  await expect(page.getByRole("alert")).toHaveText("Could not open this message.");
  await expect(page.getByRole("article")).toHaveCount(0);
  expect(api.receiptCount()).toBe(0);
});

test("the signed-in desktop stays empty until an app is opened", async ({ page }) => {
  await strawberry(page, "Ada");
  await page.goto("/");
  const mailbox = page.getByRole("button", { name: "Mailbox", exact: true });
  await expect(mailbox).toBeVisible();
  await expect(page.getByRole("main").getByRole("region")).toHaveCount(0);
  await mailbox.click();
  await expect(page.getByRole("heading", { name: "Mailbox" })).toBeVisible();
  await page.goBack();
  await expect(page.getByRole("main").getByRole("region")).toHaveCount(0);
});

test("an interrupted session refresh keeps the current desktop usable", async ({
  page,
}) => {
  await page.clock.install();
  await strawberry(page, "Ada");
  await page.goto("/");
  const mailbox = page.getByRole("button", { name: "Mailbox", exact: true });
  await expect(mailbox).toBeVisible();
  let failures = 0;
  await page.route("**/admin/api/session", async (route) => {
    failures++;
    await route.fulfill({ status: 503 });
  });
  await page.clock.runFor(6_000);
  await page.evaluate(() => window.dispatchEvent(new Event("online")));
  await expect.poll(() => failures).toBeGreaterThanOrEqual(2);
  await mailbox.click();
  await expect(page.getByRole("heading", { name: "Mailbox" })).toBeVisible();
  await expect(page.getByText("Could not reach Strawberry.")).toHaveCount(0);
});

test("Mailbox and Keychain keep independent window state", async ({ page }) => {
  await strawberry(page, "Ada", null, ["mailbox", "keys"]);
  await page.route("**/admin/api/keys", (route) =>
    route.fulfill({ json: { apps: [], keys: [], servers: [], commutes: [] } }),
  );
  await page.goto("/mailbox/inbox/berry");
  await expect(page.getByRole("article")).toContainText("Berries for Ada");
  const mail = page.getByRole("region", { name: "Mailbox", exact: true });
  const title = mail.getByRole("button", { name: "Move Mailbox" });
  await title.press("Shift+ArrowDown");
  const y = () => mail.evaluate((el) => el.getBoundingClientRect().y);
  const moved = await y();
  await page.getByRole("tab", { name: "Sent" }).click();
  expect(await y()).toBe(moved);
  await page.getByRole("button", { name: "Keychain", exact: true }).click();
  await expect(page.getByText("No active keys.")).toBeVisible();
  const keys = page.getByRole("region", { name: "Keychain", exact: true });
  const tabInset = (window: typeof keys) =>
    window.evaluate((el) => {
      const tabs = el.querySelector("[role=tablist]");

      if (!tabs) {
        throw new Error("Missing tab strip");
      }

      return tabs.getBoundingClientRect().left - el.getBoundingClientRect().left;
    });
  expect(await tabInset(keys)).toBe(await tabInset(mail));
  await expect(mail).toHaveCSS("box-shadow", "none");
  const controls = keys.locator("header > button");
  await expect(controls).toHaveCount(1);
  await expect(controls).toHaveAccessibleName("Minimize Keychain");
  expect(
    await controls.evaluate(
      (el) =>
        el.clientWidth === el.clientHeight && el === el.parentElement?.firstElementChild,
    ),
  ).toBe(true);
  await page.getByRole("button", { name: "New key…" }).click();
  const sheet = keys.getByRole("dialog", { name: "New device key" });
  await expect(sheet.getByLabel("Device name")).toBeFocused();
  await expect(keys.locator("[role=tablist]")).toBeVisible();
  await page.getByLabel("Device name").fill("Kitchen radio");
  await page.getByRole("button", { name: "Minimize Keychain" }).click();
  await expect(page).toHaveURL(/\/mailbox\/sent$/);
  expect(await y()).toBe(moved);
  await page.getByRole("button", { name: "Keychain", exact: true }).click();
  await expect(page.getByLabel("Device name")).toHaveValue("Kitchen radio");
  await sheet.getByLabel("Device name").press("Escape");
  await expect(sheet).toHaveCount(0);
  await expect(keys.getByRole("button", { name: "New key…" })).toBeFocused();
});

test("key issuance sends each selected scope and both commute IDs", async ({ page }) => {
  await strawberry(page, "Ada", null, ["keys"]);
  const commutes = [
    { id: "outbound", label: "Home to work" },
    { id: "return", label: "Work to home" },
  ];
  let payload: unknown;
  await page.route("**/admin/api/keys", (route) => {
    if (route.request().method() === "POST") {
      payload = route.request().postDataJSON();

      return route.fulfill({ status: 201, json: { secret: "sample-test-key" } });
    }

    return route.fulfill({
      json: {
        keys: [],
        apps: [
          { id: "mailbox", name: "Mailbox", scopes: ["mailbox:read", "mailbox:write"] },
          { id: "muni", name: "Muni", scopes: ["muni:read"] },
        ],
        servers: [],
        commutes,
      },
    });
  });
  await page.goto("/keys");
  await page.getByRole("button", { name: "New key…" }).click();
  await page.getByLabel("Device name").fill("Transit radio");
  await page.getByLabel("mailbox:write").check();
  await page.getByLabel("muni:read").check();
  await page.getByLabel("Home to work").check();
  await page.getByLabel("Work to home").check();
  await page.getByRole("button", { name: "Create key" }).click();
  await expect(page.getByRole("dialog")).toContainText("sample-test-key");
  expect(payload).toEqual({
    label: "Transit radio",
    scopes: ["mailbox:write", "muni:read"],
    lifetime: "90",
    server_id: null,
    commute_ids: ["outbound", "return"],
  });
});

test("Apple consent survives a failed storefront check and a verification retry", async ({
  page,
}) => {
  await strawberry(page, "Ada", null, ["music"]);
  const completed: unknown[] = [];
  await page.route("**/admin/api/monitor/music", (route) =>
    route.fulfill({
      json: { status: "needs_reauthorization", current: null, recent: [] },
    }),
  );
  await page.route("**/admin/api/music/connection", (route) =>
    route.fulfill({
      json: {
        status: "needs_reauthorization",
        verified_at: null,
        last_success_at: null,
        encryption_ready: true,
        has_key: true,
        team_id: null,
        key_id: null,
        csrf: "fixture",
      },
    }),
  );
  await page.route("**/admin/api/music/connection/begin", (route) =>
    route.fulfill({
      json: { nonce: "attempt", developer_token: "fixture", expires_in: 300 },
    }),
  );
  await page.route("**/admin/api/music/connection/complete", (route) => {
    completed.push(route.request().postDataJSON());

    return completed.length === 1
      ? route.fulfill({ status: 503, json: { error: "Retry verification." } })
      : route.fulfill({ json: { status: "scheduled" } });
  });
  await page.addInitScript(() => {
    const events = new Set<(event: { userToken?: string }) => void>();
    let attempts = 0;
    const player = {
      async authorize(): Promise<string> {
        await Promise.resolve();
        attempts++;

        for (const notify of events) {
          if (attempts !== 2) {
            notify({ userToken: attempts === 1 ? "cancelled" : "issued" });
          }

          notify({});
        }

        if (attempts === 1) {
          throw new Error("Unauthorized");
        }

        // eslint-disable-next-line @typescript-eslint/only-throw-error -- MusicKit rejects with this literal.
        throw "Storefront Country Code error.";
      },
      async unauthorize() {},
      addEventListener(_name: string, listener: (event: { userToken?: string }) => void) {
        events.add(listener);
      },
      removeEventListener(
        _name: string,
        listener: (event: { userToken?: string }) => void,
      ) {
        events.delete(listener);
      },
    };
    window.MusicKit = { configure: async () => {}, getInstance: () => player };
  });

  await page.goto("/music");
  await page.getByRole("button", { name: "Connection…" }).click();
  await page.getByRole("button", { name: "Connect…", exact: true }).click();
  const consent = page.getByRole("button", { name: "Continue with Apple" });
  await consent.click();
  await expect(page.getByRole("status")).toContainText("Apple did not grant access");
  await consent.click();
  await expect(page.getByRole("status")).toContainText(
    "could not verify your storefront",
  );
  expect(completed).toHaveLength(0);
  await consent.click();
  await page.getByRole("button", { name: "Retry verification" }).click();
  await expect(page.getByRole("status")).toContainText("Apple Music connected");
  expect(completed).toEqual(
    Array(2).fill({ nonce: "attempt", music_user_token: "issued" }),
  );
});
