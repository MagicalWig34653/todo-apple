// Pictures of the web app's phone view of "Aufgaben", "Suche" and "Neue Aufgabe" (card 90421CDE).
// Env: TODO_UITEST_SERVER, TODO_UITEST_TOKEN, PLAYWRIGHT_DIR, OUT.
import { createRequire } from 'node:module';

const require = createRequire(`${process.env.PLAYWRIGHT_DIR}/package.json`);
const { chromium } = require('@playwright/test');
const { TODO_UITEST_SERVER: base, TODO_UITEST_TOKEN: token, OUT: out } = process.env;

const browser = await chromium.launch();
for (const colorScheme of ['light', 'dark']) {
  const context = await browser.newContext({
    viewport: { width: 402, height: 874 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, colorScheme,
    locale: 'de-DE', timezoneId: Intl.DateTimeFormat().resolvedOptions().timeZone, extraHTTPHeaders: { Authorization: `Bearer ${token}` },
  });
  await context.addInitScript(() => localStorage.setItem('todo.hadSession', '1'));
  const page = await context.newPage();
  const shoot = async (name) => {
    await page.waitForTimeout(2500);
    await page.screenshot({ path: `${out}/pwa-${colorScheme}-${name}.png` });
    const height = await page.evaluate(() => document.documentElement.scrollHeight);
    await page.setViewportSize({ width: 402, height: Math.max(874, Math.min(height, 5000)) });
    await page.waitForTimeout(800);
    await page.screenshot({ path: `${out}/pwa-${colorScheme}-${name}-full.png` });
    await page.setViewportSize({ width: 402, height: 874 });
  };
  for (const [name, path] of [['today', '/tasks'], ['upcoming', '/tasks/upcoming'], ['upnext', '/tasks/up-next'], ['inbox', '/tasks/inbox'], ['calendar', '/tasks/calendar'], ['search', '/search']]) {
    await page.goto(`${base}${path}`);
    await page.waitForTimeout(2500);
    await shoot(name);
  }
  await page.goto(`${base}/search`);
  await page.waitForTimeout(2500);
  await page.locator('form input').first().fill('Holz');
  await page.getByRole('button', { name: 'Suchen', exact: true }).first().click();
  await shoot('search-hits');
  await page.locator('form input').first().fill('gibtesnicht');
  await page.getByRole('button', { name: 'Suchen', exact: true }).first().click();
  await shoot('search-none');
  await page.goto(`${base}/tasks`);
  await page.waitForTimeout(2500);
  await page.getByRole('button', { name: 'Neue Aufgabe', exact: true }).first().click();
  await shoot('create');
  await page.close();
  await context.close();
}
await browser.close();
