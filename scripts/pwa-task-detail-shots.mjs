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
    // Toasts about the seeded activity would cover the card.
    await page.addStyleTag({ content: '[data-sonner-toaster] { display: none !important }' });
    // The mode choice (Normal/Schnellspur) is not part of this comparison: the app does not have it yet.
    await page.addStyleTag({ content: '[data-testid="card-mode"] { display: none !important }' });
    await page.waitForTimeout(3000);
    await page.screenshot({ path: `${out}/pwa-${look}-${name}-view.png` });
    // With the large text the card window does not grow with the screen: one picture per screen instead.
    if (scale !== 1) {
      const pages = async (part) => {
        const card = page.getByTestId('card-scroll');
        await card.evaluate((e) => e.scrollTo(0, 0));
        for (let n = 1; n <= 30; n++) {
          await page.waitForTimeout(400);
          await page.screenshot({ path: `${out}/pwa-${look}-${name}-${part}-${n}.png` });
          if (await card.evaluate((e) => e.scrollTop + e.clientHeight >= e.scrollHeight - 2)) break;
          await card.evaluate((e) => e.scrollBy(0, e.clientHeight - 80));
        }
      };
      await pages('full');
      if (name === 'rich') {
        await page.getByTestId('side-more').click();
        await page.waitForTimeout(1500);
        await pages('more');
        await page.getByTestId('card-tab-history').click();
        await page.waitForTimeout(2000);
        await pages('history');
      }
      await page.close();
      continue;
    }
    // The card scrolls inside its window: grow the screen until the whole card is on it.
    const height = await page.getByTestId('card-scroll').evaluate((e) => e.scrollHeight + 120);
    await page.setViewportSize({ width: 402, height: Math.min(height, 14000) });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: `${out}/pwa-${look}-${name}-full.png` });
    if (name === 'rich') {
      await page.getByTestId('side-more').click();
      await page.waitForTimeout(1500);
      const more = await page.getByTestId('card-scroll').evaluate((e) => e.scrollHeight + 120);
      await page.setViewportSize({ width: 402, height: Math.min(more, 14000) });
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
