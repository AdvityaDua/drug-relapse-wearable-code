import { test, expect } from "@playwright/test";
async function login(page: any) {
  await page.goto("/");
  await page.getByLabel("Email address").fill("demo.clinician@example.test");
  await page.getByLabel("Password", { exact: true }).fill("NudgeTest2026!");
  await page.getByRole("button", { name: "Sign in to workspace" }).click();
  await expect(
    page.getByRole("heading", { name: "Overview", exact: true }),
  ).toBeVisible();
}
test("sign in, protected workspace, and sign out", async ({ page }) => {
  await login(page);
  await expect(page.getByText("Synthetic demo ·")).toBeVisible();
  await expect(
    page.getByText("Active patients", { exact: true }),
  ).toBeVisible();
  await page.getByRole("button", { name: "Sign out" }).click();
  await expect(
    page.getByRole("heading", { name: "Welcome back" }),
  ).toBeVisible();
  await page.reload();
  await expect(
    page.getByRole("heading", { name: "Welcome back" }),
  ).toBeVisible();
});
test("create, edit, deactivate and reactivate a patient", async ({ page }) => {
  await login(page);
  await page.getByRole("link", { name: "Patients", exact: true }).click();
  await page
    .getByRole("button", { name: "Add patient", exact: true })
    .first()
    .click();
  let dialog = page.getByRole("dialog");
  await dialog.getByLabel("Full name").fill("Frontend test subject");
  await dialog.getByRole("button", { name: "Create patient" }).click();
  await expect(dialog).not.toBeVisible();
  await page
    .getByRole("searchbox", { name: "Search patients" })
    .or(page.getByRole("textbox", { name: "Search patients" }))
    .fill("Frontend test subject");
  await page.getByRole("link", { name: /Frontend test subject/ }).click();
  await page.getByRole("button", { name: "Edit patient" }).click();
  dialog = page.getByRole("dialog");
  await dialog
    .getByLabel("Clinical history")
    .fill("Synthetic clinical context from end-to-end test.");
  await dialog.getByRole("button", { name: "Save changes" }).click();
  await expect(
    page.getByText("Synthetic clinical context from end-to-end test."),
  ).toBeVisible();
  await page.getByRole("button", { name: "Deactivate", exact: true }).click();
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Deactivate patient", exact: true })
    .click();
  await expect(
    page.getByRole("heading", { name: "Patient record is inactive" }),
  ).toBeVisible();
  await page.getByRole("button", { name: "Reactivate", exact: true }).click();
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Reactivate patient" })
    .click();
  await expect(
    page.getByRole("button", { name: "Sensor records", exact: true }),
  ).toBeVisible();
});
test("inspect a reading and save a review against the real API", async ({
  page,
}) => {
  await login(page);
  await page.goto("/#/patients/1");
  await page
    .getByRole("button", { name: "Sensor records", exact: true })
    .click();
  await page.getByLabel("Review status filter").selectOption("pending");
  await expect(
    page.getByRole("button", { name: /Inspect reading/ }).first(),
  ).toBeVisible();
  await page
    .getByRole("checkbox", { name: /Select reading/ })
    .first()
    .check();
  await page.getByRole("button", { name: "Approve selected" }).click();
  await page
    .getByRole("dialog")
    .getByLabel("Review note")
    .fill("Reviewed during browser integration test.");
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Approve", exact: true })
    .click();
  await expect(page.getByRole("dialog")).not.toBeVisible();
  await page.getByLabel("Review status filter").selectOption("approved");
  await page
    .getByRole("button", { name: /Inspect reading/ })
    .first()
    .click();
  await expect(
    page.getByRole("dialog").getByText("lsm6dsox_accel_x", { exact: true }),
  ).toBeVisible();
  await expect(
    page.getByRole("dialog").getByRole("heading", { name: "Review history" }),
  ).toBeVisible();
  await page.getByRole("button", { name: "Close dialog" }).click();
  await page.getByRole("button", { name: "Summary", exact: true }).click();
  await expect(page.getByLabel("Summary population")).toHaveValue("approved");
});
test("session, follow-up and consent workflows", async ({ page }) => {
  await login(page);
  await page.goto("/#/patients/1");
  await page.getByRole("button", { name: "Assessments", exact: true }).click();
  await page.getByRole("button", { name: "Add session", exact: true }).click();
  let dialog = page.getByRole("dialog");
  await dialog.getByLabel("Session label").fill("Browser assessment");
  await dialog
    .getByLabel("Session observations")
    .fill("Synthetic observations only.");
  await dialog.getByRole("button", { name: "Create", exact: true }).click();
  await expect(
    page.getByRole("heading", { name: "Browser assessment" }),
  ).toBeVisible();
  await page
    .getByRole("article")
    .filter({ has: page.getByRole("heading", { name: "Browser assessment" }) })
    .getByRole("button", { name: "Complete", exact: true })
    .click();
  await page.getByRole("button", { name: "Follow-ups", exact: true }).click();
  await page
    .getByRole("button", { name: "Add follow-up", exact: true })
    .click();
  dialog = page.getByRole("dialog");
  await dialog.getByLabel("Summary").fill("Browser follow-up");
  await dialog.getByLabel("Details").fill("Discuss during the next session.");
  await dialog.getByRole("button", { name: "Create", exact: true }).click();
  const article = page
    .getByRole("article")
    .filter({ has: page.getByRole("heading", { name: "Browser follow-up" }) });
  await article.getByRole("button", { name: "Resolve", exact: true }).click();
  await expect(article.getByText("resolved", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Consent", exact: true }).click();
  await page
    .getByRole("button", { name: "Record consent", exact: true })
    .click();
  dialog = page.getByRole("dialog");
  await dialog.getByLabel("Protocol version").fill("BROWSER-v1");
  await dialog.getByLabel("Record note").fill("Synthetic action record only.");
  await dialog.getByRole("button", { name: "Record action" }).click();
  await expect(
    page.getByText("Protocol BROWSER-v1", { exact: true }),
  ).toBeVisible();
});
test("download CSV, change profile and verify responsive navigation", async ({
  page,
}) => {
  await login(page);
  await page.goto("/#/patients/1");
  const download = page.waitForEvent("download");
  await page.getByRole("button", { name: "Export CSV" }).click();
  expect((await download).suggestedFilename()).toContain("approved.csv");
  await page.getByRole("link", { name: "Settings", exact: true }).click();
  await page.getByLabel("First name").fill("Demo Updated");
  await page
    .getByRole("button", { name: "Save changes", exact: true })
    .first()
    .click();
  await expect(
    page.getByText("Profile updated.", { exact: true }),
  ).toBeVisible();
  for (const width of [320, 768, 1024, 1440]) {
    await page.setViewportSize({ width, height: 900 });
    await expect(
      page.getByRole("heading", { name: "Settings", exact: true }),
    ).toBeVisible();
    expect(
      await page.evaluate(
        () => document.documentElement.scrollWidth <= window.innerWidth,
      ),
    ).toBeTruthy();
  }
  await page.setViewportSize({ width: 390, height: 844 });
  await page.getByRole("button", { name: "Open navigation" }).click();
  await page.getByRole("link", { name: "Patients", exact: true }).click();
  await expect(
    page.getByRole("heading", { name: "Patients", exact: true }),
  ).toBeVisible();
});
