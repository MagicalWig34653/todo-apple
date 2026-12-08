// Entwurf (kein App-Code): Mockups der fertigen Wächter-App und das Konzept-PDF.
// Aufruf: node mockups.mjs <Ordner mit @playwright/test>
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
const { chromium } = createRequire(process.argv[2] + '/package.json')('@playwright/test');
const here = new URL('./', import.meta.url).pathname;

// ---------- Bausteine ----------
const P = {
	home: 'M3 11l9-8 9 8M5 10v10h14V10', play: 'M8 5l11 7-11 7z', folder: 'M3 6h6l2 2h10v11H3z',
	clock: 'M12 7v5l3 2M12 3a9 9 0 100 18 9 9 0 000-18z', gear: 'M12 9a3 3 0 100 6 3 3 0 000-6zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2',
	ok: 'M5 12l5 5 9-10', warn: 'M12 4l9 16H3zM12 10v5M12 18v.01', off: 'M4 4l16 16M5 10a10 10 0 014-2M19 10a10 10 0 00-6-3M8 14a6 6 0 012-1M12 19v.01',
	pause: 'M9 5v14M15 5v14', plus: 'M12 5v14M5 12h14', disk: 'M4 6h16v12H4zM8 14h.01M12 14h5', key: 'M8 15a4 4 0 110-8 4 4 0 010 8zM12 11h9v4M17 11v3',
	chip: 'M7 7h10v10H7zM10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4'
};
const ic = (n, s = 16) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="${P[n]}"/></svg>`;
const dot = (c) => `<i class="dot ${c}"></i>`;
const btn = (t, kind = '') => `<span class="btn ${kind}">${t}</span>`;
const band = (kind, title, text, action = '') => `<div class="band ${kind}">${ic(kind === 'warnb' ? 'off' : kind === 'okb' ? 'ok' : 'warn', 20)}<div><b>${title}</b><span>${text}</span></div>${action}</div>`;
const empty = (icon, title, text, action = '') => `<div class="empty">${ic(icon, 40)}<b>${title}</b><span>${text}</span>${action}</div>`;
const card = (inner, cls = '') => `<div class="card ${cls}">${inner}</div>`;
const row = (lead, title, sub, trail = '') => `<div class="row">${lead}<div class="grow"><b>${title}</b><span>${sub}</span></div>${trail}</div>`;
const sec = (t, more = '') => `<div class="sec"><b>${t}</b>${more}</div>`;
const bar = (pct, c) => `<div class="bar"><i class="${c}" style="width:${pct}%"></i></div>`;
const tile = (icon, name, value, sub, pct, c) => card(`<div class="th">${ic(icon)}<span>${name}</span>${dot(c)}</div><em>${value}</em>${bar(pct, c)}<span class="sub">${sub}</span>`, 'tile');
const head = (title, sub, action = '') => `<header><div><h1>${title}</h1><span>${sub}</span></div>${action}</header>`;
const check = (on) => `<span class="sw ${on ? 'on' : ''}"><i></i></span>`;
const field = (v, ph = false) => `<span class="field ${ph ? 'ph' : ''}">${v}</span>`;
const setting = (label, sub, control) => row('', label, sub, control);

const NAV = [['home', 'Übersicht'], ['play', 'Aufträge'], ['folder', 'Projekte'], ['clock', 'Verlauf'], ['gear', 'Einstellungen']];
const FOOT = { run: ['gruen', 'Alles läuft'], off: ['gelb', 'Offline seit 04:12'], err: ['rot', 'Braucht dich'], empty: ['grau', 'Nicht eingerichtet'], paused: ['grau', 'Angehalten'] };
const win = (view, state, body, badge = '') => `<div class="win"><nav><div class="lights"><i></i><i></i><i></i></div>${NAV.map(([i, n]) => `<div class="nav ${n === view ? 'sel' : ''}">${ic(i)}<span>${n}</span>${n === 'Aufträge' && badge ? `<u>${badge}</u>` : ''}</div>`).join('')}<div class="foot">${dot(FOOT[state][0])}<span>${FOOT[state][1]}</span></div></nav><main>${body}</main></div>`;

// ---------- Übersicht ----------
const tiles = (disk = ['86 GB frei', 'Warnung unter 40 GB', 62, 'gruen'], stale = '') =>
	`<div class="tiles">${tile('key', 'Konten', '4,3 frei', stale || 'wieder mehr ab 06:10', 72, 'gruen')}${tile('disk', 'Speicherplatz', disk[0], stale || disk[1], disk[2], disk[3])}${tile('chip', 'Rechner', '36 % Last', stale || '35 W · 2 von 6 Build-Plätzen', 36, 'gruen')}</div>`;
const jobRun = row(dot('blau'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · seit 12 Minuten · „Tests laufen“', btn('Ansehen'));
const jobWait = row(dot('gelb'), 'Wochenbericht aus dem Board bauen', 'Todolino · wartet auf deine Antwort', btn('In Todolino antworten'));
const overview = {
	run: () => win('Übersicht', 'run', head('Alles läuft', 'Geprüft um 04:31 · nächste Prüfung in 2 Minuten', btn('Jetzt prüfen')) + tiles() + sec('Läuft gerade') + card(jobRun) + sec('Wartet auf dich') + card(jobWait) + `<p class="note">Außerdem: Netz gut · 46 % Arbeitsspeicher frei · Container laufen · Codex pausiert bis Donnerstag 10:59</p>`, '1'),
	off: () => win('Übersicht', 'off', head('Offline', 'Letzter Stand vom Server: 04:12', btn('Jetzt verbinden')) + band('warnb', 'Keine Verbindung zu Todolino', 'Ich versuche es weiter. Neue Aufträge kommen erst, wenn die Verbindung steht.') + tiles() + sec('Läuft gerade') + card(row(dot('gelb'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · läuft auf dem Mac weiter · ohne Verbindung gilt er ab 04:42 als abgebrochen'))),
	err: () => win('Übersicht', 'err', head('Braucht dich', 'Geprüft um 04:31', btn('Jetzt prüfen')) + band('errb', 'Speicherplatz fast voll: 9 GB frei', 'Geplante Aufträge warten, bis wieder mindestens 40 GB frei sind.', btn('Speicher öffnen', 'prim')) + tiles(['9 GB frei', 'unter 40 GB', 96, 'rot']) + sec('Wartet') + card(row(dot('grau'), 'Abhängigkeiten im Dashboard prüfen', 'Todolino · geplant 04:15 · wartet auf Speicherplatz'))),
	empty: () => win('Übersicht', 'empty', head('Willkommen', 'Drei Schritte, dann arbeitet dein Mac Aufträge aus Todolino ab.') + card(row('<i class="num">1</i>', 'Mit Todolino verbinden', 'Serveradresse eintragen, dann einmal im Browser anmelden.', btn('Anmelden', 'prim')) + row('<i class="num">2</i>', 'Diesen Mac koppeln', 'Den Code erzeugst du in Todolino unter „Agenten und Runner“.', btn('Code eingeben', 'dis')) + row('<i class="num">3</i>', 'Projektordner freigeben', 'Nur in freigegebenen Ordnern darf gearbeitet werden.', btn('Ordner wählen', 'dis'))) + `<p class="note">Schritt 2 und 3 werden aktiv, sobald der Schritt davor erledigt ist.</p>`)
};

// ---------- Aufträge ----------
const done = card(row(dot('gruen'), 'Etiketten neben dem Umschalter', 'Todolino · fertig 03:58 · 14 Minuten · Review angefragt', btn('Protokoll')) + row(dot('gruen'), 'Wetterwarnung als Mitteilung', 'Wetter · fertig 02:40 · 22 Minuten', btn('Protokoll')));
const jobs = {
	run: () => win('Aufträge', 'run', head('Aufträge', '1 läuft · 1 wartet auf dich', btn(ic('pause', 13) + ' Annahme anhalten')) + sec('Läuft') + card(jobRun + `<pre>04:19  Auftrag angenommen\n04:21  Dateien gelesen\n04:28  Tests laufen</pre>`) + sec('Wartet auf dich') + card(jobWait) + sec('Fertig') + done, '2'),
	off: () => win('Aufträge', 'off', head('Aufträge', 'Stand 04:12', btn('Jetzt verbinden')) + band('warnb', 'Offline: keine neuen Aufträge', 'Der laufende Auftrag arbeitet weiter und meldet sich, sobald die Verbindung wieder steht.') + sec('Läuft') + card(row(dot('gelb'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · Meldung wartet · Frist bis 04:42', btn('Ansehen'))) + sec('Wartet auf dich') + card(row(dot('gelb'), 'Wochenbericht aus dem Board bauen', 'Antworten geht erst wieder mit Verbindung', btn('In Todolino antworten', 'dis'))) + sec('Fertig') + done),
	err: () => win('Aufträge', 'err', head('Aufträge', '1 unklar') + band('errb', 'Bei einem Auftrag ist unklar, ob er noch läuft', 'Solange das offen ist, startet im Ordner „todo-apple“ nichts Neues.', btn('Prüfen und freigeben', 'prim')) + sec('Unklar') + card(row(dot('rot'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · zuletzt gemeldet 02:11 · Mac war im Ruhezustand', btn('Protokoll'))) + sec('Fertig') + done, '!'),
	empty: () => win('Aufträge', 'run', head('Aufträge', 'Bereit', btn(ic('pause', 13) + ' Annahme anhalten')) + empty('play', 'Noch keine Aufträge', 'Gib in Todolino bei einer Karte „Agent starten“ und wähle diesen Mac. Der Auftrag erscheint dann hier.', btn('Todolino öffnen', 'prim')))
};

// ---------- Projekte ----------
const folders = (broken = false) => card(
	row(ic('folder', 22), 'Todolino · todo-apple', '~/Development/Xcode/todo · Prüfbefehl: scripts/test.sh', btn('Ändern')) +
	row(ic('folder', 22), 'Todolino · todo', '~/Development/PhpstormProjects/todo · Prüfbefehl: scripts/test.sh', btn('Ändern')) +
	(broken ? row(ic('folder', 22), 'Wetter · weather', '~/Development/Xcode/weather · <strong class="errt">kein Zugriff</strong>', btn('Ändern')) : row(ic('folder', 22), 'Wetter · weather', '~/Development/Xcode/weather · ohne Prüfbefehl', btn('Ändern'))));
const add = (kind = 'prim') => btn(ic('plus', 13) + ' Ordner freigeben', kind);
const projects = {
	run: () => win('Projekte', 'run', head('Projekte', 'In diesen Ordnern darf dein Mac arbeiten.', add()) + folders() + `<p class="note">Ohne Freigabe fasst die App keinen Ordner an. Freigaben bleiben nur auf diesem Mac.</p>`),
	off: () => win('Projekte', 'off', head('Projekte', 'Stand 04:12', add('dis')) + band('warnb', 'Offline: Zuordnung zu Todolino nicht prüfbar', 'Deine Freigaben bleiben. Neue Ordner kannst du freigeben, sobald die Verbindung steht.') + folders()),
	err: () => win('Projekte', 'err', head('Projekte', '1 Ordner nicht lesbar', add('plain')) + band('errb', 'Kein Zugriff auf „weather“', 'macOS erlaubt den Zugriff auf diesen Ordner nicht. Aufträge für Wetter bleiben liegen.', btn('Zugriff erlauben', 'prim')) + folders(true) + `<p class="note">Der Knopf öffnet Systemeinstellungen › Datenschutz &amp; Sicherheit.</p>`),
	empty: () => win('Projekte', 'run', head('Projekte', 'In diesen Ordnern darf dein Mac arbeiten.') + empty('folder', 'Noch kein Ordner freigegeben', 'Wähle den Ordner eines Projekts. Erst dann kann dein Mac dafür Aufträge annehmen.', add()))
};

// ---------- Verlauf ----------
const ev = (c, t, title, sub) => row(`<time>${t}</time>${dot(c)}`, title, sub);
const filter = (dis = '') => `<div class="seg ${dis}"><span class="sel">Alles</span><span>Aufträge</span><span>Antworten</span><span>Konten</span><span>Rechner</span></div>`;
const events = card(
	ev('blau', '04:19', 'Auftrag gestartet', 'Todolino · Kalender: Tagesansicht auf dem iPhone') +
	ev('gelb', '04:02', 'Frage an dich', 'Todolino · Wochenbericht aus dem Board bauen') +
	ev('gruen', '03:58', 'Auftrag fertig', 'Todolino · Etiketten neben dem Umschalter') +
	ev('grau', '03:20', 'Konto gewechselt: 5 → 1', '5-Stunden-Grenze zu 87 % verbraucht') +
	ev('gruen', '02:40', 'Auftrag fertig', 'Wetter · Wetterwarnung als Mitteilung'));
const history = {
	run: () => win('Verlauf', 'run', head('Verlauf', 'Heute') + filter() + events),
	off: () => win('Verlauf', 'off', head('Verlauf', 'Heute') + band('warnb', 'Offline seit 04:12', 'Neue Antworten aus Todolino fehlen hier, bis die Verbindung steht. Ereignisse vom Mac laufen weiter ein.') + filter() + events),
	err: () => win('Verlauf', 'err', head('Verlauf', 'Nicht lesbar') + band('errb', 'Das Protokoll lässt sich nicht lesen', 'Datei „ereignisse.log“ ist beschädigt oder gesperrt. Die Aufträge sind davon nicht betroffen.', btn('Im Finder zeigen', 'prim'))),
	empty: () => win('Verlauf', 'run', head('Verlauf', 'Heute') + filter('dis') + empty('clock', 'Heute noch nichts passiert', 'Gestartete und fertige Aufträge, Antworten und Kontowechsel stehen dann hier.'))
};

// ---------- Einstellungen ----------
const general = (planned = false) => sec('Allgemein') + card(
	setting('Beim Anmelden starten', 'Wächter und Auftragsannahme starten mit dem Mac.', check(true)) +
	setting('Mitteilungen', 'Wenn etwas deine Hilfe braucht.', check(true)) +
	setting('Geplante Karten wirklich starten', planned ? 'Karten mit Uhrzeit starten von selbst.' : 'Aus: Es wird nur angezeigt, was starten würde.', check(planned)));
const machine = sec('Rechner') + card(setting('Leistung für Builds', 'Mehr Kerne sind schneller und lauter.', field('4 starke Kerne ⌄')) + setting('Strom-Grenze 40 W', 'Gerade 35 W.', check(false)));
const account = (who, sub, action) => sec('Todolino') + card(setting(who, sub, action) + setting('Dieser Mac', 'Gekoppelt als „MacBook Pro“', btn('Entkoppeln')));
const settings = {
	run: () => win('Einstellungen', 'run', head('Einstellungen', 'Änderungen gelten sofort.') + account('Angemeldet', 'todolino.example', btn('Abmelden')) + general() + machine),
	off: () => win('Einstellungen', 'off', head('Einstellungen', 'Änderungen gelten sofort.') + band('warnb', 'Offline: Konto-Änderungen gehen gerade nicht', 'Alles unter „Allgemein“ und „Rechner“ kannst du trotzdem ändern.') + sec('Todolino') + card(setting('Angemeldet', 'todolino.example · zuletzt erreicht 04:12', btn('Abmelden', 'dis')) + setting('Dieser Mac', 'Gekoppelt als „MacBook Pro“', btn('Entkoppeln', 'dis'))) + general() + machine),
	err: () => win('Einstellungen', 'err', head('Einstellungen', 'Änderungen gelten sofort.') + band('errb', 'Anmeldung abgelaufen', 'Antworten aus Todolino und geplante Starts ruhen, bis du dich neu anmeldest.', btn('Neu anmelden', 'prim')) + sec('Todolino') + card(setting('Dieser Mac', 'Gekoppelt als „MacBook Pro“', btn('Entkoppeln'))) + general() + machine),
	empty: () => win('Einstellungen', 'empty', head('Einstellungen', 'Noch nicht verbunden.') + sec('Todolino') + card(setting('Serveradresse', 'Die Adresse, unter der du Todolino öffnest.', field('https://…', true)) + setting('Anmeldung', 'Öffnet den Browser.', btn('Anmelden', 'prim'))) + general() + machine)
};

// ---------- Menü ----------
const menu = (c, title, sub, body, foot = ['Fenster öffnen', ic('pause', 13) + ' Anhalten']) => `<div class="pop"><div class="ph1">${dot(c)}<div class="grow"><b>${title}</b><span>${sub}</span></div></div>${body}<div class="pfoot">${btn(foot[0])}${foot[1] ? btn(foot[1]) : ''}<span class="grow"></span><span class="quit">Beenden</span></div></div>`;
const mini = (disk = ['gruen', '86 GB frei']) => `<div class="mini"><span>${dot('gruen')}Konten<b>4,3 frei</b></span><span>${dot(disk[0])}Speicher<b>${disk[1]}</b></span><span>${dot('gruen')}Rechner<b>36 %</b></span></div>`;
const menus = {
	run: menu('gruen', 'Alles läuft', 'Geprüft um 04:31', mini() + sec('Läuft gerade') + row(dot('blau'), 'Tagesansicht auf dem iPhone', 'Todolino · seit 12 Minuten') + sec('Wartet auf dich') + row(dot('gelb'), 'Wochenbericht bauen', 'Eine Frage offen', btn('Antworten'))),
	off: menu('gelb', 'Offline', 'Letzter Stand 04:12', band('warnb', 'Keine Verbindung zu Todolino', 'Ich versuche es weiter.') + mini() + sec('Läuft gerade') + row(dot('gelb'), 'Tagesansicht auf dem iPhone', 'läuft weiter · Frist bis 04:42'), ['Fenster öffnen', 'Jetzt verbinden']),
	err: menu('rot', 'Braucht dich', 'Geprüft um 04:31', band('errb', 'Nur noch 9 GB frei', 'Geplante Aufträge warten.', btn('Beheben', 'prim')) + mini(['rot', '9 GB frei'])),
	empty: menu('grau', 'Noch nicht eingerichtet', 'Drei Schritte, etwa 2 Minuten', empty('play', 'Los geht’s', 'Verbinden, Mac koppeln, Ordner freigeben.', btn('Einrichten', 'prim')), ['Fenster öffnen', ''])
};

// ---------- Dialoge und Erfolg ----------
const sheet = (title, text, body, buttons) => `<div class="sheet"><b>${title}</b><span>${text}</span>${body}<div class="acts">${buttons}</div></div>`;
const dialogs = [
	['Mac koppeln', sheet('Diesen Mac koppeln', 'Code aus Todolino › „Agenten und Runner“.', field('7K4M-2QXP'), btn('Abbrechen') + btn('Koppeln', 'prim'))],
	['Mac koppeln: Code falsch', sheet('Diesen Mac koppeln', 'Code aus Todolino › „Agenten und Runner“.', field('7K4M-2QXO') + '<em class="errt">Der Code stimmt nicht oder ist abgelaufen. Erzeuge in Todolino einen neuen.</em>', btn('Abbrechen') + btn('Koppeln', 'prim'))],
	['Unklaren Auftrag freigeben', sheet('Auftrag freigeben?', 'Ich habe nachgesehen: Im Ordner läuft kein Agent mehr. Der Auftrag gilt dann als abgebrochen. Was der Agent schon geändert hat, bleibt im Ordner liegen.', '', btn('Abbrechen') + btn('Freigeben', 'prim'))],
	['Freigeben geht nicht: Agent läuft noch', sheet('Der Agent läuft noch', 'Im Ordner „todo-apple“ arbeitet noch ein Agent. Freigeben geht erst, wenn er beendet ist.', '', btn('Schließen') + btn('Erneut prüfen', 'prim'))],
	['Geplante Karten scharf schalten', sheet('Geplante Karten wirklich starten?', 'Karten mit Uhrzeit und Erlaubnis starten dann von selbst auf diesem Mac, auch nachts. Du kannst das jederzeit wieder ausschalten.', '', btn('Abbrechen') + btn('Starts erlauben', 'prim'))],
	['Mac entkoppeln', sheet('Diesen Mac entkoppeln?', 'Er nimmt dann keine Aufträge mehr an. Deine Ordner und Dateien bleiben. Zum Zurückholen brauchst du einen neuen Code.', '', btn('Abbrechen') + btn('Entkoppeln', 'danger'))]
];
const success = [
	win('Aufträge', 'run', head('Aufträge', 'Bereit', btn(ic('pause', 13) + ' Annahme anhalten')) + band('okb', 'Auftrag freigegeben', 'Der Ordner „todo-apple“ nimmt wieder Aufträge an.') + sec('Abgebrochen') + card(row(dot('grau'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · abgebrochen 04:33 · in Todolino neu startbar', btn('Protokoll'))) + sec('Fertig') + done),
	win('Projekte', 'run', head('Projekte', 'In diesen Ordnern darf dein Mac arbeiten.', add()) + band('okb', '„weather“ ist freigegeben', 'Dein Mac nimmt jetzt Aufträge für Wetter an.') + folders())
];
const between = [
	['Danach · Annahme angehalten', 'Ist klar, dass nichts Neues kommt, und wie es weitergeht?', win('Aufträge', 'paused', head('Aufträge', 'Angehalten seit 04:33', btn('Wieder annehmen', 'prim')) + band('warnb', 'Neue Aufträge werden nicht angenommen', 'Der laufende Auftrag arbeitet noch zu Ende.') + sec('Läuft') + card(jobRun) + sec('Fertig') + done)],
	['Während · Prüfen', 'Sieht man, dass gerade etwas passiert? Der alte Stand bleibt stehen.', win('Übersicht', 'run', head('Prüfe …', 'Stand 04:31 · dauert etwa eine Minute', `<span class="btn dis"><i class="spin"></i> Prüft</span>`) + tiles() + sec('Läuft gerade') + card(jobRun))],
	['Während · erstes Laden', 'Kurz nach dem Start: kein leeres Fenster.', win('Aufträge', 'run', head('Aufträge', 'Lade …') + `<div class="empty"><i class="spin big"></i><b>Aufträge werden geladen</b></div>`)]
];
const icons = [['gruen', 'ok', 'Alles läuft'], ['blau', 'play', 'Ein Auftrag läuft'], ['grau', 'pause', 'Angehalten'], ['gelb', 'off', 'Offline'], ['gelb', 'warn', 'Achtung (z. B. Speicher knapp)'], ['rot', 'warn', 'Braucht dich'], ['grau', '?', 'Keine aktuellen Daten']];
const symbols = `<div class="syms">${icons.map(([c, i, t]) => `<div><span class="menubar"><span class="ms ${c}">${i === '?' ? '?' : ic(i, 12)}</span> 04:31</span><b>${t}</b></div>`).join('')}</div>`;

// ---------- Seiten ----------
const md = readFileSync(here + 'konzept.md', 'utf8');
const inline = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/\*\*(.+?)\*\*/g, '<b>$1</b>').replace(/`(.+?)`/g, '<code>$1</code>');
const part = (name) => {
	return md.split(`\n## ${name}\n`)[1].split('\n## ')[0].trim().split('\n\n').map(block).join('');
};
const block = (text) => {
	const lines = text.split('\n');
	if (lines[0].startsWith('|')) {
		const cells = (l) => l.slice(1, -1).split('|').map((c) => inline(c.trim()));
		return `<table><tr>${cells(lines[0]).map((c) => `<th>${c}</th>`).join('')}</tr>${lines.slice(2).map((l) => `<tr>${cells(l).map((c) => `<td>${c}</td>`).join('')}</tr>`).join('')}</table>`;
	}
	if (lines[0].startsWith('- ')) return `<ul>${lines.map((l) => `<li>${inline(l.slice(2))}</li>`).join('')}</ul>`;
	return lines.filter(Boolean).map((l) => `<p>${inline(l)}</p>`).join('');
};
const page = (title, look, body) => `<section class="page"><h2>${title}</h2><p class="look">${look}</p>${body}</section>`;
const theme = (t, inner) => `<div class="th-${t} stage"><small>${t === 'light' ? 'Hell' : 'Dunkel'}</small>${inner}</div>`;
const both = (inner) => theme('light', inner) + theme('dark', inner);
const pair = (inner) => `<div class="side">${both(inner)}</div>`;
const NAMES = { run: 'läuft', off: 'offline', err: 'Fehler', empty: 'leer' };

const views = [
	['Übersicht', overview, { run: 'Siehst du in 3 Sekunden, ob alles geht und was läuft?', off: 'Ist klar, was ohne Netz weiterläuft?', err: 'Ist die Ursache und der eine Knopf verständlich?', empty: 'Erster Start: reichen diese drei Schritte?' }],
	['Aufträge', jobs, { run: 'Laufend, wartend, fertig: fehlt dir eine Angabe je Auftrag?', off: 'Der laufende Auftrag bleibt sichtbar, Antworten ist aus.', err: 'Unklarer Auftrag: verständlich, was Freigeben tut?', empty: 'Sagt die leere Seite, wie ein Auftrag hierher kommt?' }],
	['Projekte', projects, { run: 'Ordner je Projekt, mit Prüfbefehl.', off: 'Freigaben bleiben, neue erst mit Netz.', err: 'Ordner ohne Zugriff: führt der Knopf weiter?', empty: 'Erster Ordner.' }],
	['Verlauf', history, { run: 'Ereignisse in Alltagssprache statt Code-Namen.', off: 'Was fehlt ohne Netz?', err: 'Protokoll kaputt.', empty: 'Noch nichts passiert.' }],
	['Einstellungen', settings, { run: 'Alles Einstellbare an einem Ort.', off: 'Was geht ohne Netz noch?', err: 'Anmeldung abgelaufen.', empty: 'Noch nicht verbunden.' }]
];

const pages = [
	page('Todolino Wächter fertigstellen', 'Konzept zur Karte CE056BDA · nur Entwurf, noch nichts gebaut', `<div class="doc"><h3>Vorschlag</h3>${part('Vorschlag')}<h3>Frage an dich</h3>${part('Frage an Lino')}<h3>Vier Zustände, gleiche Regeln</h3>${part('Zustände')}</div>`),
	page('Bestand und Lücken', 'Was die App heute kann und was zu „fertig“ fehlt · Paket = Reihenfolge beim Bauen', `<div class="doc">${part('Bestand und Lücken')}</div>`),
	page('Bau in Paketen', 'Jedes Paket ist für sich fertig und nutzbar', `<div class="doc">${part('Bau in Paketen')}</div>`),
	page('Symbol in der Menüleiste', 'Hier prüfen: Erkennst du die Zustände am Zeichen, nicht nur an der Farbe?', both(symbols)),
	...Object.keys(NAMES).map((s) => page(`Menü (Klick auf das Symbol) · ${NAMES[s]}`, `Hier prüfen: ${{ run: 'Reicht das ohne Fenster? Kein Scrollen mehr.', off: 'Ist „offline“ sofort klar?', err: 'Das Dringende steht oben.', empty: 'Erster Start.' }[s]}`, pair(menus[s]))),
	...views.flatMap(([name, v, look]) => Object.keys(NAMES).map((s) => page(`${name} · ${NAMES[s]}`, `Hier prüfen: ${look[s]}`, both(v[s]())))),
	...dialogs.map(([name, d]) => page(`Dialog · ${name}`, 'Hier prüfen: Wortlaut.', pair(d))),
	page('Danach · Auftrag freigegeben', 'Hier prüfen: Sieht man, dass es geklappt hat?', both(success[0])),
	page('Danach · Ordner freigegeben', 'Hier prüfen: Sieht man, dass es geklappt hat?', both(success[1])),
	...between.map(([name, look, w]) => page(name, `Hier prüfen: ${look}`, both(w)))
];

const css = `
@page{size:1000px 1546px;margin:0}
*{box-sizing:border-box;margin:0;padding:0;font-style:normal}
body{font:13px/1.4 -apple-system,BlinkMacSystemFont,sans-serif;color:#1d1d1f;-webkit-print-color-adjust:exact;print-color-adjust:exact;background:#fff}
.page{width:1000px;height:1546px;overflow:hidden;padding:30px 40px;break-after:page;display:flex;flex-direction:column;gap:12px}
h2{font-size:28px}.look{font-size:16px;color:#55555a}
.th-light{--bg:#f5f5f7;--side:#e9e9ee;--card:#fff;--ink:#1d1d1f;--mut:#5f5f66;--line:#dcdce1;--acc:#0060d0;--btn:#fff;--stage:#cfd6e2;--redbg:#fde8e7;--redink:#a8140c;--ylbg:#fff3d1;--ylink:#7a5200;--okbg:#e3f6e8;--okink:#14652c;--sel:#d5d5dc}
.th-dark{--bg:#1e1e20;--side:#28282b;--card:#2c2c2f;--ink:#f2f2f4;--mut:#b0b0b8;--line:#3f3f45;--acc:#0a6cdf;--btn:#3a3a3f;--stage:#0b0c10;--redbg:#44201f;--redink:#ffb4ae;--ylbg:#40331257;--ylink:#ffd978;--okbg:#17361f;--okink:#9be8ae;--sel:#414147}
.stage{background:var(--stage);border-radius:14px;padding:10px 20px 18px;color:var(--ink);display:flex;flex-direction:column;align-items:center;gap:8px}
.stage>small{align-self:flex-start;font-size:13px;font-weight:600}
.side{display:flex;gap:20px;justify-content:center;align-items:flex-start}.side>.stage{width:450px}
.win{width:880px;height:632px;display:flex;border-radius:12px;overflow:hidden;background:var(--bg);border:1px solid var(--line);box-shadow:0 10px 30px #0004}
nav{width:190px;background:var(--side);padding:12px 10px;display:flex;flex-direction:column;gap:2px;border-right:1px solid var(--line)}
.lights{display:flex;gap:8px;padding:2px 4px 16px}.lights i{width:12px;height:12px;border-radius:50%;background:#ff5f57}.lights i+i{background:#febc2e}.lights i+i+i{background:#28c840}
.nav{display:flex;gap:9px;align-items:center;padding:6px 8px;border-radius:7px}.nav.sel{background:var(--sel);font-weight:600}.nav span{flex:1}
.nav u{text-decoration:none;font-size:11px;font-weight:700;background:var(--card);border-radius:9px;padding:0 7px}
.foot{margin-top:auto;display:flex;gap:8px;align-items:center;padding:6px 8px;font-size:12px}
main{flex:1;padding:18px 22px;display:flex;flex-direction:column;gap:10px;min-width:0}
header{display:flex;justify-content:space-between;align-items:center;gap:12px}h1{font-size:22px}header span{color:var(--mut)}
.dot{display:inline-block;width:10px;height:10px;border-radius:50%;flex:none}
.gruen{background:#2fb552}.gelb{background:#eaa800}.rot{background:#e5372d}.blau{background:#1485ff}.grau{background:#8e8e93}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:2px 12px}
.row{display:flex;align-items:center;gap:11px;padding:8px 0}.row+.row{border-top:1px solid var(--line)}
.row .grow{flex:1;min-width:0}.row b{display:block;font-weight:600}.row span{color:var(--mut);display:block;font-size:12px}.grow{flex:1}
time{font-variant-numeric:tabular-nums;color:var(--mut);width:36px}
.btn{display:inline-flex!important;gap:5px;align-items:center;white-space:nowrap;padding:4px 11px;border-radius:6px;background:var(--btn);border:1px solid var(--line);color:var(--ink)!important;font-size:12px;font-weight:500}
.btn.prim{background:var(--acc);border-color:var(--acc);color:#fff!important}.btn.dis{opacity:.4}.btn.danger{background:#c9251c;border-color:#c9251c;color:#fff!important}
.spin{width:12px;height:12px;border:2px solid var(--line);border-top-color:var(--ink);border-radius:50%;display:inline-block}.spin.big{width:32px;height:32px;border-width:3px}
.row strong.errt{font-weight:700}
.band{display:flex;gap:11px;align-items:center;border-radius:10px;padding:10px 12px}.band div{flex:1}.band b{display:block}.band span{font-size:12px}.band svg{flex:none}
.errb{background:var(--redbg);color:var(--redink)}.warnb{background:var(--ylbg);color:var(--ylink)}.okb{background:var(--okbg);color:var(--okink)}
.sec{display:flex;font-size:12px;color:var(--mut);padding:2px 2px 0;margin-bottom:-4px}
.tiles{display:flex;gap:10px}.tile{flex:1;padding:10px 12px}.th{display:flex;gap:7px;align-items:center;color:var(--mut)}.th span{flex:1}
.tile em{display:block;font-size:22px;font-weight:700;margin:4px 0}.sub{font-size:11.5px;color:var(--mut)}
.bar{height:5px;border-radius:3px;background:var(--line);margin-bottom:6px}.bar i{display:block;height:5px;border-radius:3px}
.empty{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;text-align:center;color:var(--mut);padding:10px 40px}.empty b{color:var(--ink);font-size:16px}.empty span:not(.btn){max-width:380px}
.num{width:24px;height:24px;border-radius:50%;border:1.5px solid var(--mut);display:grid;place-items:center;font-weight:700;flex:none}
.note{font-size:12px;color:var(--mut)}
pre{font:11.5px/1.6 ui-monospace,monospace;color:var(--mut);border-top:1px solid var(--line);padding:8px 0}
.seg{display:flex;background:var(--side);border-radius:7px;padding:2px;align-self:flex-start}.seg span{padding:3px 12px;border-radius:5px}.seg .sel{background:var(--card);font-weight:600}.seg.dis{opacity:.4}
.sw{width:36px;height:21px;border-radius:11px;background:var(--line);display:block!important;position:relative;flex:none}.sw i{position:absolute;top:2px;left:2px;width:17px;height:17px;border-radius:50%;background:#fff;box-shadow:0 1px 2px #0006}.sw.on{background:#2fb552}.sw.on i{left:17px}
.field{display:inline-block!important;min-width:150px;padding:4px 10px;border-radius:6px;border:1px solid var(--line);background:var(--card);color:var(--ink)!important;font-size:12px}.field.ph{color:var(--mut)!important}
.pop{width:340px;background:var(--bg);border:1px solid var(--line);border-radius:12px;box-shadow:0 10px 30px #0004;padding:12px;display:flex;flex-direction:column;gap:9px}
.ph1{display:flex;gap:10px;align-items:center}.ph1 b{display:block;font-size:15px}.ph1 span{font-size:12px;color:var(--mut)}
.mini{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:4px 10px}.mini>span{display:flex;gap:8px;align-items:center;padding:4px 0}.mini b{margin-left:auto}
.pfoot{display:flex;gap:6px;align-items:center;border-top:1px solid var(--line);padding-top:9px}.quit{font-size:12px;color:var(--mut)}
.sheet{width:360px;background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px;display:flex;flex-direction:column;gap:10px;box-shadow:0 10px 30px #0004}.sheet>b{font-size:15px}.acts{display:flex;gap:8px;justify-content:flex-end}.errt{color:var(--redink);font-size:12px}
.syms{width:880px;background:var(--card);border-radius:12px;padding:8px 24px;font-size:17px}.syms>div{display:flex;gap:20px;align-items:center;padding:11px 0}.syms>div+div{border-top:1px solid var(--line)}
.menubar{background:var(--side);border-radius:6px;padding:5px 14px;display:flex;gap:12px;align-items:center;font-size:14px}
.ms{width:19px;height:19px;border-radius:50%;display:grid;place-items:center;color:#fff;font-weight:800;font-size:12px}.ms.gelb{color:#1d1d1f}
.doc{font-size:16px;display:flex;flex-direction:column;gap:12px}.doc h3{font-size:19px;margin-top:8px}.doc ul{padding-left:20px;display:flex;flex-direction:column;gap:6px}
table{border-collapse:collapse;width:100%;font-size:14px}th,td{border:1px solid #ccc;padding:7px 9px;text-align:left;vertical-align:top}th{background:#efeff2}td:first-child{font-weight:600}code{font-size:.92em}
`;

const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 1000, height: 1546 } });
await p.setContent(`<!doctype html><meta charset="utf-8"><style>${css}</style>${pages.join('')}`);
await p.emulateMedia({ media: 'print' });
// Nichts darf abgeschnitten sein: weder auf der Seite noch im Fenster.
const cut = await p.evaluate(() => [...document.querySelectorAll('.page, .win, main')].flatMap((e) => e.scrollHeight > e.clientHeight + 1 || e.scrollWidth > e.clientWidth + 1 ? [`${e.closest('.page').querySelector('h2').textContent} <${e.className || e.tagName}> ${e.scrollWidth}x${e.scrollHeight} > ${e.clientWidth}x${e.clientHeight}`] : []));
await p.pdf({ path: here + 'Todolino-Waechter-Konzept-v1.pdf', preferCSSPageSize: true, printBackground: true });
await b.close();
console.log(`${pages.length} Seiten`);
if (cut.length) { console.error('Abgeschnitten:\n' + cut.join('\n')); process.exit(1); }
