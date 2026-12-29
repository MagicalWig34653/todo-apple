// Pictures of the web app's phone view of "Aufgaben", "Suche" and "Neue Aufgabe" (card 90421CDE).
// Env: TODO_UITEST_SERVER, TODO_UITEST_TOKEN, PLAYWRIGHT_DIR, OUT.
import { createRequire } from 'node:module';

const require = createRequire(`${process.env.PLAYWRIGHT_DIR}/package.json`);
const { chromium } = require('@playwright/test');
const { TODO_UITEST_SERVER: base, TODO_UITEST_TOKEN: token, OUT: out } = process.env;

const browser = await chromium.launch();
// "large" doubles the root font size, the web app's side of the largest text in the app.
for (const look of ['light', 'dark', 'large']) {
  const colorScheme = look === 'dark' ? 'dark' : 'light';
  const context = await browser.newContext({
    viewport: { width: 402, height: 874 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, colorScheme,
    locale: 'de-DE', timezoneId: Intl.DateTimeFormat().resolvedOptions().timeZone, extraHTTPHeaders: { Authorization: `Bearer ${token}` },
  });
  await context.addInitScript(() => localStorage.setItem('todo.hadSession', '1'));
  if (look === 'large') await context.addInitScript(() => addEventListener('DOMContentLoaded', () => { document.documentElement.style.fontSize = '200%'; }));
  const page = await context.newPage();
  const shoot = async (name) => {
    await page.waitForTimeout(2500);
    await page.screenshot({ path: `${out}/pwa-${look}-${name}.png` });
    const height = await page.evaluate(() => document.documentElement.scrollHeight);
    await page.setViewportSize({ width: 402, height: Math.max(874, Math.min(height, 5000)) });
    await page.waitForTimeout(800);
    await page.screenshot({ path: `${out}/pwa-${look}-${name}-full.png` });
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
  // Dispatched: at 200% text the page overlaps the button for a pointer.
    await page.getByRole('button', { name: 'Neue Aufgabe', exact: true }).first().dispatchEvent('click');
  await shoot('create');
  await page.close();
  await context.close();
}
await browser.close();
