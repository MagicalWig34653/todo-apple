// Design draft (not app code): mockups and concept PDF for the agent office.
// Usage: node mockups.mjs <dir with node_modules/@playwright/test> <pixel-agents dist/assets> <screenshot of today's window>
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
const [, , playwrightDir, assetDir, todayShot] = process.argv;
const { chromium } = createRequire(playwrightDir + '/package.json')('@playwright/test');
const here = new URL('./', import.meta.url).pathname;
const uri = (path) => `data:image/png;base64,${readFileSync(path).toString('base64')}`;
const part = (p) => uri(`${assetDir}/wardrobe/${p}.png`);

// Sheets are 8 columns x 3 rows (front, back, side) of 16x32 frames; layers stack on the same grid.
const LOOKS = [
	['pants/jeans', 'jacket/open_shirt', 'hair/short', 0],
	['pants/long_skirt', 'jacket/vest', 'hair/long', 140],
	['pants/jeans', 'jacket/bomber', 'hair/spiky', 220],
	['pants/shorts', 'jacket/blazer', 'hair/bob', 60],
	['pants/jeans', 'full/suit_and_tie', 'hair/slicked_back', 0],
	['pants/skirt', 'jacket/open_shirt', 'hair/high_ponytail', 290],
	['pants/low_cut_jeans', 'jacket/long_coat', 'hair/mop', 180],
	['pants/jeans', 'jacket/vest', 'hair/side_swept', 100],
	['pants/jeans', 'jacket/bomber', 'hair/parted', 320]
];
const sprite = (i, scale = 3) => {
	const [pants, top, hair, hue] = LOOKS[i % LOOKS.length];
	// Clothes and hair sheets are greyscale and need a tint.
	const tint = (deg) => `filter:sepia(1) saturate(3.5) hue-rotate(${deg}deg)`;
	const layer = (src, filter = '') => `<i style="background-image:url(${src});${filter}"></i>`;
	return `<span class="sprite" style="--s:${scale}">${layer(part('body/flat'))}${layer(part(pants), tint(180))}${layer(part(top), tint(hue))}${layer(part(hair), hair === 'hair/long' || hair === 'hair/bob' ? 'filter:sepia(1) saturate(4) brightness(.8)' : 'filter:sepia(1) saturate(2) brightness(.55)')}</span>`;
};

const MARK = { work: ['›', 'arbeitet'], wait: ['…', 'wartet'], stuck: ['!', 'hängt'], free: ['', 'frei'], blocked: ['×', 'gesperrt'] };
const desk = (state) => `<span class="desk"><span class="screen ${state === 'work' ? 'on' : ''}"></span></span>`;
const figure = (f, sel = false) => {
	const [sign, word] = MARK[f.state];
	return `<div class="agent ${f.state} ${sel ? 'sel' : ''}">
		<div class="scene">${sign ? `<span class="bubble ${f.state}">${sign}</span>` : ''}${f.look == null ? '' : sprite(f.look)}${f.state === 'free' ? '<span class="cup"></span>' : desk(f.state)}</div>
		<b>${f.name}</b><span class="card-title">${f.card}</span><span class="state ${f.state}">${word}${f.since ? ' · ' + f.since : ''}</span></div>`;
};
const room = (project, figures, cls = '') => `<section class="room ${cls}"><h4>${project}</h4><div class="seats">${figures.join('')}</div></section>`;

const A = {
	c1: { name: 'Claude 1', card: 'Passkey im Safari-Autofill anbieten', state: 'work', since: '12 Min', look: 0 },
	c2: { name: 'Claude 2', card: 'Abgemeldete Adressen wieder anmelden', state: 'work', since: '34 Min', look: 1 },
	x1: { name: 'Codex 1', card: 'Systemmails neu gestalten', state: 'wait', since: '6 Min', look: 2 },
	c3: { name: 'Claude 3', card: 'Verwaltungs-Oberfläche bauen', state: 'work', since: '51 Min', look: 3 },
	x2: { name: 'Codex 2', card: 'DNS-Prüfung beim Servernamen', state: 'stuck', since: '22 Min', look: 4 },
	c4: { name: 'Claude 4', card: 'Neural Engine im Leistungstab', state: 'work', since: '8 Min', look: 5 },
	c5: { name: 'Claude 5', card: 'Saubere, notarisierte Mac-App', state: 'work', since: '1 Std', look: 6 },
	f1: { name: 'Claude 6', card: 'kein Auftrag', state: 'free', look: 7 },
	x4: { name: 'Codex 4', card: 'kein Auftrag', state: 'free', look: 8 },
	b1: { name: 'Codex 3', card: 'Wochengrenze erreicht', state: 'blocked' }
};

const office = (sel = '') => `<div class="floor">
	${room('Newsletter', [figure(A.c1), figure(A.c2, sel === 'c2'), figure(A.x1)], 'wide')}
	${room('Torwache', [figure(A.c3), figure(A.x2)])}
	${room('PulseDeck', [figure(A.c4)])}
	${room('Todolino Apple', [figure(A.c5)])}
	${room('Pausenecke', [figure(A.f1), figure(A.x4)], 'break')}
	${room('Gesperrt', [figure(A.b1)])}
</div>`;

// Counts always come from the drawn figures.
const count = (state) => Object.values(A).filter((a) => a.state === state).length;
const summary = `<b>${count('work')}</b> arbeiten · <b>${count('wait')}</b> wartet · <b class="bad">${count('stuck')} hängt</b> · <b>${count('free')}</b> frei · <b>${count('blocked')}</b> gesperrt`;
const win = (body, sub = summary, extra = '') => `<div class="win ${extra}"><div class="titlebar"><span class="lights"><i></i><i></i><i></i></span><strong>Agenten-Büro</strong><span class="summary">${sub}</span><span class="stamp">Stand 14:12</span></div>${body}</div>`;
const theme = (t, inner) => `<div class="th-${t}">${inner}</div>`;

const popover = `<div class="popover"><div class="who">${sprite(1, 2)}<div><b>Claude 2</b><span>arbeitet seit 34 Minuten</span></div></div>
	<dl><dt>Projekt</dt><dd>Newsletter</dd><dt>Karte</dt><dd>Abgemeldete Adressen wieder anmelden</dd><dt>Gerade</dt><dd>Die Tests laufen.</dd></dl>
	<div class="acts"><span class="btn prim">Karte öffnen</span><span class="btn">Chat der Karte öffnen</span></div></div>`;

const btn = (t, kind = '') => `<span class="btn ${kind}">${t}</span>`;
const state = (title, inner) => `<figure class="mini"><figcaption>${title}</figcaption>${inner}</figure>`;
const miniWin = (body, sub = '') => `<div class="win small"><div class="titlebar"><span class="lights"><i></i><i></i><i></i></span><strong>Agenten-Büro</strong><span class="summary">${sub}</span></div>${body}</div>`;
const ghost = '<div class="agent"><div class="scene"><span class="ghost body"></span></div><span class="ghost line"></span><span class="ghost line short"></span></div>';
const message = (title, text, action = '') => `<div class="message"><b>${title}</b><span>${text}</span>${action}</div>`;
const states = [
	state('Erstes Laden', miniWin(`<div class="floor">${room('', [ghost, ghost, ghost], 'wide')}</div>`)),
	state('Leer: gerade arbeitet niemand', miniWin(`<div class="floor">${room('Pausenecke', [figure(A.f1), figure(A.x4)], 'break wide')}</div><div class="strip">Gerade arbeitet niemand. Neue Aufträge erscheinen hier von selbst.</div>`, '<b>2</b> frei')),
	state('Stand veraltet (älter als 15 Minuten)', miniWin(`<div class="band">Stand von 13:40. Das Büro lädt von selbst neu, sobald eine Meldung kommt. Bleibt das so, prüfe, ob dein Mac läuft.</div><div class="floor old">${room('Newsletter', [figure(A.c1), figure(A.c2), figure(A.x1)], 'wide')}</div>`)),
	state('Keine Verbindung', miniWin(`<div class="band">Keine Verbindung zu Todolino. Du siehst den Stand von 14:12. ${btn('Erneut laden')}</div><div class="floor old">${room('Torwache', [figure(A.c3), figure(A.x2)], 'wide')}</div>`)),
	state('Fehler beim ersten Laden', miniWin(message('Das Büro lässt sich nicht laden', 'Deine Agenten arbeiten trotzdem weiter.', btn('Erneut laden', 'prim')))),
	state('Noch nie etwas gemeldet, oder nicht dein Konto', miniWin(message('Noch keine Agenten für dein Konto', 'Sobald für dein Konto ein Agent arbeitet, sitzt er hier.')))
];

const menu = `<div class="pop"><div class="ph"><i class="dot warn"></i><div><b>Achtung: ${count('stuck')} Agent hängt</b><span>Geprüft um 14:12</span></div></div>
	<div class="prow"><b>Agenten</b><span>${count('work')} arbeiten · ${count('stuck')} hängt</span></div>
	<div class="pfoot">${btn('In Todolino öffnen')}<span class="ring">${btn('Agenten-Büro', 'prim')}</span></div></div>`;
const thisMac = `<div class="win mac"><div class="titlebar"><span class="lights"><i></i><i></i><i></i></span><strong>Todolino</strong></div><div class="body"><nav><span>Für dich</span><span>Aufgaben</span><span>Projekte</span><span>Suche</span><span class="sel">Dieser Mac</span></nav>
	<main><header><div><h1>Dieser Mac</h1><span><i class="dot warn"></i> ${count('stuck')} Agent hängt · geprüft um 14:12</span></div><span class="ring">${btn('Agenten-Büro öffnen')}</span></header><div class="seg"><span class="sel">Aufträge</span><span>Ordner</span><span>Verlauf</span><span>Einstellungen</span></div></main></div></div>`;

const variantB = `<div class="win mac b"><div class="body"><nav><span>Für dich</span><span>Aufgaben</span><span class="sel">Dieser Mac</span></nav>
	<main><h1>Dieser Mac</h1><div class="seg"><span>Aufträge</span><span>Ordner</span><span>Verlauf</span><span>Einstellungen</span><span class="ring sel">Büro</span></div><div class="floor">${room('Torwache', [figure(A.c3), figure(A.x2)], 'wide')}</div></main></div></div>`;

const tip = (title, lines, buttons = []) => `<div class="tip"><b>${title}</b>${lines.map(([k, v]) => `<span><i>${k}</i> ${v}</span>`).join('')}${buttons.map(([t, kind]) => btn(t, kind)).join('')}</div>`;
const both = [['Karte öffnen', 'prim'], ['Chat der Karte öffnen', '']];
const legend = [
	[A.c1, 'Sitzt am Tisch, Bildschirm leuchtet, tippt.', tip('Claude 1 · arbeitet', [['Projekt:', 'Newsletter'], ['Karte:', A.c1.card], ['Gerade:', 'Die Oberfläche wird gebaut.']], both)],
	[A.x1, 'Wartet auf etwas, etwa einen Testlauf oder deine Antwort.', tip('Codex 1 · wartet seit 6 Min', [['Projekt:', 'Newsletter'], ['Karte:', A.x1.card], ['Wartet auf:', 'deine Antwort zur Kopfzeile der Mail.']], both)],
	[A.x2, 'Seit längerem kein Fortschritt. Hier lohnt ein Klick.', tip('Codex 2 · hängt seit 22 Min', [['Projekt:', 'Torwache'], ['Karte:', A.x2.card], ['Grund:', 'Seit 22 Minuten kein neuer Schritt.'], ['Zuletzt:', 'Ein Testlauf wurde gestartet.']], both)],
	[A.f1, 'Kein Auftrag. Steht in der Pausenecke.', tip('Claude 6 · frei', [['', 'Kein Auftrag, darum auch nichts zu öffnen.']])],
	[A.b1, 'Leerer Tisch mit Grund.', tip('Codex 3 · gesperrt', [['Grund:', 'Wochengrenze erreicht.'], ['Wieder frei:', 'Donnerstag, 08:00.']])]
].map(([f, text, popup]) => `<div class="col"><div class="leg">${figure(f)}<p>${text}</p></div><b>Klick zeigt:</b>${popup}</div>`).join('');

const line = (a, b) => `<div class="line"><span>${a}</span><span class="mut">${b}</span></div>`;
const places = (body) => `<div class="win mac"><div class="titlebar"><span class="lights"><i></i><i></i><i></i></span><strong>Todolino</strong></div><div class="body"><nav><span class="sel">Für dich</span><span>Aufgaben</span><span>Projekte</span><span>Suche</span></nav><main><h1>Plätze</h1>${body}</main></div></div>`;
const placesA = places(`<span class="mut">Die Agenten selbst siehst du im Agenten-Büro.</span>
	<b>Sofort-Platz</b><div class="box">${line('Frei', '')}<div>${btn('Karte wählen …')}</div></div>
	<b>Warteschlange · 3 warten</b><div class="box">${line('1. Login: Passkey anbieten', 'Newsletter')}${line('2. Pflegebericht entfernen', 'Bestix')}${line('3. Logo, 3 bis 4 Varianten', 'Todolino')}</div>
	<b>Aufträge ans Brain</b><div class="box">${line('Agenten-Büro in die Runner-App', 'in Arbeit')}${line('PRs beim Holen wieder anlegen', 'wartet')}</div>`);
const placesB = places(`<div class="seg"><span>Liste</span><span class="ring sel">Büro</span></div><div class="floor">${room('Torwache', [figure(A.c3), figure(A.x2)], 'wide')}</div>
	<span class="mut">Sofort-Platz, Warteschlange und Aufträge ans Brain stehen darunter.</span>`);

const md = readFileSync(here + 'konzept.md', 'utf8');
const inline = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/\*\*(.+?)\*\*/g, '<b>$1</b>').replace(/\[(.+?)\]\((.+?)\)/g, '<a href="$2">$1</a>');
const block = (text) => {
	const lines = text.split('\n');
	if (lines[0].startsWith('|')) {
		const cells = (l) => l.slice(1, -1).split('|').map((c) => inline(c.trim()));
		return `<table><tr>${cells(lines[0]).map((c) => `<th>${c}</th>`).join('')}</tr>${lines.slice(2).map((l) => `<tr>${cells(l).map((c) => `<td>${c}</td>`).join('')}</tr>`).join('')}</table>`;
	}
	if (lines[0].startsWith('- ')) return `<ul>${lines.map((l) => `<li>${inline(l.slice(2))}</li>`).join('')}</ul>`;
	return `<p>${inline(lines.join(' '))}</p>`;
};
const chapter = (name) => `<h3>${name}</h3>` + md.split(`\n## ${name}\n`)[1].split('\n## ')[0].trim().split('\n\n').map(block).join('');
const page = (file, title, look, body) => ({ file, html: `<section class="page" id="${file}"><h2>${title}</h2><p class="look">${look}</p>${body}</section>` });

const pages = [
	page('1-overview', 'Agenten-Büro in der Runner-App', 'Konzept · Karte 7BBD6482 · noch nichts gebaut · alle Bilder sind Entwürfe', `<div class="doc">${['Was du bekommst', 'Deine vier Entscheidungen'].map(chapter).join('')}</div>`),
	page('2-today', 'Heute: dein Pixel-Agents-Fenster', 'Hier prüfen: Fehlt dir im neuen Büro (nächste Seite) etwas, das du heute nutzt?', `<img class="shot" src="${uri(todayShot)}"><div class="doc">${chapter('Heute und neu')}</div>`),
	page('3-office-light', 'Neu: das Büro (Mac-Fenster, hell)', 'Hier prüfen: Erkennst du auf einen Blick, wer woran arbeitet und wo es hakt? Je Tischgruppe ein Projekt.', theme('light', win(office()))),
	page('4-office-dark', 'Das Büro, dunkel', 'Hier prüfen: Bleibt alles lesbar?', theme('dark', win(office()))),
	page('5-click', 'Klick auf eine Figur', 'Hier prüfen: Sind das die richtigen Angaben und die richtigen zwei Ziele? (Entscheidung 3)', theme('light', win(office('c2') + popover))),
	page('6-clicks', 'Was die Figuren bedeuten und was ein Klick zeigt', 'Hier prüfen: Weißt du bei jeder Figur, warum sie so dasteht und was du tun kannst?', theme('light', `<div class="legend">${legend}</div>`)),
	page('7-open', 'So kommst du ins Büro (Entscheidung 1)', 'Hier prüfen: A oder B? Orange umrandet ist neu.', theme('light', `<h3>A (empfohlen): eigenes Fenster, zwei Türen dorthin (Menüleiste und „Dieser Mac“)</h3><div class="doors">${menu}${thisMac}</div><h3>B: ein Reiter auf „Dieser Mac“, weniger Platz</h3>${variantB}`)),
	page('8-places', 'Was wird aus „Plätze“ am Mac? (Entscheidung 4)', 'Hier prüfen: „Plätze“ ist für die App schon geplant und zeigt dieselben Agenten. Sie sollen am Mac nur einmal vorkommen. A oder B?', theme('light', `<div class="pair"><div><h3>A (empfohlen): Büro zeigt die Agenten, „Plätze“ den Rest</h3>${placesA}</div><div><h3>B: Büro ist ein Umschalter in „Plätze“, kein eigenes Fenster</h3>${placesB}</div></div>`)),
	page('9-edge', 'Laden, leer, veraltet, Fehler', 'Hier prüfen: Ist in jedem Fall klar, was los ist?', theme('light', `<div class="grid">${states.join('')}</div>`)),
	page('10-details', 'Zum Nachlesen: Angaben, Bedienung, Lizenzen', 'Nichts zu entscheiden.', `<div class="two"><div class="doc">${['Woher die Angaben kommen', 'Bedienung', 'Nicht dabei'].map(chapter).join('')}</div><div class="doc">${chapter('Lizenzen')}</div></div>`)
];

const css = `
@page{size:1200px 900px;margin:0}
*{box-sizing:border-box;margin:0;padding:0}
body{font:14px/1.4 "Helvetica Neue",Helvetica,sans-serif;color:#1d1d1f;background:#fff;-webkit-print-color-adjust:exact;print-color-adjust:exact}
.page{width:1200px;height:900px;overflow:hidden;padding:30px 40px;break-after:page;display:flex;flex-direction:column;gap:12px}
h2{font-size:28px}.look{font-size:17px;color:#55555a}
.doc{font-size:16px;display:flex;flex-direction:column;gap:9px;max-width:1040px}.doc h3{font-size:19px;margin-top:8px}.doc ul{padding-left:20px}
table{border-collapse:collapse;font-size:15px}td,th{border:1px solid #d5d5da;padding:7px 10px;text-align:left;vertical-align:top}th{background:#f2f2f5}
.shot{width:800px;border-radius:10px;border:1px solid #ccc;align-self:center}
.th-light{--bg:#f5f5f7;--card:#fff;--ink:#1d1d1f;--mut:#55555c;--line:#d8d8de;--floor:#e6d3b3;--tile:#dfc9a4;--room:#fbf7f0;--wood:#9a6a3a;--acc:#0060d0;--bad:#b3160c;--warn:#7a5200;--ok:#14652c}
.th-dark{--bg:#1e1e20;--card:#2c2c2f;--ink:#f2f2f4;--mut:#bcbcc4;--line:#48484f;--floor:#2b241b;--tile:#322a1f;--room:#3a342c;--wood:#8a5f36;--acc:#0a6cdf;--bad:#ffaaa3;--warn:#ffd978;--ok:#9be8ae}
.win{width:1120px;border-radius:12px;overflow:hidden;background:var(--bg);color:var(--ink);border:1px solid var(--line);box-shadow:0 8px 24px #0003;position:relative}
.titlebar{display:flex;align-items:center;gap:14px;padding:10px 14px;background:var(--card);border-bottom:1px solid var(--line)}
.lights{display:flex;gap:8px}.lights i{width:12px;height:12px;border-radius:50%;background:#ff5f57}.lights i+i{background:#febc2e}.lights i+i+i{background:#28c840}
.summary{color:var(--mut)}.summary b{color:var(--ink)}.summary .bad{color:var(--bad)}.stamp{margin-left:auto;color:var(--mut)}
.floor{display:flex;flex-wrap:wrap;gap:12px;padding:14px;align-content:flex-start;background:repeating-conic-gradient(var(--floor) 0 25%,var(--tile) 0 50%) 0 0/48px 48px}
.room{background:var(--room);border:4px solid var(--wood);border-radius:4px;padding:6px 8px 8px;flex:1 1 auto}
.room.wide{flex-basis:520px}.room.break{background:var(--card)}
.room h4{font-size:14px;margin-bottom:4px;min-height:19px}
.seats{display:flex;gap:10px;justify-content:space-around}
.agent{width:150px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:1px;padding:4px;border-radius:8px;border:2px solid transparent}
.agent.sel{border-color:var(--acc);background:#0060d018}
.agent b{font-size:14px}.card-title{font-size:12px;line-height:1.25;min-height:30px;color:var(--ink)}
.state{font-size:12px;font-weight:700;color:var(--mut)}.state.work{color:var(--ok)}.state.wait{color:var(--warn)}.state.stuck{color:var(--bad)}
.scene{height:118px;position:relative;width:100%}
.sprite{position:absolute;left:50%;top:6px;width:16px;height:32px;transform:translateX(-50%) scale(var(--s));transform-origin:top center}
.sprite i{position:absolute;inset:0;background-position:0 0;image-rendering:pixelated}
.desk{position:absolute;left:50%;bottom:6px;transform:translateX(-50%);width:96px;height:36px;background:var(--wood);border-top:6px solid #c39260;border-radius:3px}
.screen{position:absolute;right:8px;top:-28px;width:30px;height:22px;background:#4a4f5c;border:3px solid #cfd2d8}.screen.on{background:#6fd3ff}
.cup{position:absolute;right:38px;top:56px;width:12px;height:14px;background:#fff;border:3px solid #6b6f7a;border-radius:0 0 5px 5px}
.bubble{position:absolute;right:28px;top:0;min-width:24px;height:22px;border-radius:7px;background:#fff;border:2px solid #333;color:#14652c;font-weight:700;font-size:12px;display:flex;align-items:center;justify-content:center;z-index:2}
.bubble.wait{color:#7a5200}.bubble.stuck{background:#b3160c;border-color:#fff;color:#fff;font-size:16px}.bubble.blocked{color:#555}
.popover{position:absolute;left:250px;top:262px;width:380px;background:var(--card);border:1px solid var(--line);border-radius:12px;box-shadow:0 14px 40px #0006;padding:16px;z-index:5}
.who{display:flex;gap:14px;align-items:center}.who .sprite{position:static;transform:scale(var(--s));margin:0 8px 32px}.who b{display:block;font-size:18px}.who span:not(.sprite){color:var(--mut)}
dl{display:grid;grid-template-columns:70px 1fr;gap:6px 10px;margin:12px 0}dt{color:var(--mut)}
.acts,.pfoot{display:flex;gap:10px;align-items:center}
.btn{display:inline-block;border:1px solid var(--line);background:var(--card);color:var(--ink);border-radius:7px;padding:5px 12px;font-size:13px;white-space:nowrap}.btn.prim{background:var(--acc);border-color:var(--acc);color:#fff}
.ring{border:3px solid #e8730c;border-radius:11px;padding:3px;display:inline-block}
.doors{display:flex;gap:40px;align-items:flex-start;margin:8px 0 14px}h3+.win{margin-top:8px}.win.mac .body{height:240px}.win.mac.b{width:730px}.win.mac.b .body{height:390px}.win.mac.b main{gap:8px;padding:12px}.win.mac.b .floor{padding:8px}.win.mac.b .scene{height:96px}.win.mac.b .sprite{--s:2.5!important}.win.mac.b .desk{bottom:2px}
.pop{width:330px;border:1px solid var(--line);border-radius:12px;background:var(--card);box-shadow:0 8px 24px #0003;padding:14px;display:flex;flex-direction:column;gap:12px}
.ph{display:flex;gap:10px;align-items:center}.ph span,.prow span{display:block;color:var(--mut)}.dot{display:inline-block;flex:none;width:12px;height:12px;border-radius:50%;background:#1f8a3b}.dot.warn{background:#d99400}
.win.mac{width:730px}.body{display:flex;height:300px}nav{width:170px;background:#e9e9ee;padding:10px;display:flex;flex-direction:column;gap:4px}nav span{padding:5px 8px;border-radius:6px}nav .sel{background:#d5d5dc;font-weight:700}
main{flex:1;padding:18px;display:flex;flex-direction:column;gap:14px}main header{display:flex;justify-content:space-between;align-items:center}main h1{font-size:22px}main header div span{color:var(--mut)}
.seg{display:flex;background:#e4e4e9;border-radius:8px;padding:2px;align-self:flex-start}.seg span{padding:4px 14px;border-radius:6px}.seg .sel{background:#fff;font-weight:700}
.legend{display:flex;gap:18px}.tip{width:100%;background:var(--card);border:1px solid var(--line);border-radius:12px;box-shadow:0 8px 20px #0003;padding:12px;font-size:13px;display:flex;flex-direction:column;gap:7px;text-align:left}.tip span{display:block}.tip i{font-style:normal;color:var(--mut)}.tip .btn{text-align:center}.col{width:212px;display:flex;flex-direction:column;gap:10px}.pair{display:flex;gap:30px;align-items:flex-start}.pair>div{width:545px;display:flex;flex-direction:column;gap:10px}.pair .win{width:545px}.pair .win.mac .body{height:600px}.pair nav{width:130px}.pair main{gap:8px;padding:14px}.box{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:8px 12px;display:flex;flex-direction:column;gap:6px}.line{display:flex;justify-content:space-between;gap:10px;align-items:center}.mut{color:var(--mut)}.pair .floor{padding:8px}.pair .room{flex-basis:100%}.pair .scene{height:96px}.pair .sprite{--s:2.5!important}.pair .desk{bottom:2px}.pair .agent{width:112px}.two{display:grid;grid-template-columns:540px 540px;gap:40px}.two .doc{font-size:14px;gap:7px}.two table{font-size:13px}.two td,.two th{padding:5px 7px}.leg{width:212px;border:1px solid var(--line);border-radius:12px;padding:14px;display:flex;flex-direction:column;align-items:center;gap:14px;background:var(--bg);min-height:270px}.leg p{font-size:14px;text-align:center}
.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:16px}
figcaption{font-weight:700;margin-bottom:6px;font-size:15px}
.win.small{width:100%;height:345px}.win.small .scene{height:96px}.win.small .room h4{margin:0}.win.small .desk{bottom:2px}.win.small .card-title{min-height:45px}.win.small .floor{padding:8px}.win.small .floor>.room{flex-basis:100%}.win.small .agent{width:104px}.win.small .sprite{--s:2.5!important}
.band{background:#fff3d1;color:#5c3d00;padding:8px 12px;display:flex;gap:10px;align-items:center;justify-content:space-between;font-size:13px}
.strip{padding:10px 14px;color:var(--mut)}/* Stale data is greyed in the pictures only; text keeps full contrast. */
.old .scene{filter:grayscale(1);opacity:.6}.old .room{border-color:#9a9aa0}.old .state{color:var(--mut)!important}
.message{display:flex;flex-direction:column;align-items:center;gap:10px;text-align:center;padding:80px 30px}.message span:not(.btn){color:var(--mut)}
.ghost{display:block;background:var(--line);border-radius:5px}.ghost.body{width:44px;height:90px;margin:12px auto}.ghost.line{width:80px;height:10px;margin-top:6px}.ghost.short{width:50px}
`;

mkdirSync(here + 'bilder', { recursive: true });
const html = tmpdir() + '/agent-office.html';
writeFileSync(html, `<!doctype html><html lang="de"><meta charset="utf-8"><style>${css}</style><body>${pages.map((p) => p.html).join('')}</body></html>`);
const browser = await chromium.launch();
const tab = await browser.newPage({ viewport: { width: 1200, height: 900 } });
await tab.goto('file://' + html);
await tab.evaluate(() => document.fonts.ready);
// Fail loudly when anything is cut off at the page edge.
const cut = await tab.evaluate(() => [...document.querySelectorAll('.page')].flatMap((p) => {
	const box = p.getBoundingClientRect();
	return [...p.querySelectorAll('*')].filter((e) => !e.closest('.sprite') && (e.getBoundingClientRect().bottom > box.bottom + 1 || e.getBoundingClientRect().right > box.right + 1)).slice(0, 2).map((e) => `${p.id}: ${e.tagName}.${e.className}`);
}));
await tab.pdf({ path: here + 'Agenten-Buero-Konzept.pdf', width: '1200px', height: '900px', printBackground: true });
for (const p of pages) await tab.locator(`[id="${p.file}"]`).screenshot({ path: `${here}bilder/${p.file}.png` });
await browser.close();
if (cut.length) { console.error('Cut off:\n' + cut.join('\n')); process.exit(1); }
console.log('ok', pages.length, 'pages');
