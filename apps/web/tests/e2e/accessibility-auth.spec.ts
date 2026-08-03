import AxeBuilder from "@axe-core/playwright";
import { expect, test } from "@playwright/test";

test("login is keyboard-readable and has no serious accessibility violations", async ({
  page,
}) => {
  await page.goto("/login");
  await expect(
    page.getByRole("heading", { name: /acceso interno/i }),
  ).toBeVisible();

  const results = await new AxeBuilder({ page })
    .withTags(["wcag2a", "wcag2aa", "wcag21aa"])
    .analyze();
  expect(
    results.violations.filter((violation) =>
      ["critical", "serious"].includes(violation.impact ?? ""),
    ),
  ).toEqual([]);
});

test("anonymous entry stays within the pilot performance budget", async ({
  page,
}) => {
  await page.goto("/login");
  const navigation = await page.evaluate(() => {
    const entry = performance.getEntriesByType(
      "navigation",
    )[0] as PerformanceNavigationTiming;
    return {
      duration: entry.duration,
      responseStart: entry.responseStart,
    };
  });
  expect(navigation.responseStart).toBeLessThan(2_000);
  expect(navigation.duration).toBeLessThan(5_000);
});

test("seeded user signs in and reaches the authorized dashboard", async ({
  page,
}) => {
  await page.goto("/login");
  await page.getByLabel(/correo/i).fill("collaborator.alpha@example.test");
  await page.getByLabel(/contraseña/i).fill("Local-only-Password-2026!");
  await page.getByRole("button", { name: /entrar|iniciar/i }).click();

  await expect(page).toHaveURL(/\/dashboard/);
  await expect(
    page.getByRole("heading", { name: /todo el trabajo/i }),
  ).toBeVisible();
});

test("repeated invalid authentication is throttled without partial login", async ({
  page,
}) => {
  await page.goto("/login");
  for (let attempt = 0; attempt < 11; attempt += 1) {
    await page.getByLabel(/correo/i).fill("nobody@example.test");
    await page.getByLabel(/contraseña/i).fill("Definitely-wrong-2026!");
    const responsePromise = page.waitForResponse(
      (response) =>
        response.request().method() === "POST" &&
        new URL(response.url()).pathname === "/login",
    );
    await page.getByRole("button", { name: /entrar|iniciar/i }).click();
    const response = await responsePromise;
    if (response.status() === 429) {
      expect(Number(response.headers()["retry-after"])).toBeGreaterThan(0);
      expect(page.url()).not.toContain("/dashboard");
      return;
    }
    await page.goto("/login");
  }
  throw new Error("Expected authentication rate limit was not reached");
});
