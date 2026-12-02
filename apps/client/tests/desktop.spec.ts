import { expect, test, type Page } from "@playwright/test";

async function strawberry(
  page: Page,
  initialUser: string | null,
  expiresAt: string | null = null,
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
          apps: user ? ["mailbox"] : [],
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
  await launcher.getByRole("button", { name: "Log off" }).click();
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
