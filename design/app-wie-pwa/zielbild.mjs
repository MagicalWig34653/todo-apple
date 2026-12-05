// Zielbild-Entwurf (kein App-Code): iOS-Optik mit dem Aufbau der PWA. Aufruf: node zielbild.mjs <Ordner mit @playwright/test>
import { createRequire } from 'node:module';
const { chromium } = createRequire(process.argv[2] + '/package.json')('@playwright/test');
const out = new URL('bilder/', import.meta.url).pathname;
const css = dark => `:root{${dark
	? '--bg:#000;--card:#1c1c1e;--fg:#fff;--sub:#a1a1a9;--line:#38383a;--acc:#4da3ff;--on:#000;--bar:#242426;--fill:#2c2c2e;--red:#ff6961;--amber:#ffb340'
	: '--bg:#f2f2f7;--card:#fff;--fg:#000;--sub:#5f5f66;--line:#d1d1d6;--acc:#0a62d0;--on:#fff;--bar:#fff;--fill:#e9e9ee;--red:#c4271d;--amber:#8a5300'}}
*{box-sizing:border-box;margin:0}body{font:15px/1.35 -apple-system,sans-serif;background:var(--bg);color:var(--fg);height:100vh;overflow:hidden;position:relative}
.status{display:flex;justify-content:space-between;padding:16px 30px 6px;font-weight:600}
.top{display:flex;justify-content:flex-end;gap:10px;padding:6px 16px}.round{width:40px;height:40px;border-radius:20px;background:var(--bar);display:grid;place-items:center;color:var(--acc);font-size:24px;box-shadow:0 1px 6px #0002}
.me{background:#3f7d2c;color:#fff;font-size:15px;font-weight:700}main{padding:0 16px}h1{font-size:32px;margin:2px 0}.sub{color:var(--sub);font-size:13px}
.card{background:var(--card);border-radius:18px;padding:12px 14px;margin-top:10px}.row{display:flex;justify-content:space-between;align-items:center;gap:8px}
.head{display:flex;justify-content:space-between;align-items:center;margin-top:16px;font-weight:700;font-size:17px}
.seg{display:flex;background:var(--fill);border-radius:9px;padding:2px;font-size:13px;font-weight:500}.seg span{padding:4px 10px;border-radius:7px;color:var(--sub)}.seg .on{background:var(--card);color:var(--fg)}
.kind{font-size:12px;font-weight:700;color:var(--acc)}.red{color:var(--red)}b.t{display:block}
.btns{display:flex;gap:8px;margin-top:8px;flex-wrap:wrap}.btn{border-radius:18px;padding:7px 14px;background:var(--fill);color:var(--fg);font-weight:600;font-size:14px}.btn.p{background:var(--acc);color:var(--on)}
.field{margin-top:8px;border:1px solid var(--line);border-radius:18px;padding:7px 14px;color:var(--sub);font-size:14px}
.tabs{position:absolute;left:16px;right:16px;bottom:18px;background:var(--bar);border-radius:32px;display:flex;padding:6px;box-shadow:0 2px 16px #0004}
.tabs div{flex:1;text-align:center;font-size:11px;font-weight:600;padding:5px 0;border-radius:26px;color:var(--fg)}.tabs div i{display:block;font-style:normal;font-size:19px;line-height:22px}.tabs .on{background:var(--fill);color:var(--acc)}
.badge{background:var(--red);color:var(--on);border-radius:9px;padding:0 6px;font-size:11px;font-weight:700}
aside{position:absolute;top:0;bottom:0;left:0;width:262px;background:var(--card);border-right:1px solid var(--line);padding:44px 12px}aside p{padding:9px 10px;border-radius:12px;display:flex;justify-content:space-between}aside p.on{background:var(--fill);color:var(--acc);font-weight:600}
aside .add{color:var(--acc);font-weight:600}aside .acc{position:absolute;bottom:14px;left:12px;right:12px;border-top:1px solid var(--line)}
.pad main{margin-left:262px;padding:46px 40px}.skel{height:12px;border-radius:6px;background:var(--fill);margin-top:10px}`;
const now = `<div class="card row"><span><b>Jetzt</b> <span class="sub">2 laufen · 2 warten auf dich</span></span><span class="sub">›</span></div>`;
const head = `<div class="head">Braucht dich<span class="seg"><span>Für mich</span><span class="on">Alle</span></span></div>`;
const cards = `<div class="card"><span class="kind">Rückfrage</span><b class="t">Welches Titelbild soll auf die Startseite?</b><span class="sub">Website-Relaunch · Startseite neu gestalten</span><div class="btns"><span class="btn p">Werkstatt (Empfehlung)</span><span class="btn">Team vor der Tür</span></div><div class="field">Oder eigene Antwort schreiben …</div></div>
<div class="card"><span class="kind">Review</span><b class="t">Impressum ist auf dem neuen Stand.</b><span class="sub">Bitte Anschrift prüfen.</span><div class="btns"><span class="btn p">Annehmen</span><span class="btn">Änderungen anfordern</span></div></div>
<div class="card row"><span><span class="kind red">Überfällig</span><b class="t">Kartons besorgen</b><span class="sub">Umzug · 04.12.2026, 11:48</span></span><span class="btn">Erledigt</span></div>`;
const more = `<div class="head">Weitere Ansichten</div><div class="card">${['Überblick', 'Aktivität', 'Brain', 'Plätze', 'Kosteneffizienz'].map(x => `<p class="row" style="padding:5px 0">${x}<span class="sub">›</span></p>`).join('')}</div>`;
const title = `<h1>Für dich</h1><div class="sub">Was dich braucht und was in deinen Projekten passiert.</div>`;
const status = `<div class="status"><span>09:41</span><span>●●● ▮</span></div>`;
const top = `<div class="top"><span class="round">+</span><span class="round me">A</span></div>`;
const tabs = `<div class="tabs"><div class="on"><i>✦ <span class="badge">!1</span> <span class="badge" style="background:var(--acc)">1</span></i>Für dich</div><div><i>☑</i>Aufgaben</div><div><i>▤</i>Projekte</div><div><i>⌕</i>Suche</div></div>`;
const phone = body => status + top + `<main>${title}${body}</main><div style="position:absolute;left:0;right:0;bottom:0;height:80px;background:var(--bg)"></div>` + tabs;
const side = `<aside><p><b>Todolino</b> <span class="sub">🔔 ◧</span></p><p class="add">⊕ Aufgabe erstellen</p><p class="on">✦ Für dich <span><span class="badge">!1</span> <span class="badge" style="background:var(--acc)">1</span></span></p><p>☑ Aufgaben</p><p>▤ Projekte</p><p>⌕ Suche</p><p class="sub">Meine Projekte <span>＋</span></p><p># Umzug <span class="sub">3</span></p><p># Garten <span class="sub">1</span></p><p># Website-Relaunch <span class="badge">!1</span></p><p>&nbsp;&nbsp;&nbsp;# Shop <span class="sub">1</span></p><p class="acc">Alex <span class="sub">⚙</span></p></aside>`;
const skel = `<div class="card"><div class="skel" style="width:30%"></div><div class="skel"></div><div class="skel" style="width:60%"></div></div>`;
const note = (t, s, btn) => `<div class="card"><b class="t">${t}</b><span class="sub">${s}</span><div class="btns"><span class="btn p">${btn}</span></div></div>`;
const states = {
	leer: head + note('Gerade braucht dich nichts', 'Neue Rückfragen, Reviews und Fälliges stehen hier.', 'Aufgabe erstellen'),
	laden: head + `<div class="sub" style="margin-top:8px">Wird geladen …</div>` + skel,
	fehler: head.replace('Braucht dich<', 'Braucht dich · 3<') + note('Nicht geladen', 'Der Server antwortet nicht. Die Zahl ist von 14:02.', 'Neu laden'),
	rechte: head + `<div class="card"><span class="kind">Review</span><b class="t">Impressum ist auf dem neuen Stand.</b><span class="sub">Du darfst hier nur lesen. Entscheiden kann, wer das Projekt bearbeiten darf.</span><div class="btns"><span class="btn p">Karte öffnen</span></div></div>`,
	offline: `<div class="card"><b class="t" style="color:var(--amber)">⚠ Offline · Stand 14:02</b><span class="sub">Du kannst antworten, sobald du wieder online bist.</span></div><div class="card" style="color:var(--sub)"><span class="kind" style="color:var(--sub)">Rückfrage</span><b class="t">Welches Titelbild soll auf die Startseite?</b>Website-Relaunch</div>`,
};
const b = await chromium.launch();
for (const dark of [false, true]) {
	const mode = dark ? 'dunkel' : 'hell';
	const shoot = async (name, w, h, scale, html, cls = '') => {
		const p = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: scale });
		await p.setContent(`<!doctype html><meta charset="utf-8"><style>${css(dark)}</style><body class="${cls}">${html}`);
		await p.screenshot({ path: `${out}${name}-${mode}.jpg`, quality: 85 });
		await p.close();
	};
	await shoot('ziel-iphone', 402, 874, 2, phone(now + head + cards + more));
	await shoot('ziel-ipad', 834, 1210, 1.5, side + `<main>${title}${now}${head}${cards}${more}</main>`, 'pad');
	for (const [n, html] of Object.entries(states)) await shoot(`zustand-${n}`, 402, 220, 2.5, `<main style="padding-top:2px">${html}</main>`);
}
// Belege: je ein Bild mit deutschen Unterschriften, so breit wie sein Inhalt
const { mkdirSync, readFileSync } = await import('node:fs');
const beleg = async (file, h, cols, items) => {
	const p = await b.newPage({ viewport: { width: 400, height: 300 } });
	await p.setContent(`<meta charset="utf-8"><body style="margin:0"><div id="g" style="display:inline-grid;grid-template-columns:repeat(${cols},auto);gap:12px;padding:12px;background:#777;font:600 15px -apple-system,sans-serif;color:#fff;text-align:center">${items.map(([n, t]) => `<div>${t}<br><img style="height:${h}px;margin-top:4px" src="data:image/jpeg;base64,${readFileSync(out + n + '.jpg').toString('base64')}"></div>`).join('')}</div>`);
	await p.locator('#g').screenshot({ path: new URL(`belege/${file}.png`, import.meta.url).pathname });
	await p.close();
};
mkdirSync(new URL('belege/', import.meta.url), { recursive: true });
const both = [['hell', 'hell'], ['dunkel', 'dunkel']];
await beleg('ziel-iphone-v4', 874, 2, both.map(([m, t]) => [`ziel-iphone-${m}`, `Ziel iPhone · ${t} (Entwurf)`]));
await beleg('ziel-ipad', 900, 2, both.map(([m, t]) => [`ziel-ipad-${m}`, `Ziel iPad · ${t} (Entwurf)`]));
const names = [['leer', 'Leer'], ['laden', 'Laden'], ['fehler', 'Fehler'], ['offline', 'Offline'], ['rechte', 'Ohne Rechte']];
await beleg('zustaende', 220, 5, both.flatMap(([m, t]) => names.map(([k, n]) => [`zustand-${k}-${m}`, `${n} · ${t}`])));
await b.close();
