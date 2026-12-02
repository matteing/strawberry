import { test, expect } from "@playwright/test";

test("logon validation and mailbox keyboard navigation", async ({ page }) => {
  await page.goto("/");
  const form = page.locator("form");
  await form.getByLabel("User name").fill(" ");
  await form.getByRole("button", { name: "Log on" }).click();
  await expect(form.getByLabel("User name")).toHaveAccessibleDescription(
    "Enter a user name.",
  );
  await form.getByLabel("User name").fill("guest");
  await form.getByLabel("Password").press("Enter");
  const inbox = page.getByRole("tab", { name: "Inbox" });
  await inbox.focus();
  await inbox.press("ArrowRight");
  await expect(page.getByRole("tab", { name: "Sent" })).toBeFocused();
  await expect(page.getByRole("article")).toContainText("On my way!");
});
test("confirmation starts on Cancel, restores focus and revokes only on confirmation", async ({
  page,
}) => {
  await page.goto("/");
  await page.getByRole("button", { name: "UI Kit" }).click();
  await page.getByRole("tab", { name: "Keychain" }).click();
  const trigger = page.getByRole("button", { name: "Revoke key…" });
  await trigger.click();
  const modal = page.getByRole("dialog", { name: "Revoke Desk display?" });
  await expect(modal.getByRole("button", { name: "Cancel" })).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(trigger).toBeFocused();
  await trigger.click();
  await modal.getByRole("button", { name: "Revoke key", exact: true }).click();
  await expect(page.getByRole("status")).toHaveText("Desk display key revoked.");
});
test("states and message selection fit a phone", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto("/");
  await page.getByRole("button", { name: "UI Kit" }).click();
  const state = page.getByLabel("Control state");
  await state.selectOption("pending");
  await expect(page.getByRole("button", { name: "Saving…" })).toBeDisabled();
  await state.selectOption("disabled");
  await expect(page.getByLabel("Device name")).toBeDisabled();
  await state.selectOption("error");
  await expect(page.getByLabel("Device name")).toHaveAccessibleDescription(
    "Choose a unique device name.",
  );
  await state.selectOption("ready");
  await page.getByText("Examples", { exact: true }).click();
  await page.getByRole("button", { name: "Long device name" }).click();
  await expect(page.getByLabel("Device name")).toHaveValue(/upstairs landing/);
  await page.getByRole("button", { name: "Mailbox", exact: true }).click();
  await page.getByRole("button", { name: /Desk Look out/ }).click();
  await expect(page.getByRole("article")).toContainText(
    "The light is so good right now.",
  );
  expect(
    await page.evaluate(() => document.documentElement.scrollWidth),
  ).toBeLessThanOrEqual(320);
});

test("desktop controls resist text selection while content and fields allow it", async ({
  page,
}) => {
  await page.goto("/");
  const form = page.locator("form");
  for (const control of [
    form.getByRole("button"),
    form.locator("label").first(),
    page.getByRole("heading").first(),
    page.getByRole("button", { name: "UI Kit" }),
  ]) {
    await expect(control).toHaveCSS("user-select", "none");
  }

  const field = form.getByLabel("User name");
  await field.selectText();
  expect(
    await field.evaluate((el: HTMLInputElement) =>
      el.value.slice(el.selectionStart ?? 0, el.selectionEnd ?? 0),
    ),
  ).toBe("guest");

  await page.getByRole("button", { name: "Mailbox", exact: true }).click();
  await expect(page.getByRole("tab", { name: "Inbox" })).toHaveCSS("user-select", "none");
  const paragraph = page.getByRole("article").locator("p");
  await paragraph.dblclick();
  expect(
    await page.evaluate(() => window.getSelection()?.toString().trim()),
  ).toBeTruthy();
});

test("Keychain studies show cross-app access and fit a narrow desktop", async ({
  page,
}) => {
  await page.goto("/?study=keychain");
  const article = page.getByRole("article");
  await expect(article).toContainText("Kitchen display");
  await expect(article).toContainText("Read playback and history");
  await page.getByRole("button", { name: "App properties", exact: true }).click();
  await page.getByLabel("App", { exact: true }).selectOption("Minecraft");
  await page.getByRole("tab", { name: "Access", exact: true }).click();
  await expect(page.getByRole("tabpanel")).toContainText("Orchard server");
  await page.getByLabel("App", { exact: true }).selectOption("Muni");
  await expect(page.getByRole("tabpanel")).toContainText("Home to work");
  await page.getByLabel("Preview account").selectOption("reader");
  await expect(page.getByLabel("App", { exact: true }).locator("option")).toHaveCount(1);
  await page.getByRole("button", { name: "Device inspector", exact: true }).click();
  await page.setViewportSize({ width: 320, height: 650 });
  await expect(article).toContainText("Kitchen display");
  expect(
    await page.evaluate(() => document.documentElement.scrollWidth),
  ).toBeLessThanOrEqual(320);
});

test("revoking the last active key keeps its details available in Revoked", async ({
  page,
}) => {
  await page.goto("/?study=keychain");
  await page.getByLabel("Preview account").selectOption("reader");
  await expect(page.getByRole("button", { name: /Desk button/ })).toHaveCount(0);
  await page.getByRole("button", { name: "Revoke key…" }).click();
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Revoke key", exact: true })
    .click();
  await expect(page.getByRole("tab", { name: "Revoked" })).toHaveAttribute(
    "aria-selected",
    "true",
  );
  await expect(page.getByRole("article")).toContainText("Kitchen display");
  await expect(page.getByRole("button", { name: "Revoke key…" })).toHaveCount(0);
  await page.getByRole("tab", { name: "Active" }).click();
  await expect(page.getByText("No active keys.")).toBeVisible();
  await expect(page.getByRole("button", { name: "New key…" })).toBeEnabled();
});

test("inspector anchors content, drags, resizes proportionally and restores its state", async ({
  page,
}) => {
  await page.setViewportSize({ width: 1280, height: 900 });
  await page.goto("/?study=keychain");
  const frame = page.locator(".jam-managed[data-active=true]");
  const rect = () =>
    frame.evaluate(
      (el) =>
        el.getBoundingClientRect().toJSON() as {
          x: number;
          y: number;
          width: number;
          height: number;
        },
    );
  const initial = await rect();
  expect(initial.width).toBe(720);
  const paneGap = () =>
    frame.evaluate((el) => {
      const detail = el.querySelector("article");
      const list = el.querySelector(".jam-list");

      if (!detail || !list) {
        throw new Error("Missing inspector panes");
      }

      return Math.max(
        ...[detail, list].map((pane) =>
          Math.abs(
            el.getBoundingClientRect().bottom - pane.getBoundingClientRect().bottom,
          ),
        ),
      );
    });
  expect(await paneGap()).toBeLessThanOrEqual(1);
  const workspace = await page.locator(".jam-workspace").boundingBox();

  if (!workspace) {
    throw new Error("Missing workspace");
  }

  expect(initial.x).toBeCloseTo(workspace.x + (workspace.width - initial.width) / 2, 0);
  expect(initial.y).toBeCloseTo(workspace.y + (workspace.height - initial.height) / 2, 0);
  await page.getByRole("tab", { name: "Revoked" }).click();
  expect((await rect()).y).toBe(initial.y);
  const title = page.getByRole("button", { name: "Move Keychain" });
  const origin = await title.boundingBox();

  if (!origin) {
    throw new Error("Missing title bar");
  }

  await page.mouse.move(origin.x + 50, origin.y + 8);
  await page.mouse.down();
  await page.mouse.move(origin.x + 90, origin.y + 28);
  await page.mouse.up();
  const moved = await rect();
  expect(moved.width).toBe(initial.width);
  expect(moved.height).toBe(initial.height);
  expect(moved.x).toBeCloseTo(initial.x + 40);
  expect(moved.y).toBeCloseTo(initial.y + 20);
  const grip = page.getByRole("button", { name: "Resize Keychain" });
  await grip.press("Shift+ArrowLeft");
  const sized = await rect();
  expect(await paneGap()).toBeLessThanOrEqual(1);
  expect(sized.width).toBeCloseTo(moved.width - 32);
  expect(sized.width / sized.height).toBeCloseTo(1.5);
  expect(sized.y).toBe(moved.y);
  await page.getByRole("button", { name: "Minimize Keychain" }).click();
  await expect(frame).toHaveCount(0);
  const dock = page.getByRole("button", { name: "Device inspector", exact: true });
  await dock.click();
  expect(await rect()).toEqual(sized);
  await expect(page.getByRole("tab", { name: "Revoked" })).toHaveAttribute(
    "aria-selected",
    "true",
  );
  await page.getByRole("button", { name: "App properties", exact: true }).click();
  await expect(page.locator(".jam-managed:visible")).toHaveCount(2);
  await page.getByRole("button", { name: "Minimize Keychain" }).last().click();
  expect(await rect()).toEqual(sized);
  await page.getByRole("button", { name: "Minimize Keychain" }).click();
  await dock.click();
  expect(await rect()).toEqual(sized);
  await expect(page.getByRole("tab", { name: "Revoked" })).toHaveAttribute(
    "aria-selected",
    "true",
  );
});

test("the grow box keeps the application ratio and stays reachable on a smaller desktop", async ({
  page,
}) => {
  await page.setViewportSize({ width: 1200, height: 850 });
  await page.goto("/?study=keychain&design=properties");
  const grip = page.getByRole("button", { name: "Resize Keychain" });
  const box = await grip.boundingBox();

  if (!box) {
    throw new Error("Missing resize grip");
  }

  const frame = page.getByRole("region", { name: "Keychain", exact: true });
  const rect = () =>
    frame.evaluate(
      (el) =>
        el.getBoundingClientRect().toJSON() as {
          width: number;
          height: number;
          top: number;
          left: number;
          bottom: number;
        },
    );
  const initial = await rect();
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width / 2 - 2, box.y + box.height / 2 - 1);
  const firstMove = await rect();
  expect(Math.abs(firstMove.height - initial.height)).toBeLessThan(4);
  await page.mouse.move(box.x - 90, box.y - 55, { steps: 8 });
  await page.mouse.up();
  const resized = await rect();
  expect(resized.width).toBeLessThan(initial.width - 40);
  expect(resized.left).toBe(initial.left);
  expect(resized.top).toBe(initial.top);
  expect(resized.width / resized.height).toBeCloseTo(4 / 3);
  await page.setViewportSize({ width: 320, height: 480 });
  await expect.poll(async () => (await rect()).width).toBeLessThanOrEqual(320);
  expect((await rect()).width / (await rect()).height).toBeCloseTo(4 / 3);
  await expect(grip).toBeInViewport();
  await expect(page.getByRole("navigation", { name: "Applications" })).toBeInViewport();
});

test("the collection command stays reachable as a small inspector scrolls", async ({
  page,
}) => {
  await page.setViewportSize({ width: 375, height: 600 });
  await page.goto("/?study=keychain");
  const create = page.getByRole("button", { name: "New key…" });
  const top = () => create.evaluate((el) => el.getBoundingClientRect().top);
  const before = await top();
  const scroll = await page.locator(".jam-window-body").evaluate((el) => {
    el.scrollTop = el.scrollHeight;

    return el.scrollTop;
  });
  expect(scroll).toBeGreaterThan(0);
  expect(await top()).toBeCloseTo(before);
  await create.click();
  await expect(page.getByLabel("Device name")).toBeVisible();
});

test("Keychain filter studies preserve the selected view and its command", async ({
  page,
}) => {
  await page.goto("/?study=keychain&filters=folders");
  const style = page.getByLabel("Filter style");
  await expect(style).toHaveValue("folders");
  const revoked = page.getByRole("tab", { name: "Revoked" });
  const active = page.getByRole("tab", { name: "Active" });
  const bounds = async () => Promise.all([active.boundingBox(), revoked.boundingBox()]);
  const before = await bounds();
  expect(before[0]?.height).toBe(before[1]?.height);
  await revoked.click();
  expect(await bounds()).toEqual(before);
  for (const value of ["underline", "segmented", "folders"]) {
    await style.selectOption(value);
    await expect(revoked).toHaveAttribute("aria-selected", "true");
    await expect(page.getByRole("button", { name: "New key…" })).toBeVisible();
  }
});

test("layout samples connect controls to previews and stack within narrow windows", async ({
  page,
}) => {
  await page.goto("/?study=layouts");
  await expect(page.getByRole("region", { name: "Home to work" })).toContainText("4 min");
  await page.getByLabel("Departure").selectOption("evening");
  await page.getByLabel("Show following arrival").check();
  await expect(page.getByRole("region", { name: "Work to home" })).toContainText(
    "Following arrival in 19 min",
  );
  await expect(page.getByRole("region", { name: "School to home" })).toContainText(
    "Following arrival in 15 min",
  );
  await page.getByRole("tab", { name: "Devices" }).click();
  await page.getByRole("button", { name: /Kitchen display/ }).click();
  await expect(page.getByRole("article")).toContainText("Kitchen");
  await page.getByRole("tab", { name: "Postcard" }).click();
  await page.getByLabel("Crop focus").selectOption("right");
  const image = page.getByRole("img", { name: /sunset/ });
  await expect(image).toHaveCSS("object-fit", "cover");
  await expect(image).toHaveCSS("object-position", "100% 50%");
  expect(
    await image.evaluate(
      (el) => el instanceof HTMLImageElement && el.complete && el.naturalWidth > 0,
    ),
  ).toBe(true);
  await page.setViewportSize({ width: 375, height: 667 });
  await expect
    .poll(async () =>
      image.evaluate(
        (el) =>
          el.getBoundingClientRect().top >=
          (el
            .closest(".jam-split")
            ?.querySelector(".jam-sidebar")
            ?.getBoundingClientRect().bottom ?? Infinity),
      ),
    )
    .toBe(true);
  await page.getByRole("tab", { name: "Notebook" }).click();
  await expect(page.getByRole("heading", { name: "Coast notebook" })).toBeVisible();
});

test("the wizard reviews only selected grants and preserves answers on Back", async ({
  page,
}) => {
  await page.goto("/?study=keychain");
  const launch = page.getByRole("button", { name: "New key…" });
  await expect(launch.locator("img")).toHaveCount(1);
  await launch.click();
  const dialog = page.getByRole("region", { name: "New key wizard", exact: true });
  const footer = dialog.locator(".jam-wizard-actions");
  const initialFooter = await footer.boundingBox();
  const initialFrame = await dialog.boundingBox();
  await expect(page.getByRole("region", { name: "Keychain", exact: true })).toBeVisible();
  const next = dialog.getByRole("button", { name: "Next" });
  await expect(next).toBeDisabled();
  await dialog.getByLabel("Device name").fill("Transit radio");
  await next.click();
  await expect(next).toBeDisabled();
  await dialog.getByLabel("music:write", { exact: true }).check();
  await next.click();
  await expect(dialog.locator('[aria-current="step"]')).toHaveText(/Review/);
  await expect(dialog.getByRole("listitem")).toHaveCount(3);
  expect(await footer.boundingBox()).toEqual(initialFooter);
  await dialog.getByRole("button", { name: "Minimize New key wizard" }).click();
  await launch.click();
  await expect(dialog).toContainText("Transit radio");
  await dialog.getByRole("button", { name: "Back" }).click();
  await dialog.getByLabel("muni:read", { exact: true }).check();
  await next.click();
  await expect(next).toBeDisabled();
  await dialog.getByLabel("Home to work", { exact: true }).check();
  await dialog.getByLabel("Work to home", { exact: true }).check();
  await next.click();
  await expect(dialog.getByRole("listitem")).toHaveCount(4);
  expect(await dialog.boundingBox()).toEqual(initialFrame);
  expect(await footer.boundingBox()).toEqual(initialFooter);
  await expect(dialog).toContainText("muni:read · Home to work · Work to home");
  await expect(dialog).toContainText("music:write");
  await expect(dialog).not.toContainText("music:read");
  await dialog.getByRole("button", { name: "Create sample key" }).click();
  await expect(dialog).toContainText("demo_sample");
  expect(await footer.boundingBox()).toEqual(initialFooter);
  await dialog.getByRole("button", { name: "Done" }).click();
  await expect(page.getByRole("article")).toContainText("Transit radio");
  await expect(page.getByRole("article")).toContainText("Home to work · Work to home");
  await expect(page.getByRole("article")).toContainText("music:write");
});

test("the narrow wizard keeps its navigation in place", async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 600 });
  await page.goto("/?study=keychain");
  await page.getByRole("button", { name: "New key…" }).click();
  const wizard = page.getByRole("region", { name: "New key wizard", exact: true });
  const next = wizard.getByRole("button", { name: "Next" });
  const first = await next.boundingBox();
  await wizard.getByLabel("Device name").fill("Radio");
  await next.click();
  expect(await next.boundingBox()).toEqual(first);
  await expect(next).toBeInViewport();
  await wizard.getByRole("button", { name: "Cancel" }).click();
  await expect(wizard).toHaveCount(0);
});

test("app studies expose both commute directions, server states, albums and task queues", async ({
  page,
}) => {
  await page.goto("/?study=apps");
  await expect(page.getByText("Last Ferry", { exact: true })).toBeVisible();
  await page.getByRole("tab", { name: "Recently played" }).click();
  await page.getByRole("button", { name: /Night Service/ }).click();
  await expect(page.getByText("After the Last Train", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Muni", exact: true }).click();
  await expect(page.getByText("4 min · 13 min")).toBeVisible();
  await page.getByLabel("Following arrival").uncheck();
  await expect(page.getByText("2 min", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Minecraft", exact: true }).click();
  await expect(page.getByText("19.9 TPS")).toBeVisible();
  await page.getByRole("button", { name: /Greenhouse/ }).click();
  await expect(page.getByText("Waiting for the first server report.")).toBeVisible();
  await page.getByRole("button", { name: "Tasks", exact: true }).click();
  await expect(
    page.getByRole("img", { name: /Completed jobs per minute/ }),
  ).toBeVisible();
  await page.getByRole("button", { name: /RepairPolls/ }).click();
  await expect(page.getByText("Job #127")).toBeVisible();
  await page.getByRole("tab", { name: "Queues" }).click();
  await expect(page.getByRole("table", { name: "Queue totals" })).toBeVisible();
  await expect(page.getByRole("link", { name: /Open Oban Web/ })).toHaveAttribute(
    "href",
    /\/admin\/tasks$/,
  );
  await page.route("**/admin/api/monitor/**", (route) => route.fulfill({ status: 403 }));
  await page.getByLabel("Data", { exact: true }).selectOption("server");
  await expect(
    page.getByText("This feed requires a Strawberry administrator.").last(),
  ).toBeVisible();
});

test("a connected task window refreshes throughput and recent jobs", async ({ page }) => {
  let reads = 0;
  await page.route("**/admin/api/monitor/tasks", (route) => {
    reads++;

    return route.fulfill({
      json: {
        jobs: [
          {
            id: String(reads),
            worker: "TestWorker",
            queue: "test",
            state: "completed",
            attempt: 1,
            at: "2026-07-01T19:30:00Z",
          },
        ],
        queues: [],
        minutes: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, reads],
      },
    });
  });
  await page.goto("/?study=apps&app=tasks");
  await page.getByLabel("Data", { exact: true }).selectOption("server");
  await expect(page.getByText("Job #1", { exact: true })).toBeVisible();
  await expect(page.getByText("Job #2", { exact: true })).toBeVisible({ timeout: 9000 });
  await expect(page.getByText("Peak 2/min")).toBeVisible();
});

test("Music connection sheet keeps the selected track and returns focus to the command", async ({
  page,
}) => {
  await page.goto("/?study=apps&app=music");
  await page.getByRole("tab", { name: "Recently played" }).click();
  await page.getByRole("button", { name: /Night Service/ }).click();
  const command = page.getByRole("button", { name: "Connection…" });
  await command.click();
  const sheet = page.getByRole("dialog", { name: "Apple Music connection" });
  await sheet.getByRole("button", { name: "Reconnect…" }).click();
  await sheet.getByRole("button", { name: "Continue with Apple" }).click();
  await expect(sheet.getByRole("status")).toHaveText("Sample authorization complete.");
  await sheet.getByRole("button", { name: "Done" }).click();
  await expect(command).toBeFocused();
  await expect(page.getByRole("button", { name: /Night Service/ })).toHaveAttribute(
    "aria-current",
    "true",
  );
});

test("Music preserves its pixel grid when the window is resized", async ({ page }) => {
  await page.goto("/?study=apps&app=music");
  const art = page
    .locator("canvas")
    .and(page.getByRole("img", { name: "Coastal Afternoons artwork" }));
  await expect(art).toBeVisible();
  await expect(art).toHaveCSS("image-rendering", "pixelated");
  const before = await art.boundingBox();
  const resolution = await art.getAttribute("width");
  expect(Number(resolution)).toBeLessThan(before?.width ?? 0);
  await page.getByRole("button", { name: "Resize Music" }).press("ArrowLeft");
  await expect
    .poll(async () => (await art.boundingBox())?.width)
    .toBeLessThan(before?.width ?? 0);
  await expect(art).toHaveAttribute("width", String(resolution));
});

test("Muni and Minecraft settings open in window sheets and preserve the selected view", async ({
  page,
}) => {
  await page.goto("/?study=apps&app=muni");
  await page.getByRole("button", { name: "Locations…" }).click();
  const muni = page.getByRole("dialog", { name: "Commute settings" });
  await muni.getByLabel("Location", { exact: true }).selectOption("work");
  await muni.getByLabel("Locate by").selectOption("pin");
  await expect(muni.getByLabel("Latitude")).toBeVisible();
  await muni.getByRole("button", { name: "Done" }).click();
  await page.getByRole("button", { name: "Minecraft", exact: true }).click();
  await page.getByRole("button", { name: "Settings…" }).click();
  const server = page.getByRole("dialog", { name: "Server settings" });
  await server.getByLabel("Setting", { exact: true }).selectOption("rotate");
  await expect(server.getByRole("button", { name: "Rotate writer key" })).toBeVisible();
  await server.getByRole("button", { name: "Done" }).click();
  await expect(page.getByRole("button", { name: "Settings…" })).toBeFocused();
});
