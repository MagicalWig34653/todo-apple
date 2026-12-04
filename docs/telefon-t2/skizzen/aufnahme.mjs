// Baut die Skizzen (Wireframes) zu Telefon T2 als HTML und nimmt sie als PNG auf.
//   node docs/telefon-t2/skizzen/aufnahme.mjs [Szenen-Teilname]
// Schreibt skizzen/<szene>-<iphone|mac>.png: links hell, rechts dunkel, mit „Hier prüfen“-Zeile.
// Farben aus App/Shared/Assets.xcassets (Brand, Canvas, CanvasRaised, TextSecondary, Hairline, Purple).
// Playwright kommt aus PW_ROOT (Ordner mit node_modules/playwright, Standard: Web-Teil des Hauptrepos).
import { createRequire } from 'node:module';
import { writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const pw = process.env.PW_ROOT ?? '/Users/linolaske/Development/PhpstormProjects/todo/web';
const { chromium } = createRequire(resolve(pw, 'package.json'))('playwright');
const html = resolve(here, 'html');
mkdirSync(html, { recursive: true });
// Für das PDF: Mac-Skizzen je Schema einzeln (volle Seitenbreite statt halber) und die Texte als echte Schrift.
const pdfDir = resolve(here, 'pdf');
mkdirSync(pdfDir, { recursive: true });

// ---------- Symbole (Umrisse im Stil der SF Symbols, 24er Raster) ----------
const P = {
	phone: '<path d="M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7c.1.9.4 1.8.7 2.7a2 2 0 0 1-.5 2.1L8 9.8a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.5c.9.3 1.8.6 2.7.7a2 2 0 0 1 1.7 2z" fill="currentColor" stroke="none"/>',
	phoneDown: '<path d="M3.5 14.3c-.6-.6-.6-1.6 0-2.2C6 9.7 8.9 8.5 12 8.5s6 1.2 8.5 3.6c.6.6.6 1.6 0 2.2l-1.6 1.6c-.5.5-1.3.6-1.9.2l-1.9-1.2c-.4-.3-.7-.8-.7-1.3v-1.7a10 10 0 0 0-4.8 0v1.7c0 .5-.3 1-.7 1.3L7 16.1c-.6.4-1.4.3-1.9-.2z" fill="currentColor" stroke="none"/>',
	mic: '<path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3z" fill="currentColor"/><path d="M19 10v2a7 7 0 0 1-14 0v-2M12 19v3"/>',
	micOff: '<path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3z" fill="currentColor"/><path d="M19 10v2a7 7 0 0 1-14 0v-2M12 19v3M3 3l18 18"/>',
	keyboard: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M6 9h.01M10 9h.01M14 9h.01M18 9h.01M6 13h.01M10 13h.01M14 13h.01M18 13h.01M8 16h8"/>',
	laptop: '<rect x="4" y="4" width="16" height="11" rx="1.5"/><path d="M2 19h20"/>',
	desktop: '<rect x="2" y="3" width="20" height="13" rx="2"/><path d="M8 21h8M12 16v5"/>',
	cloud: '<path d="M17.5 19H8a6 6 0 1 1 1.3-11.9A5 5 0 0 1 19 9.5a4.5 4.5 0 0 1-1.5 9.5z"/>',
	chev: '<path d="m9 6 6 6-6 6"/>',
	back: '<path d="m15 6-6 6 6 6"/>',
	swap: '<path d="M7 4 3 8l4 4M3 8h14M17 20l4-4-4-4M21 16H7"/>',
	warn: '<path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z" fill="currentColor" stroke="none"/><path d="M12 9v4M12 17h.01" stroke="var(--on-fill)" stroke-width="2.4"/>',
	octagon: '<path d="M7.9 2h8.2L22 7.9v8.2L16.1 22H7.9L2 16.1V7.9z" fill="currentColor" stroke="none"/><path d="M12 8v4M12 16h.01" stroke="var(--on-fill)" stroke-width="2.4"/>',
	lock: '<rect x="4" y="11" width="16" height="10" rx="2" fill="currentColor" stroke="none"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
	wave: '<path d="M3 10v4M7 7v10M11 4v16M15 8v8M19 6v12"/>',
	speaker: '<path d="M11 5 6 9H2v6h4l5 4z" fill="currentColor"/><path d="M15.5 8.5a5 5 0 0 1 0 7M19 5a10 10 0 0 1 0 14"/>',
	branch: '<circle cx="6" cy="5" r="2"/><circle cx="18" cy="7" r="2"/><circle cx="6" cy="19" r="2"/><path d="M6 7v10M18 9a8 8 0 0 1-12 6"/>',
	check: '<path d="M20 6 9 17l-5-5"/>',
	spin: '<path d="M12 3a9 9 0 1 0 9 9" stroke-width="2.6"/>',
	dots: '<circle cx="5" cy="12" r="1.8" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.8" fill="currentColor" stroke="none"/><circle cx="19" cy="12" r="1.8" fill="currentColor" stroke="none"/>',
	wifiEx: '<path d="M2 8.8a15 15 0 0 1 14-3.6M5 12.6a10 10 0 0 1 9.5-2.5M8.5 16.2a5 5 0 0 1 4.5-1.3"/><path d="M20 5v7M20 16h.01" stroke-width="2.4"/><circle cx="11" cy="20" r="1.2" fill="currentColor" stroke="none"/>',
	phoneOffCircle: '<circle cx="12" cy="12" r="11" fill="currentColor" stroke="none"/><path d="M5.6 13.7c-.3-.3-.3-.9 0-1.2C7.3 10.9 9.6 10 12 10s4.7.9 6.4 2.5c.3.3.3.9 0 1.2l-1 1c-.3.3-.8.3-1.1.1l-1.2-.8c-.3-.2-.4-.5-.4-.8v-1a6 6 0 0 0-3.4 0v1c0 .3-.1.6-.4.8l-1.2.8c-.3.2-.8.2-1.1-.1z" fill="var(--on-fill)" stroke="none"/>',
	laptopSlash: '<rect x="4" y="4" width="16" height="11" rx="1.5"/><path d="M2 19h20M3 2l18 18"/>',
	hourglass: '<path d="M6 2h12M6 22h12M7 2v4l5 6-5 6v4M17 2v4l-5 6 5 6v4"/>',
	sparkle: '<path d="m12 3 1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/>',
	folder: '<path d="M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.7-.9L9.6 3.9A2 2 0 0 0 7.9 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2z"/>',
	cal: '<rect width="18" height="18" x="3" y="4" rx="2"/><path d="M8 2v4M16 2v4M3 10h18"/>',
	search: '<circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/>',
	gear: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
	brain: '<path d="M3 10v4M7 7v10M11 4v16M15 8v8M19 6v12"/>',
};
const I = (n, cls = '') => `<svg class="i ${cls}" viewBox="0 0 24 24" aria-hidden="true">${P[n]}</svg>`;

const CSS = `
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:-apple-system,"SF Pro Text","Helvetica Neue",sans-serif;background:#ECECEE;color:#111;-webkit-font-smoothing:antialiased}
.sheetwrap{padding:28px 32px 32px;display:inline-block}
.cap{max-width:100%;margin-bottom:18px}
.cap h1{font-size:22px;font-weight:700;letter-spacing:-.2px}
.cap p{font-size:16px;margin-top:6px;color:#333}
.cap p b{color:#9B2C22}
.pair{display:inline-flex;gap:32px;align-items:flex-start}
.col h2{font-size:14px;font-weight:600;color:#555;margin:0 0 8px 4px;text-transform:uppercase;letter-spacing:.6px}
.light{--bg:#FFFFFF;--raised:#F7F7F7;--group:#F2F2F7;--cell:#FFFFFF;--text:#000;--sec:#666669;--hair:#E8E8E8;--brand:#BD3529;--onbrand:#FFF;--purple:#7152C3;--orange:#A85100;--orangebg:#FFF1E0;--red:#BF322B;--redbg:#FDECEA;--blue:#0062CC;--bluebg:#E6F0FC;--green:#248A3D;--chip:#EFEFF1;--on-fill:#FFF;--dim:rgba(0,0,0,.28);--side:#F3F3F5}
.dark{--bg:#1C1C1E;--raised:#262628;--group:#000;--cell:#1C1C1E;--text:#FFF;--sec:#A8A8AB;--hair:#38383A;--brand:#ED6E5E;--onbrand:#1C0D0D;--purple:#A68BEC;--orange:#FF9F0A;--orangebg:#3A2A12;--red:#FF6F63;--redbg:#3B1D1B;--blue:#409CFF;--bluebg:#13283F;--green:#30D158;--chip:#2C2C2E;--on-fill:#1C1C1E;--dim:rgba(0,0,0,.55);--side:#232325}
.i{width:1em;height:1em;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;flex:none}
/* Geräte */
.phone{width:390px;height:844px;border-radius:52px;border:10px solid #1B1B1D;background:var(--bg);color:var(--text);position:relative;overflow:hidden;display:flex;flex-direction:column}
.status{height:50px;display:flex;justify-content:space-between;align-items:flex-end;padding:0 34px 6px;font-weight:600;font-size:16px;flex:none}
.status .bat{width:26px;height:12px;border:1.5px solid var(--text);border-radius:4px;position:relative}
.status .bat:after{content:"";position:absolute;inset:1.5px 4px 1.5px 1.5px;background:var(--text);border-radius:1.5px}
.mac{width:860px;height:600px;border-radius:12px;background:var(--bg);color:var(--text);overflow:hidden;display:flex;flex-direction:column;box-shadow:0 0 0 1px rgba(0,0,0,.25),0 18px 40px rgba(0,0,0,.18);position:relative}
.titlebar{height:38px;display:flex;align-items:center;gap:8px;padding:0 14px;border-bottom:1px solid var(--hair);background:var(--raised);flex:none;font-size:13px;font-weight:600}
.dot{width:12px;height:12px;border-radius:50%}
.macbody{flex:1;display:flex;min-height:0}
.side{width:200px;background:var(--side);border-right:1px solid var(--hair);padding:12px 10px;display:flex;flex-direction:column;gap:2px;font-size:13.5px}
.side .it{display:flex;align-items:center;gap:8px;padding:6px 8px;border-radius:6px;color:var(--text)}
.side .it .i{font-size:15px;color:var(--brand)}
.side .it.on{background:var(--brand);color:var(--onbrand)}
.side .it.on .i{color:var(--onbrand)}
.side .lbl{font-size:11px;font-weight:600;color:var(--sec);padding:10px 8px 4px}
.content{flex:1;display:flex;flex-direction:column;min-width:0;position:relative}
/* Gesprächsbildschirm */
.call{flex:1;display:flex;flex-direction:column;align-items:center;padding:6px 22px 26px;min-height:0}
.callhead{width:100%;display:flex;justify-content:space-between;align-items:baseline;margin:8px 0 14px}
.callhead h3{font-size:28px;font-weight:700;letter-spacing:-.3px}
.callhead .t{font-variant-numeric:tabular-nums;color:var(--sec);font-size:17px}
.pill{display:inline-flex;align-items:center;gap:8px;padding:9px 14px;border-radius:999px;background:var(--chip);font-size:16px;font-weight:600}
.pill .i{font-size:18px;color:var(--purple)}
.pill .c{font-size:13px;color:var(--sec)}
.pill.warn{background:var(--orangebg);color:var(--orange)}
.pill.warn .i,.pill.warn .c{color:var(--orange)}
.note{margin-top:12px;display:flex;gap:10px;align-items:flex-start;padding:11px 14px;border-radius:14px;font-size:15px;line-height:1.35;max-width:340px}
.note .i{font-size:18px;margin-top:1px}
.note.info{background:var(--bluebg);color:var(--text)} .note.info .i{color:var(--blue)}
.note.warn{background:var(--orangebg);color:var(--text)} .note.warn .i{color:var(--orange)}
.note.lock{background:var(--chip);color:var(--text)} .note.lock .i{color:var(--sec)}
.mid{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:14px;text-align:center}
.bars{display:flex;gap:6px;align-items:center;height:96px}
.bars span{width:9px;border-radius:5px;background:var(--purple)}
.state{display:flex;align-items:center;gap:8px;font-size:20px;font-weight:600}
.state .i{color:var(--purple);font-size:22px}
.said{font-size:17px;color:var(--sec);line-height:1.4;max-width:320px}
.btns{display:flex;gap:34px;justify-content:center}
.rb{display:flex;flex-direction:column;align-items:center;gap:8px;font-size:13px;color:var(--text)}
.rb b{width:68px;height:68px;border-radius:50%;background:var(--chip);display:flex;align-items:center;justify-content:center}
.rb b .i{font-size:28px}
.rb.end b{background:#E0352B;color:#fff}
.rb.end b .i{font-size:40px}
.rb.dis{opacity:.4}
/* Brain-Bildschirm */
.nav{display:flex;justify-content:space-between;align-items:center;padding:4px 18px 0;flex:none}
.circ{width:44px;height:44px;border-radius:50%;border:1px solid var(--hair);display:flex;align-items:center;justify-content:center;font-size:22px;background:var(--bg)}
.callbtn{display:inline-flex;align-items:center;gap:7px;padding:9px 15px;border-radius:999px;background:var(--chip);color:var(--brand);font-weight:600;font-size:16px}
.callbtn .i{font-size:17px}
.bigtitle{font-size:34px;font-weight:700;letter-spacing:-.4px;padding:6px 20px 8px;flex:none}
.feed{flex:1;padding:4px 16px;display:flex;flex-direction:column;gap:10px;overflow:hidden;font-size:16px}
.bub{max-width:80%;padding:10px 14px;border-radius:18px;line-height:1.35}
.bub.me{align-self:flex-end;background:var(--brand);color:var(--onbrand)}
.bub.bot{align-self:flex-start;background:var(--chip)}
.bub small{display:block;font-size:12px;margin-top:3px}
.sysline{align-self:center;font-size:13px;color:var(--sec);text-align:center;display:flex;gap:6px;align-items:center}
.sysline .i{font-size:14px}
.callrow{display:flex;align-items:center;gap:10px;padding:10px 12px;border:1px solid var(--hair);border-radius:14px;font-size:14px;color:var(--sec)}
.callrow .i{font-size:17px;color:var(--purple)}
.callrow .grow{flex:1}
.callrow b{color:var(--text);font-weight:600}
.box{margin:0 14px 10px;padding:13px 14px;border-radius:16px;background:var(--redbg);display:flex;gap:11px;font-size:15px;line-height:1.38}
.box .i{color:var(--red);font-size:22px;margin-top:1px}
.box h4{font-size:16px;margin-bottom:3px}
.box .sub{color:var(--sec);margin-top:6px;font-size:14px}
.composer{display:flex;gap:10px;align-items:center;padding:8px 14px 10px;border-top:1px solid var(--hair);background:var(--raised);flex:none}
.field{flex:1;height:48px;border-radius:24px;background:var(--bg);border:1px solid var(--hair);display:flex;align-items:center;padding:0 18px;color:var(--sec);font-size:17px}
.micb{width:54px;height:54px;border-radius:50%;background:var(--brand);color:var(--onbrand);display:flex;align-items:center;justify-content:center;font-size:24px;flex:none}
.tabs{display:flex;justify-content:space-around;padding:8px 10px 22px;background:var(--raised);flex:none;font-size:11.5px;font-weight:600}
.tabs span{display:flex;flex-direction:column;align-items:center;gap:3px;color:var(--text)}
.tabs .i{font-size:22px}
.tabs .on{color:var(--brand)}
/* Blatt */
.dimmer{position:absolute;inset:0;background:var(--dim)}
.sheet{position:absolute;left:0;right:0;bottom:0;background:var(--bg);border-radius:26px 26px 0 0;padding:12px 24px 34px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:10px}
.grab{width:38px;height:5px;border-radius:3px;background:var(--hair);margin-bottom:10px}
.sheet .ic{font-size:52px;color:var(--sec)}
.sheet h4{font-size:21px;font-weight:700}
.sheet p{font-size:16px;line-height:1.4;color:var(--sec)}
.pbtn{width:100%;padding:14px;border-radius:14px;background:var(--brand);color:var(--onbrand);font-weight:600;font-size:17px}
.sbtn{width:100%;padding:14px;border-radius:14px;background:var(--chip);color:var(--brand);font-weight:600;font-size:17px}
/* Höhe so, dass die Unterkante zwischen zwei Verlaufszeilen liegt und keine Schrift anschneidet. */
.macsheet{position:absolute;left:50%;top:0;transform:translateX(-50%);width:390px;min-height:254px;justify-content:center;background:var(--bg);border-radius:0 0 14px 14px;box-shadow:0 12px 30px rgba(0,0,0,.3);padding:22px 24px 20px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:10px;border:1px solid var(--hair);border-top:none}
.macsheet .ic{font-size:44px;color:var(--sec)}
.macsheet h4{font-size:17px}
.macsheet p{font-size:14px;line-height:1.4;color:var(--sec)}
.macsheet .row{display:flex;gap:10px;justify-content:flex-end;width:100%;margin-top:6px}
.mbtn{white-space:nowrap;padding:6px 14px;border-radius:7px;font-size:13.5px;font-weight:500;background:var(--chip)}
.mbtn.p{background:var(--brand);color:var(--onbrand)}
/* Einstellungen */
.group{flex:1;background:var(--group);padding:0 16px;overflow:hidden}
.ghead{font-size:13px;color:var(--sec);text-transform:uppercase;letter-spacing:.3px;padding:18px 16px 7px}
.gfoot{font-size:13px;color:var(--sec);padding:7px 16px 0;line-height:1.35}
.cells{background:var(--cell);border-radius:12px;overflow:hidden}
.cell{display:flex;gap:12px;align-items:center;padding:11px 16px;border-bottom:1px solid var(--hair);font-size:16px}
.cell:last-child{border-bottom:none}
.cell .i.lead{font-size:20px;color:var(--purple)}
.cell .txt{flex:1}
.cell .txt small{display:block;font-size:13px;color:var(--sec);margin-top:2px}
.cell .ok{color:var(--brand);font-size:20px}
.g{width:8px;height:8px;border-radius:50%;background:var(--green);display:inline-block;margin:0 2px 1px 3px;vertical-align:middle}
.gr{width:8px;height:8px;border-radius:50%;background:var(--sec);display:inline-block;margin:0 2px 1px 3px;vertical-align:middle}
.meter{padding:14px 16px}
.meter .big{font-size:22px;font-weight:700}
.track{height:10px;border-radius:5px;background:var(--chip);margin:10px 0 10px;overflow:hidden}
.track span{display:block;height:100%;background:var(--purple);border-radius:5px}
.meter p{font-size:14px;color:var(--sec);line-height:1.5}
.navsmall{display:flex;align-items:center;gap:6px;padding:6px 14px 0;color:var(--brand);font-size:17px;flex:none}
.navsmall .i{font-size:22px}
.settitle{font-size:30px;font-weight:700;padding:4px 20px 0;background:var(--group);flex:none}
.macset{flex:1;background:var(--group);padding:6px 24px;overflow:hidden}
/* Rückfrage Weg (Szene 03) */
.pill.off .i{color:var(--sec)}
.ask{margin-top:12px;padding:12px 14px;border-radius:14px;background:var(--bluebg);max-width:346px;width:100%;font-size:15px;line-height:1.35}
.ask .q{display:flex;gap:10px;align-items:flex-start;font-weight:600}
.ask .q .i{color:var(--blue);font-size:18px;margin-top:1px}
.ask small{display:block;font-weight:400;font-size:13px;color:var(--text);margin-top:2px}
.ask .row{display:flex;gap:8px;margin-top:10px}
.ask .row span{flex:1;text-align:center;padding:9px 6px;border-radius:10px;font-weight:600;font-size:14.5px;background:var(--bg);color:var(--brand)}
.ask .row span.p{background:var(--brand);color:var(--onbrand)}
.said small{display:block;font-size:14px;margin-top:4px}
/* Ausschnitte (mehrere Zustände untereinander) */
.snip{width:390px;background:var(--group);color:var(--text);border-radius:22px;padding:6px 16px 18px;border:1px solid var(--hair)}
.snip .slabel{display:inline-block;margin:16px 0 2px;padding:3px 9px;border-radius:6px;background:var(--text);color:var(--bg);font-size:12px;font-weight:700;letter-spacing:.3px}
.snip .ghead{padding-left:16px}
.loadrow{display:flex;align-items:center;gap:10px;color:var(--sec);font-size:15px;padding:16px}
.loadrow .i{font-size:20px}
.errrow{padding:14px 16px;font-size:15px;line-height:1.4}
.errrow .lnk{display:block;margin-top:8px;color:var(--brand);font-weight:600}
.snip .sheet{position:relative;border-radius:22px;margin-top:6px;padding:20px 20px 20px}
/* Varianten der Anzeige */
.foot{width:100%;margin-bottom:22px;padding:12px 14px;border-radius:14px;background:var(--chip);font-size:15px}
.foot .l{display:flex;align-items:center;gap:8px;font-weight:600}
.foot .l .i{color:var(--purple);font-size:18px}
.foot .l .c{margin-left:auto;font-weight:400;color:var(--sec);font-size:14px}
.foot .track{height:6px;margin:9px 0 0}
.mini{display:inline-flex;align-items:center;gap:5px;font-size:15px;color:var(--sec);margin-left:10px}
.mini .i{color:var(--purple);font-size:17px}
`;

// ---------- Bausteine ----------
const bars = (hs) => `<div class="bars">${hs.map((h) => `<span style="height:${h}px"></span>`).join('')}</div>`;
const waveListen = bars([18, 34, 56, 80, 62, 40, 70, 92, 58, 30, 48, 24, 14]);
const waveSpeak = bars([22, 46, 70, 52, 86, 64, 38, 74, 50, 28, 40, 20, 12]);
const waveQuiet = bars([10, 14, 18, 12, 20, 14, 10, 16, 12, 10, 14, 10, 8]);

const pill = (icon, text, cost = '', cls = '') => `<div class="pill ${cls}">${I(icon)}<span>${text}</span>${cost ? `<span class="c">· ${cost}</span>` : ''}${I('chev')}</div>`;
const note = (cls, icon, text) => `<div class="note ${cls}">${I(icon)}<span>${text}</span></div>`;
const state = (icon, text) => `<div class="state">${I(icon)}<span>${text}</span></div>`;
const btnsOf = (dis = '') => `<div class="btns"><div class="rb ${dis}">${'<b>' + I('micOff') + '</b>'}Stumm</div><div class="rb ${dis}"><b>${I('keyboard')}</b>Tastatur</div><div class="rb end"><b>${I('phoneDown')}</b>Beenden</div></div>`;
const btns = btnsOf();

function callScreen({ pillHtml = '', notes = '', wave, st, said = '', foot = '', head = '', disabled = false, time = '02:14' }) {
	return `<div class="call"><div class="callhead"><h3>Gespräch</h3><span class="t">${head}${time}</span></div>
	${pillHtml}${notes}
	<div class="mid">${wave}${st}${said ? `<div class="said">${said}</div>` : ''}</div>${foot}${disabled ? btnsOf('dis') : btns}</div>`;
}

const feedConv = `
	<div class="bub me">Wie steht es um den Build von Todolino?<small>gesprochen</small></div>
	<div class="bub bot">Der Build von heute Mittag ist grün. Er liegt seit 13 Uhr in TestFlight.</div>
	<div class="callrow">${I('phone')}<span class="grow"><b>Gespräch</b> · heute, 14:32 · 6 Min. · OpenAI · 0,14 €</span>${I('chev')}</div>
	<div class="sysline">${I('octagon')}Monatsgrenze für OpenAI erreicht. Weiter mit Text.</div>`;

function brainPhone({ feed = feedConv, box = '', overlay = '' }) {
	return `<div class="nav"><span class="circ">${I('back')}</span><span class="callbtn">${I('phone')}Gespräch</span></div>
	<div class="bigtitle">Brain</div><div class="feed">${feed}</div>${box}
	<div class="composer"><div class="field">Nachricht an das Brain</div><div class="micb">${I('mic')}</div></div>
	<div class="tabs"><span class="on">${I('sparkle')}Für dich</span><span>${I('folder')}Projekte</span><span>${I('cal')}Planen</span><span>${I('search')}Suche</span></div>${overlay}`;
}
function brainMac({ feed = feedConv, box = '', overlay = '' }) {
	return `<div class="nav" style="padding:12px 18px 0"><span class="bigtitle" style="padding:0">Brain</span><span class="callbtn">${I('phone')}Gespräch</span></div>
	<div class="feed" style="padding:14px 22px">${feed}</div>${box}
	<div class="composer"><div class="field">Nachricht an das Brain</div><div class="micb">${I('mic')}</div></div>${overlay}`;
}

const boxLimit = `<div class="box">${I('octagon')}<div><h4>Monatsgrenze erreicht</h4>5&nbsp;€ von 5&nbsp;€ für OpenAI sind verbraucht. Lino kann die Grenze anheben. Bis dahin kannst du schreiben.<div class="sub">Über Linos MacBook Pro geht es weiter, sobald der Mac an ist.</div></div></div>`;

const noWayText = 'Linos MacBook Pro ist nicht erreichbar, und die Monatsgrenze für OpenAI ist erreicht. Schalte den Mac ein oder schreib dem Brain.';
const sheetPhone = `<div class="dimmer"></div><div class="sheet"><div class="grab"></div>${I('phoneOffCircle', 'ic')}<h4>Gerade kein Gespräch möglich</h4><p>${noWayText}</p><div class="pbtn">Erneut versuchen</div><div class="sbtn">Nachricht schreiben</div></div>`;
const feedText = `
	<div class="bub me">Wie steht es um den Build von Todolino?</div>
	<div class="bub bot">Der Build von heute Mittag ist grün. Er liegt seit 13 Uhr in TestFlight.</div>`;
const lockText = 'Lino kann das in den Freigaben einschalten. Schreiben kannst du dem Brain jederzeit.';
const sheetLockPhone = `<div class="dimmer"></div><div class="sheet"><div class="grab"></div>${I('lock', 'ic')}<h4>Gespräche sind für dich nicht freigeschaltet</h4><p>${lockText}</p><div class="pbtn">Nachricht schreiben</div></div>`;
const sheetLockMac = `<div class="dimmer" style="background:rgba(0,0,0,.12)"></div><div class="macsheet">${I('lock', 'ic')}<h4>Gespräche sind für dich nicht freigeschaltet</h4><p>${lockText}</p><div class="row"><span class="mbtn p">Nachricht schreiben</span></div></div>`;
const sheetMac = `<div class="dimmer" style="background:rgba(0,0,0,.12)"></div><div class="macsheet">${I('phoneOffCircle', 'ic')}<h4>Gerade kein Gespräch möglich</h4><p>${noWayText}</p><div class="row"><span class="mbtn">Nachricht schreiben</span><span class="mbtn p">Erneut versuchen</span></div></div>`;

const settingsGroups = `
	<div class="ghead">Weg</div>
	<div class="cells">
		<div class="cell">${I('branch', 'lead')}<div class="txt">Automatisch<small>Über deinen Mac, wenn er an ist. Sonst über OpenAI.</small></div></div>
		<div class="cell">${I('laptop', 'lead')}<div class="txt">Linos MacBook Pro<small>Kostet nichts. <span class="g"></span> Erreichbar.</small></div>${I('check', 'ok')}</div>
		<div class="cell">${I('desktop', 'lead')}<div class="txt">Mac mini Büro<small>Kostet nichts. <span class="gr"></span> Nicht erreichbar, zuletzt vor 2 Stunden.</small></div></div>
		<div class="cell">${I('cloud', 'lead')}<div class="txt">OpenAI<small>Geht immer. Kostet Geld, siehe Verbrauch.</small></div></div>
	</div>
	<div class="gfoot">Der Weg gilt für deine Gespräche auf allen Geräten.</div>
	<div class="ghead">Verbrauch in diesem Monat</div>
	<div class="cells"><div class="meter"><div class="big">1,20&nbsp;€ von 5&nbsp;€</div><div class="track"><span style="width:24%"></span></div>
		<p>Dezember 2026 · 14 Gespräche · 38 Minuten über OpenAI<br>Ab dem 1.1.2027 zählt der Verbrauch neu.<br>Die Monatsgrenze legt Lino fest.</p></div></div>`;

// ---------- Szenen ----------
const S = [
	{
		id: '01-gespraech-lokal', title: 'Szene 01 · Gespräch läuft über den Mac (Weg lokal)',
		check: 'Plakette oben zeigt den Weg „Lokal · Linos MacBook Pro“ (kostet nichts, kein Betrag). Darunter Wellenform, „Ich höre zu“ und die Knöpfe Stumm, Tastatur, Beenden.',
		body: () => callScreen({ pillHtml: pill('laptop', 'Lokal · Linos MacBook Pro'), wave: waveListen, st: state('wave', 'Ich höre zu') }),
	},
	{
		id: '02-gespraech-openai', title: 'Szene 02 · Gespräch läuft über OpenAI, mit Verbrauch',
		check: 'Plakette „OpenAI · 1,20 € von 5 €“ zeigt Weg und Monatsverbrauch. Der feste Hinweis darunter erscheint nur für Personen mit Kubus-Projekten.',
		body: () => callScreen({ pillHtml: pill('cloud', 'OpenAI', '1,20&nbsp;€ von 5&nbsp;€'), notes: note('lock', 'lock', 'Über OpenAI bitte keine Patientendaten nennen.'), wave: waveSpeak, st: state('speaker', 'Brain spricht'), said: 'Der Build von heute Mittag ist grün.' }),
	},
	{
		id: '03-weg-wechsel', title: 'Szene 03 · Mac fällt aus: Rückfrage vor dem Wechsel auf OpenAI',
		check: 'Plakette zeigt grau, dass der Mac weg ist. Darunter die Frage „Dein Mac ist weg. Über OpenAI weiter?“ mit Kosten und zwei Knöpfen; die Stimme stellt dieselbe Frage, „Ja“/„Nein“ geht auch. Ohne Antwort endet das Gespräch nach 10 s mit Text.',
		body: () => callScreen({ pillHtml: `<div class="pill off">${I('laptopSlash')}<span>Mac nicht erreichbar</span></div>`, notes: `<div class="ask"><div class="q">${I('swap')}<span>Dein Mac ist weg. Über OpenAI weiter?<small>Kostet Geld. Diesen Monat 1,20&nbsp;€ von 5&nbsp;€.</small></span></div><div class="row"><span class="p">Über OpenAI weiter</span><span>Mit Text weiter</span></div></div>`, wave: waveQuiet, st: state('speaker', 'Brain fragt'), said: 'Sag „Ja“ oder „Nein“.' }),
	},
	{
		id: '04-deckel-bald', title: 'Szene 04 · Monatsgrenze fast erreicht (ab 80 %)',
		check: 'Plakette wird orange mit Warnsymbol, der Hinweis nennt den Restbetrag und was danach passiert. Farbe nie allein: Symbol und Text tragen die Warnung.',
		body: () => callScreen({ pillHtml: pill('warn', 'OpenAI', '4,10&nbsp;€ von 5&nbsp;€', 'warn'), notes: note('warn', 'warn', 'Noch 0,90&nbsp;€ für diesen Monat. Danach geht es mit Text weiter.'), wave: waveListen, st: state('wave', 'Ich höre zu') }),
	},
	{
		id: '05-deckel-erreicht', title: 'Szene 05 · Monatsgrenze erreicht: weiter nur mit Text',
		check: 'Nach dem Gespräch: Statuszeile im Verlauf, roter Kasten über dem Textfeld (wer die Grenze anhebt, wie es weitergeht), Knopf „Gespräch“ oben bleibt aktiv wie in Szene 06 (Tippen öffnet das Blatt mit dem Grund). Schreiben und Mikrofon bleiben.',
		phone: () => brainPhone({ box: boxLimit }), mac: () => brainMac({ box: boxLimit }),
	},
	{
		id: '06-kein-weg', title: 'Szene 06 · Gerade kein Gespräch möglich (Mac aus und Grenze erreicht)',
		check: 'Nach Tippen auf „Gespräch“ erklärt ein Blatt den Grund und bietet „Erneut versuchen“ und „Nachricht schreiben“. Der Knopf ist nie tot.',
		phone: () => brainPhone({ overlay: sheetPhone }), mac: () => brainMac({ overlay: sheetMac }),
	},
	{
		id: '07-einstellungen-weg', title: 'Szene 07 · Einstellungen „Gespräch“: Weg wählen und Verbrauch',
		check: 'Weg-Auswahl mit Erreichbarkeit (Punkt und Wort), nur freigegebene Macs. Darunter Verbrauch dieses Monats mit Balken; die Grenze legt Lino fest.',
		phone: () => `<div class="navsmall" style="background:var(--group)">${I('back')}Sprache</div><div class="settitle">Gespräch</div><div class="group">${settingsGroups}</div>`,
		mac: () => `<div class="macset"><div class="bigtitle" style="padding:8px 0 0">Gespräch</div>${settingsGroups}</div>`,
	},
	{
		id: '10-verbinden', title: 'Zustand Laden · Gespräch wird verbunden (Z1)',
		check: 'Plakette „Weg wird gewählt …“ mit drehendem Kreis, Mitte „Verbinde …“, noch keine Gesprächszeit. Stumm und Tastatur ausgegraut, Beenden geht schon. Nach 8 s ohne Erfolg kommt das Blatt aus Szene 06.',
		body: () => callScreen({ pillHtml: `<div class="pill">${I('spin')}<span>Weg wird gewählt …</span></div>`, wave: waveQuiet, st: state('dots', 'Verbinde …'), disabled: true, time: '' }),
	},
	{
		id: '11-verbindung-unterbrochen', title: 'Zustand Fehler · Verbindung unterbrochen (Z10)',
		check: 'Symbol und Text sagen, was los ist und dass die App es von selbst wieder versucht (10 s). Der Weg bleibt stehen. Danach endet das Gespräch mit Hinweis, offene Antworten kommen als Text.',
		body: () => callScreen({ pillHtml: pill('laptop', 'Lokal · Linos MacBook Pro'), wave: waveQuiet, st: state('wifiEx', 'Verbindung unterbrochen'), said: 'Ich versuche es wieder …' }),
	},
	{
		id: '12-ohne-recht', title: 'Zustand ohne Recht · Gespräche nicht freigeschaltet (Szene 06, Fall d)',
		check: 'Wer das Recht „Sprache nutzen“ nicht hat, sieht den Knopf „Gespräch“ trotzdem; nach Tippen erklärt das Blatt, wer freischaltet, und bietet Schreiben an. Kein toter Knopf.',
		phone: () => brainPhone({ feed: feedText, overlay: sheetLockPhone }), mac: () => brainMac({ feed: feedText, overlay: sheetLockMac }),
	},
	{
		id: '13-einstellungen-zustaende', devices: ['ausschnitt'], title: 'Einstellungen „Gespräch“ · Verbrauch leer, Laden und Fehler',
		check: 'Ausschnitt des Abschnitts „Verbrauch in diesem Monat“ aus Szene 07 in drei Zuständen. Leer zeigt 0,00 € und einen leeren Balken; Laden einen drehenden Kreis; Fehler sagt, was los ist, und bietet „Erneut laden“. Der Abschnitt „Weg“ darüber bleibt jeweils sichtbar.',
		snip: () => `<div class="slabel">LEER</div><div class="ghead">Verbrauch in diesem Monat</div><div class="cells"><div class="meter"><div class="big">0,00&nbsp;€ von 5&nbsp;€</div><div class="track"></div><p>Noch kein Verbrauch in diesem Monat.<br>Die Monatsgrenze legt Lino fest.</p></div></div>
		<div class="slabel">LADEN</div><div class="ghead">Verbrauch in diesem Monat</div><div class="cells"><div class="loadrow">${I('spin')}Verbrauch wird geladen …</div></div>
		<div class="slabel">FEHLER</div><div class="ghead">Verbrauch in diesem Monat</div><div class="cells"><div class="errrow">Der Verbrauch lässt sich gerade nicht laden.<span class="lnk">Erneut laden</span></div></div>`,
	},
	{
		id: '14-kein-weg-faelle', devices: ['ausschnitt'], title: 'Szene 06 · Fälle b, c und e (Blatt nach Tippen auf „Gespräch“)',
		check: 'Gleicher Aufbau wie Fall a (Szene 06), nur Symbol, Überschrift, Text und Knöpfe wechseln. b: Weg fest auf einen Mac, der aus ist. c: alle Macs belegt und Grenze erreicht. e: kein Netz. Auf dem Mac stehen dieselben Texte im Blatt am Fenster.',
		snip: () => [
			['B', 'laptopSlash', 'Linos MacBook Pro ist nicht erreichbar', 'Schalte den Mac ein oder wähle einen anderen Weg.', ['Erneut versuchen', 'Weg ändern']],
			['C', 'hourglass', 'Gerade kein Gespräch möglich', 'Alle Macs sind beschäftigt, und die Monatsgrenze für OpenAI ist erreicht. Versuch es gleich noch einmal oder schreib dem Brain.', ['Erneut versuchen', 'Nachricht schreiben']],
			['E', 'wifiEx', 'Keine Verbindung', 'Das Gespräch konnte nicht beginnen. Prüfe dein Netz und versuch es noch einmal.', ['Erneut versuchen']],
		].map(([k, ic, h, t, b]) => `<div class="slabel">FALL ${k}</div><div class="sheet">${I(ic, 'ic')}<h4>${h}</h4><p>${t}</p><div class="pbtn">${b[0]}</div>${b[1] ? `<div class="sbtn">${b[1]}</div>` : ''}</div>`).join(''),
	},
	{
		id: '08-variante-b-fusszeile', title: 'Variante B · Weg und Verbrauch als Leiste über den Knöpfen',
		check: 'Gleiche Lage wie Szene 02, aber ohne Plakette oben: Weg und Verbrauch stehen mit Balken unten über den Knöpfen. Vergleiche mit Szene 02 (Variante A, Empfehlung).',
		body: () => callScreen({ wave: waveSpeak, st: state('speaker', 'Brain spricht'), said: 'Der Build von heute Mittag ist grün.', foot: `<div class="foot"><div class="l">${I('cloud')}OpenAI<span class="c">diesen Monat 1,20&nbsp;€ von 5&nbsp;€</span></div><div class="track"><span style="width:24%"></span></div></div>` }),
	},
	{
		id: '09-variante-c-symbol', title: 'Variante C · Nur ein kleines Symbol, Verbrauch erst beim Tippen',
		check: 'Gleiche Lage wie Szene 02, aber nur Wolke und „OpenAI“ klein neben der Zeit. Den Betrag sieht man erst nach Tippen oder in den Einstellungen. Vergleiche mit Szene 02 (Variante A, Empfehlung).',
		body: () => callScreen({ wave: waveSpeak, st: state('speaker', 'Brain spricht'), said: 'Der Build von heute Mittag ist grün.', head: `<span class="mini">${I('cloud')}OpenAI</span>&nbsp;&nbsp;` }),
	},
];

function phoneFrame(theme, inner) {
	return `<div class="phone ${theme}"><div class="status"><span>9:41</span><span class="bat"></span></div>${inner}</div>`;
}
function macFrame(theme, inner, settings = false) {
	const items = settings
		? `<div class="lbl">Einstellungen</div><div class="it">${I('gear')}Allgemein</div><div class="it">${I('phone')}Mitteilungen</div><div class="it on">${I('wave')}Sprache</div>`
		: `<div class="it">${I('sparkle')}Für dich</div><div class="it">${I('folder')}Projekte</div><div class="it">${I('cal')}Planen</div><div class="it">${I('search')}Suche</div><div class="it on" style="margin-top:10px">${I('wave')}Brain</div>`;
	return `<div class="mac ${theme}"><div class="titlebar"><span class="dot" style="background:#FF5F57"></span><span class="dot" style="background:#FEBC2E"></span><span class="dot" style="background:#28C840"></span><span style="margin-left:14px">Todolino${settings ? ' – Einstellungen' : ''}</span></div>
	<div class="macbody"><div class="side">${items}</div><div class="content">${inner}</div></div></div>`;
}

function page(s, dev) {
	const one = (theme) => {
		if (dev === 'ausschnitt') return `<div class="snip ${theme}">${s.snip()}</div>`;
		if (dev === 'iphone') return phoneFrame(theme, s.phone ? s.phone() : s.body());
		return macFrame(theme, s.mac ? s.mac() : s.body(), s.id.startsWith('07'));
	};
	const devName = { iphone: 'iPhone', mac: 'Mac-App', ausschnitt: 'Ausschnitt iPhone' }[dev];
	return `<!doctype html><html lang="de"><head><meta charset="utf-8"><title>${s.id}-${dev}</title><style>${CSS}</style></head><body>
	<div class="sheetwrap" id="shot"><div class="cap"><h1>${s.title} · ${devName}</h1><p><b>Hier prüfen:</b> ${s.check}</p></div>
	<div class="pair"><div class="col"><h2>Hell</h2>${one('light')}</div><div class="col"><h2>Dunkel</h2>${one('dark')}</div></div></div></body></html>`;
}

const only = process.argv[2];
const browser = await chromium.launch();
for (const s of S.filter((x) => !only || x.id.includes(only))) {
	for (const dev of s.devices ?? ['iphone', 'mac']) {
		const file = resolve(html, `${s.id}-${dev}.html`);
		writeFileSync(file, page(s, dev));
		const p = await browser.newPage({ deviceScaleFactor: dev === 'mac' ? 1.5 : 2, viewport: { width: 2000, height: 1200 } });
		await p.goto(pathToFileURL(file).href);
		// Die Beschriftung darf nicht breiter als das Bildpaar werden.
		await p.evaluate(() => { const w = document.querySelector('.pair').offsetWidth; document.querySelector('.cap').style.width = w + 'px'; });
		const out = resolve(here, `${s.id}-${dev}.png`);
		await (await p.$('#shot')).screenshot({ path: out });
		if (dev === 'mac') {
			const cols = await p.$$('.col > .mac');
			await cols[0].screenshot({ path: resolve(pdfDir, `${s.id}-mac-hell.png`) });
			await cols[1].screenshot({ path: resolve(pdfDir, `${s.id}-mac-dunkel.png`) });
		}
		await p.close();
		console.log(out);
	}
}
await browser.close();
if (!only) writeFileSync(resolve(pdfDir, 'texte.json'), JSON.stringify(Object.fromEntries(S.map((x) => [x.id, { title: x.title, check: x.check }])), null, 1) + '\n');
