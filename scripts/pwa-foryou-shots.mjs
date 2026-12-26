// Pictures of the web app's phone view of "Für dich" against the same backend, account and day as the iPhone pictures
// (card 59C7CAC4): run as TODO_UITEST_POST_CMD of scripts/ui-tests.sh with WEB_ROOT pointing at the built web app.
// Env: TODO_UITEST_SERVER, TODO_UITEST_TOKEN, PLAYWRIGHT_DIR (the web app's folder with node_modules), OUT.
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
  for (const [segment, label] of [['all', 'Ganzes Team'], ['mine', 'Nur an mich']]) {
    const page = await context.newPage();
    // The web app keeps a connection open, so "network idle" never comes: wait for the segment, then let the page settle.
    await page.goto(`${base}/for-you`);
    await page.getByText(label, { exact: true }).first().click();
    await page.waitForTimeout(5000);
    await page.screenshot({ path: `${out}/pwa-${colorScheme}-${segment}-view.png` });
    const height = await page.evaluate(() => document.documentElement.scrollHeight);
    await page.setViewportSize({ width: 402, height: Math.min(height, 7000) });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: `${out}/pwa-${colorScheme}-${segment}-full.png` });
    if (segment === 'mine') {
      // The second step of a deletion: the first tap only asks again, nothing is carried out.
      await page.setViewportSize({ width: 402, height: 874 });
      await page.getByRole('button', { name: 'Bestätigen', exact: true }).first().click();
      await page.waitForTimeout(1000);
      await page.screenshot({ path: `${out}/pwa-${colorScheme}-delete-step.png` });
    }
    // The same page with the text at twice its size, beside the iPhone's largest accessibility text.
    await page.setViewportSize({ width: 402, height: 874 });
    await page.reload();
    await page.addStyleTag({ content: 'html { font-size: 200% !important; }' });
    await page.getByText(label, { exact: true }).first().click();
    await page.waitForTimeout(3000);
    const large = await page.evaluate(() => document.documentElement.scrollHeight);
    await page.setViewportSize({ width: 402, height: Math.min(large, 9000) });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: `${out}/pwa-${colorScheme}-${segment}-large.png` });
    await page.close();
  }
  await context.close();
}
await browser.close();
