// Pictures of the web app's phone view of "Projekte" and a project's "Überblick" against the same backend, account and day as
// the iPhone pictures (card FB8F2DDA): run as TODO_UITEST_POST_CMD of scripts/ui-tests.sh with WEB_ROOT pointing at the built
// web app.
// Env: TODO_UITEST_SERVER, TODO_UITEST_TOKEN, PLAYWRIGHT_DIR (the web app's folder with node_modules), OUT.
import { createRequire } from 'node:module';

const require = createRequire(`${process.env.PLAYWRIGHT_DIR}/package.json`);
const { chromium } = require('@playwright/test');
const { TODO_UITEST_SERVER: base, TODO_UITEST_TOKEN: token, OUT: out } = process.env;
const headers = { Authorization: `Bearer ${token}` };

const projects = await (await fetch(`${base}/v1/projects`, { headers })).json();
const project = (projects.items ?? projects).find((p) => p.name === 'Website-Relaunch');

const browser = await chromium.launch();
for (const colorScheme of ['light', 'dark']) {
  const context = await browser.newContext({
    viewport: { width: 402, height: 874 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, colorScheme,
    locale: 'de-DE', timezoneId: Intl.DateTimeFormat().resolvedOptions().timeZone, extraHTTPHeaders: headers,
  });
  await context.addInitScript(() => localStorage.setItem('todo.hadSession', '1'));
  const page = await context.newPage();
  const shot = async (name, path, section) => {
    // The web app keeps a connection open, so "network idle" never comes: let the page settle instead.
    await page.setViewportSize({ width: 402, height: 874 });
    await page.goto(base + path);
    await page.waitForTimeout(3500);
    if (section) {
      await page.getByTestId(`cc-section-${section}`).click();
      await page.waitForTimeout(2000);
    }
    const height = await page.evaluate(() => document.documentElement.scrollHeight);
    await page.setViewportSize({ width: 402, height: Math.min(Math.max(height, 874), 4000) });
    await page.waitForTimeout(500);
    await page.screenshot({ path: `${out}/pwa-${colorScheme}-${name}.png` });
  };
  await shot('projects', '/projects');
  await shot('overview-board', `/project/${project.id}/overview`);
  for (const section of ['questions', 'reviews', 'updates']) await shot(`overview-${section}`, `/project/${project.id}/overview`, section);
  await context.close();
}
await browser.close();
