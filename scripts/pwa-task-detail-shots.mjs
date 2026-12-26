// Pictures of the web app's phone view of one card against the same backend and account as the iPhone pictures
// (card 5A6D2F68). Env: TODO_UITEST_SERVER, TODO_UITEST_TOKEN, CARDS (JSON of scripts/seed-task-detail.py),
// PLAYWRIGHT_DIR (folder with node_modules), OUT.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';

const require = createRequire(`${process.env.PLAYWRIGHT_DIR}/package.json`);
const { chromium } = require('@playwright/test');
const { TODO_UITEST_SERVER: base, TODO_UITEST_TOKEN: token, OUT: out } = process.env;
const cards = JSON.parse(readFileSync(process.env.CARDS, 'utf8'));

const browser = await chromium.launch();
for (const [look, colorScheme, scale] of [['light', 'light', 1], ['dark', 'dark', 1], ['large', 'light', 2]]) {
  const context = await browser.newContext({
    viewport: { width: 402, height: 874 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, colorScheme,
    locale: 'de-DE', timezoneId: Intl.DateTimeFormat().resolvedOptions().timeZone, extraHTTPHeaders: { Authorization: `Bearer ${token}` },
  });
  await context.addInitScript(() => localStorage.setItem('todo.hadSession', '1'));
  for (const [name, id] of Object.entries(cards)) {
    const page = await context.newPage();
    await page.goto(`${base}/for-you?card=task:${id}`);
    await page.getByTestId('card-title-row').waitFor({ timeout: 20000 });
    // The web app's large text is the browser's own text zoom: scale the root size.
    if (scale !== 1) await page.addStyleTag({ content: `html { font-size: ${scale * 100}% }` });
    await page.waitForTimeout(3000);
    await page.screenshot({ path: `${out}/pwa-${look}-${name}-view.png` });
    // The card scrolls inside its window: grow the screen until the whole card is on it.
    const height = await page.getByTestId('card-scroll').evaluate((e) => e.scrollHeight + 120);
    await page.setViewportSize({ width: 402, height: Math.min(height, 6000) });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: `${out}/pwa-${look}-${name}-full.png` });
    if (name === 'rich' && look === 'light') {
      await page.getByTestId('side-more').click();
      await page.waitForTimeout(1500);
      const more = await page.getByTestId('card-scroll').evaluate((e) => e.scrollHeight + 120);
      await page.setViewportSize({ width: 402, height: Math.min(more, 6000) });
      await page.waitForTimeout(1000);
      await page.screenshot({ path: `${out}/pwa-${look}-${name}-more.png` });
      await page.getByTestId('card-tab-history').click();
      await page.waitForTimeout(2000);
      await page.screenshot({ path: `${out}/pwa-${look}-${name}-history.png` });
    }
    await page.close();
  }
  await context.close();
}
await browser.close();
