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
  await page.getByRole("tab", { name: "API Keys" }).click();
  const trigger = page.getByRole("button", { name: "Revoke key…" });
  await trigger.click();
  const modal = page.getByRole("dialog", { name: "Revoke Desk display?" });
  await expect(modal.getByRole("button", { name: "Cancel" })).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(trigger).toBeFocused();
  await trigger.click();
  await modal.getByRole("button", { name: "Revoke key", exact: true }).click();
  await expect(page.getByRole("status")).toHaveText(
    "Desk display key revoked.",
  );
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
