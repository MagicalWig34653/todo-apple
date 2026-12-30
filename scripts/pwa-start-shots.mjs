// Pictures of the web app's phone view of "Übersicht" and "Jetzt" against the same backend, account and day as the iPhone
// pictures (card 0D43EA32): run as TODO_UITEST_POST_CMD of scripts/ui-tests.sh, the backend serving the built web app.
// Env: TODO_UITEST_SERVER, TODO_UITEST_TOKEN, PLAYWRIGHT_DIR (the web app's folder with node_modules), OUT.
import { createRequire } from 'node:module';

const require = createRequire(`${process.env.PLAYWRIGHT_DIR}/package.json`);
const { chromium } = require('@playwright/test');
const { TODO_UITEST_SERVER: base, TODO_UITEST_TOKEN: token, OUT: out } = process.env;

const browser = await chromium.launch();
for (const [look, colorScheme, rootSize] of [['light', 'light', ''], ['dark', 'dark', ''], ['large', 'light', '200%']]) {
  const context = await browser.newContext({
    viewport: { width: 402, height: 874 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, colorScheme,
    locale: 'de-DE', timezoneId: Intl.DateTimeFormat().resolvedOptions().timeZone, extraHTTPHeaders: { Authorization: `Bearer ${token}` },
  });
  await context.addInitScript(() => localStorage.setItem('todo.hadSession', '1'));
  for (const [name, path] of [['start', '/'], ['now', '/now']]) {
    const page = await context.newPage();
    // The web app keeps a connection open, so "network idle" never comes: let the page settle.
    await page.goto(`${base}${path}`);
    if (rootSize) await page.addStyleTag({ content: `html { font-size: ${rootSize} }` });
    await page.waitForTimeout(6000);
    await page.screenshot({ path: `${out}/pwa-${name}-${look}-view.png` });
    const height = await page.evaluate(() => document.documentElement.scrollHeight);
    await page.setViewportSize({ width: 402, height: Math.min(height, 7000) });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: `${out}/pwa-${name}-${look}-full.png` });
    await page.setViewportSize({ width: 402, height: 874 });
    await page.close();
  }
  await context.close();
}
await browser.close();
