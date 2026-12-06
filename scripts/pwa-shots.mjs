// PWA pictures for the side-by-side evidence (card 1B8D2CE0), taken against the SAME backend, account and day as the
// app pictures of GeruestUITests.testTourScreens: scripts/ui-tests.sh runs it as TODO_UITEST_POST_CMD.
// Needs TODO_UITEST_SERVER and TODO_UITEST_TOKEN (set by ui-tests.sh), TODO_TOUR_OUT (folder) and PLAYWRIGHT_DIR
// (a web/ folder with node_modules/@playwright/test). The backend serves the built PWA (WEB_ROOT). The seeded session
// token is sent as a bearer header; the PWA only needs its "had a session" hint to start signed in.
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const require = createRequire(`${process.env.PLAYWRIGHT_DIR}/package.json`);
const { chromium } = require('@playwright/test');
const base = process.env.TODO_UITEST_SERVER, token = process.env.TODO_UITEST_TOKEN, out = process.env.TODO_TOUR_OUT;
if (!base || !token || !out) throw new Error('TODO_UITEST_SERVER, TODO_UITEST_TOKEN and TODO_TOUR_OUT are required');
mkdirSync(out, { recursive: true });

const devices = {
  iphone: { viewport: { width: 393, height: 852 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true },
  ipad: { viewport: { width: 820, height: 1180 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true },
};
const pages = [
  ['fuer-dich', '/for-you'], ['aufgaben', '/tasks'], ['projekte', '/projects'], ['suche', '/search'],
  ['aufgaben-anstehend', '/tasks/upcoming'], ['aufgaben-als-naechstes', '/tasks/up-next'],
  ['aufgaben-eingang', '/tasks/inbox'], ['aufgaben-kalender', '/tasks/calendar'],
];
const browser = await chromium.launch();
for (const [device, opts] of Object.entries(devices)) {
  for (const scheme of ['light', 'dark']) {
    const ctx = await browser.newContext({ ...opts, colorScheme: scheme, locale: 'de-DE', timezoneId: 'Europe/Berlin',
      extraHTTPHeaders: { Authorization: `Bearer ${token}` } });
    await ctx.addInitScript(() => { try { localStorage.setItem('todo.hadSession', '1'); } catch {} });
    const page = await ctx.newPage();
    for (const [name, path] of pages) {
      await page.goto(base + path, { waitUntil: 'networkidle' }).catch(() => {});
      await page.waitForTimeout(1500);
      await page.screenshot({ path: `${out}/pwa-${device}-${name}-${scheme === 'light' ? 'hell' : 'dunkel'}.png` });
    }
    await ctx.close();
  }
}
await browser.close();
console.log('pwa-shots: done');
