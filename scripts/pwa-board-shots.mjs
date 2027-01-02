// Pictures of the web app's phone view of a project's board and list against the same backend and account as the iPhone
// pictures (card 648EAA28). Env: TODO_UITEST_SERVER, TODO_UITEST_TOKEN, PLAYWRIGHT_DIR (folder with node_modules),
// PROJECT (project id), OUT, SCALE (root font size in percent for the large-text pictures, default 100).
import { createRequire } from 'node:module';

const require = createRequire(`${process.env.PLAYWRIGHT_DIR}/package.json`);
const { chromium } = require('@playwright/test');
const { TODO_UITEST_SERVER: base, TODO_UITEST_TOKEN: token, OUT: out, PROJECT: project } = process.env;
const scale = Number(process.env.SCALE || 100);

const browser = await chromium.launch();
for (const colorScheme of ['light', 'dark']) {
  const context = await browser.newContext({
    viewport: { width: 402, height: 874 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, colorScheme,
    locale: 'de-DE', timezoneId: Intl.DateTimeFormat().resolvedOptions().timeZone, extraHTTPHeaders: { Authorization: `Bearer ${token}` },
  });
  await context.addInitScript(() => localStorage.setItem('todo.hadSession', '1'));
  const suffix = scale === 100 ? colorScheme : `${colorScheme}-large`;
  for (const view of ['board', 'list']) {
    const page = await context.newPage();
    // The web app keeps a connection open, so "network idle" never comes: wait for the head, then let the page settle.
    await page.goto(`${base}/project/${project}/${view}`);
    await page.getByTestId('task-heading').waitFor();
    if (scale !== 100) await page.addStyleTag({ content: `html { font-size: ${scale}% }` });
    await page.waitForTimeout(3000);
    await page.screenshot({ path: `${out}/web-${view}-${suffix}.png` });
    if (view === 'list') {
      await page.screenshot({ path: `${out}/web-${view}-${suffix}-full.png`, fullPage: true });
    } else {
      await page.getByTestId('board').evaluate((el) => (el.scrollLeft = el.clientWidth));
      await page.waitForTimeout(800);
      await page.screenshot({ path: `${out}/web-${view}-${suffix}-2.png` });
    }
    if (view === 'board' && scale === 100) {
      await page.getByTestId('project-more').click();
      await page.waitForTimeout(800);
      await page.screenshot({ path: `${out}/web-menu-${suffix}.png` });
    }
    await page.close();
  }
  await context.close();
}
await browser.close();
