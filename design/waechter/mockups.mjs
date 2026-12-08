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
	hand: 'M8 12V6a1.5 1.5 0 013 0v5M11 11V4.5a1.5 1.5 0 013 0V11M14 11V6a1.5 1.5 0 013 0v8c0 4-2 7-6 7-3 0-4-1-7-6-1-2 1-3 3-1l1 1', back: 'M15 5l-7 7 7 7',
	chip: 'M7 7h10v10H7zM10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4'
};
const ic = (n, s = 16) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="${P[n]}"/></svg>`;
const dot = (c) => `<i class="dot ${c}"></i>`;
const btn = (t, kind = '') => `<span class="btn ${kind}">${t}</span>`;
const band = (kind, title, text, action = '') => `<div class="band ${kind}">${ic(kind === 'warnb' ? 'off' : kind === 'okb' ? 'ok' : kind === 'pauseb' ? 'pause' : 'warn', 20)}<div><b>${title}</b><span>${text}</span></div>${action}</div>`;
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
const FOOT = { run: ['gruen', 'Alles läuft'], off: ['gelb', 'Offline seit 04:12'], err: ['rot', 'Braucht dich'], empty: ['grau', 'Nicht eingerichtet'], paused: ['grau', 'Angehalten'], ready: ['gruen', 'Bereit'], load: ['grau', 'Lade …'], noFolder: ['grau', 'Noch kein Ordner'] };
const win = (view, state, body) => `<div class="win"><nav><div class="lights"><i></i><i></i><i></i></div>${NAV.map(([i, n]) => `<div class="nav ${n === view ? 'sel' : ''}">${ic(i)}<span>${n}</span></div>`).join('')}<div class="foot">${dot(FOOT[state][0])}<span>${FOOT[state][1]}</span></div></nav><main>${body}</main></div>`;

// ---------- Übersicht ----------
const tiles = (disk = ['86 GB frei', 'Warnung unter 40 GB', 62, 'gruen'], stale = '') =>
	`<div class="tiles">${tile('key', 'Claude-Konten', '3 nutzbar', stale || 'von 7 · ein weiteres ab 06:10', 43, 'gruen')}${tile('disk', 'Speicherplatz', disk[0], stale || disk[1], disk[2], disk[3])}${tile('chip', 'Rechner', '36 % Last', stale || '35 W · 2 von 6 Build-Plätzen', 36, 'gruen')}</div>`;
const jobRun = row(dot('blau'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · seit 12 Minuten · „Tests laufen“', btn('Ansehen'));
const jobWait = row(dot('gelb'), 'Wochenbericht aus dem Board bauen', 'Todolino · wartet auf deine Antwort', btn('In Todolino antworten'));
const overviewBody = () => tiles() + sec('Läuft gerade') + card(jobRun) + sec('Wartet auf dich') + card(jobWait) + `<p class="note">Außerdem: Netz gut · 46 % Arbeitsspeicher frei · Container laufen · Codex pausiert bis Donnerstag 10:59</p>`;
const welcome = (n) => {
	const step = (i, title, todo, done, label) => row(`<i class="num ${i < n ? 'ok' : ''}">${i < n ? ic('ok', 14) : i}</i>`, title, i < n ? done : todo, i < n ? '' : btn(label, i === n ? 'prim' : 'dis'));
	return win('Übersicht', 'empty', head('Willkommen', 'Drei Schritte, dann arbeitet dein Mac Aufträge aus Todolino ab.') + card(
		step(1, 'Mit Todolino verbinden', 'Serveradresse eintragen und im Browser anmelden.', 'Verbunden mit todolino.example', 'Verbinden …') +
		step(2, 'Diesen Mac koppeln', 'Den Code erzeugst du in Todolino unter „Agenten und Runner“.', 'Gekoppelt als „MacBook Pro“', 'Code eingeben …') +
		step(3, 'Projektordner freigeben', 'Nur in freigegebenen Ordnern darf gearbeitet werden.', '', 'Ordner wählen …')) + `<p class="note">Ein Schritt wird aktiv, sobald der davor erledigt ist.</p>`);
};
const overview = {
	run: () => win('Übersicht', 'run', head('Alles läuft', 'Geprüft um 04:31 · nächste Prüfung in 2 Minuten', btn('Jetzt prüfen')) + overviewBody()),
	off: () => win('Übersicht', 'off', head('Offline', 'Letzter Stand vom Server: 04:12', btn('Jetzt verbinden')) + band('warnb', 'Keine Verbindung zu Todolino', 'Ich versuche es weiter. Neue Aufträge kommen erst, wenn die Verbindung steht.') + tiles() + sec('Läuft gerade') + card(row(dot('gelb'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · läuft auf dem Mac weiter · ohne Verbindung gilt er ab 04:42 als abgebrochen'))),
	err: () => win('Übersicht', 'err', head('Braucht dich', 'Geprüft um 04:31', btn('Jetzt prüfen')) + band('errb', 'Speicherplatz fast voll: 9 GB frei', 'Geplante Aufträge warten, bis 40 GB frei sind. Der Knopf zeigt, was Platz belegt.', btn('Speicher öffnen', 'prim')) + tiles(['9 GB frei', 'unter 40 GB', 96, 'rot']) + sec('Wartet') + card(row(dot('grau'), 'Abhängigkeiten im Dashboard prüfen', 'Todolino · geplant 04:15 · wartet auf Speicherplatz'))),
	empty: () => welcome(1)
};

// ---------- Aufträge ----------
const done = card(row(dot('gruen'), 'Etiketten neben dem Umschalter', 'Todolino · fertig 03:58 · 14 Minuten · Review angefragt', btn('Ansehen')) + row(dot('gruen'), 'Wetterwarnung als Mitteilung', 'Wetter · fertig 02:40 · 22 Minuten', btn('Ansehen')));
const jobs = {
	run: () => win('Aufträge', 'run', head('Aufträge', '1 läuft · 1 wartet auf dich', btn(ic('pause', 13) + ' Annahme anhalten')) + sec('Läuft') + card(jobRun + `<pre>04:19  Auftrag angenommen\n04:21  Dateien gelesen\n04:28  Tests laufen</pre>`) + sec('Wartet auf dich') + card(jobWait) + sec('Fertig') + done),
	off: () => win('Aufträge', 'off', head('Aufträge', 'Stand 04:12', btn('Jetzt verbinden')) + band('warnb', 'Offline: keine neuen Aufträge', 'Der laufende Auftrag arbeitet weiter und meldet sich, sobald die Verbindung wieder steht.') + sec('Läuft') + card(row(dot('gelb'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · Meldung wartet · Frist bis 04:42', btn('Ansehen'))) + sec('Wartet auf dich') + card(row(dot('gelb'), 'Wochenbericht aus dem Board bauen', 'Antworten geht erst wieder mit Verbindung', btn('In Todolino antworten', 'dis'))) + sec('Fertig') + done),
	err: () => win('Aufträge', 'err', head('Aufträge', '1 unklar') + band('errb', 'Bei einem Auftrag ist unklar, ob er noch läuft', 'Läuft kein Agent mehr, kannst du ihn abbrechen. Dann nimmt „todo-apple“ wieder Aufträge an.', btn('Auftrag abbrechen …', 'prim')) + sec('Unklar') + card(row(dot('rot'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · zuletzt gemeldet 02:11 · Mac war im Ruhezustand', btn('Ansehen'))) + sec('Fertig') + done, '!'),
	empty: () => win('Aufträge', 'ready', head('Aufträge', 'Bereit', btn(ic('pause', 13) + ' Annahme anhalten')) + empty('play', 'Noch keine Aufträge', 'Gib in Todolino bei einer Karte „Agent starten“ und wähle diesen Mac. Der Auftrag erscheint dann hier.', btn('Todolino öffnen', 'prim')))
};

// ---------- Ein Auftrag ----------
const back = `<div class="back">${ic('back', 13)} Aufträge</div>`;
const facts = (...f) => card(`<div class="facts">${f.map(([k, v]) => `<div><span>${k}</span><b>${v}</b></div>`).join('')}</div>`);
const steps = (...l) => sec('Schritte') + card(`<pre class="steps">${l.join('\n')}</pre>`);
const TITLE = 'Kalender: Tagesansicht auf dem iPhone';
const openT = (kind = '') => btn('In Todolino öffnen', kind);
const detail = (st, sub, body, action = openT(), badge = '') => win('Aufträge', st, back + head(TITLE, sub, action) + body, badge);
const base = ['04:19  Auftrag angenommen', '04:21  Dateien gelesen', '04:24  Dateien geändert'];
const job = {
	run: () => detail('run', 'Todolino · läuft seit 12 Minuten', facts(['Ordner', 'todo-apple'], ['Gestartet', '04:19'], ['Zeitlimit', '30 Minuten']) + steps(...base, '04:28  Tests laufen') + `<p class="note">Anhalten oder abbrechen geht in Todolino an der Karte.</p>`),
	off: () => detail('off', 'Todolino · läuft auf dem Mac weiter', band('warnb', 'Offline: Meldungen warten', 'Ohne Verbindung gilt der Auftrag ab 04:42 als abgebrochen.') + facts(['Ordner', 'todo-apple'], ['Gestartet', '04:19'], ['Zeitlimit', '30 Minuten']) + steps(...base, '04:28  Tests laufen'), openT('dis')),
	err: () => detail('err', 'Todolino · unklar seit 02:11', band('errb', 'Unklar, ob dieser Auftrag noch läuft', 'Der Mac war im Ruhezustand. Läuft kein Agent mehr, kannst du ihn abbrechen.', btn('Auftrag abbrechen …', 'prim')) + facts(['Ordner', 'todo-apple'], ['Gestartet', '01:52'], ['Zuletzt gemeldet', '02:11']) + steps('01:52  Auftrag angenommen', '01:58  Dateien gelesen', '02:11  Tests laufen'), openT(), '!'),
	empty: () => detail('run', 'Todolino · eben angenommen', facts(['Ordner', 'todo-apple'], ['Gestartet', '04:19'], ['Zeitlimit', '30 Minuten']) + empty('clock', 'Noch keine Schritte', 'Sobald der Agent arbeitet, steht hier jeder Schritt mit Uhrzeit.')),
	done: () => detail('run', 'Todolino · fertig um 04:33', facts(['Ordner', 'todo-apple'], ['Dauer', '14 Minuten'], ['Prüfbefehl', 'bestanden']) + sec('Ergebnis') + card(row(dot('gruen'), 'Tagesansicht zeigt Termine im Zeitraster', 'Review in Todolino angefragt')) + steps(...base, '04:28  Tests laufen', '04:33  Fertig gemeldet')),
	stopped: () => detail('run', 'Todolino · abgebrochen um 04:33', facts(['Ordner', 'todo-apple'], ['Gestartet', '01:52'], ['Zuletzt gemeldet', '02:11']) + sec('Ergebnis') + card(row(dot('grau'), 'Von dir abgebrochen', 'Was der Agent schon geändert hat, liegt noch im Ordner. In Todolino neu startbar.')) + steps('01:52  Auftrag angenommen', '01:58  Dateien gelesen', '02:11  Tests laufen', '04:33  Abgebrochen'))
};

// ---------- Projekte ----------
const folders = (broken = false) => card(
	row(ic('folder', 22), 'Todolino · todo-apple', '~/Development/Xcode/todo · Prüfbefehl: scripts/test.sh', btn('Ändern')) +
	row(ic('folder', 22), 'Todolino · todo', '~/Development/PhpstormProjects/todo · Prüfbefehl: scripts/test.sh', btn('Ändern')) +
	(broken ? row(ic('folder', 22), 'Wetter · weather', '~/Development/Xcode/weather · <strong class="errt">kein Zugriff</strong>', btn('Ändern')) : row(ic('folder', 22), 'Wetter · weather', '~/Development/Xcode/weather · ohne Prüfbefehl', btn('Ändern'))));
const add = (kind = 'prim') => btn(ic('plus', 13) + ' Ordner freigeben', kind);
const waiting = win('Projekte', 'run', head('Projekte', '1 Ordner wartet auf Todolino', add()) + card(
	row(ic('folder', 22), 'Todolino · todo-apple', '~/Development/Xcode/todo · Prüfbefehl: scripts/test.sh', btn('Ändern')) +
	row(ic('folder', 22), 'weather', '<strong class="warnt">Wartet auf Zuordnung in Todolino</strong>', btn('Kennung kopieren') + btn('Ändern'))) + `<p class="note">Sobald in Todolino ein Projekt mit diesem Ordner verbunden ist, steht sein Name hier.</p>`);
const projects = {
	run: () => win('Projekte', 'run', head('Projekte', 'In diesen Ordnern darf dein Mac arbeiten.', add()) + folders() + `<p class="note">Ohne Freigabe fasst die App keinen Ordner an. Freigaben bleiben nur auf diesem Mac.</p>`),
	off: () => win('Projekte', 'off', head('Projekte', 'Stand 04:12', add('dis')) + band('warnb', 'Offline: Zuordnung zu Todolino nicht prüfbar', 'Deine Freigaben bleiben. Neue Ordner kannst du freigeben, sobald die Verbindung steht.') + folders()),
	err: () => win('Projekte', 'err', head('Projekte', '1 Ordner nicht lesbar', add('plain')) + band('errb', 'Kein Zugriff auf „weather“', 'macOS erlaubt den Zugriff auf diesen Ordner nicht. Aufträge für Wetter bleiben liegen.', btn('Zugriff erlauben', 'prim')) + folders(true) + `<p class="note">Der Knopf öffnet Systemeinstellungen › Datenschutz &amp; Sicherheit.</p>`),
	empty: () => win('Projekte', 'noFolder', head('Projekte', 'In diesen Ordnern darf dein Mac arbeiten.') + empty('folder', 'Noch kein Ordner freigegeben', 'Wähle den Ordner eines Projekts. Erst dann kann dein Mac dafür Aufträge annehmen.', add()))
};

// ---------- Verlauf ----------
const ev = (c, t, title, sub) => row(`<time>${t}</time>${dot(c)}`, title, sub);
const filter = (dis = '') => `<div class="seg ${dis}"><span class="sel">Alles</span><span>Aufträge</span><span>Antworten</span><span>Konten</span><span>Rechner</span></div>`;
const events = sec('Heute') + card(
	ev('blau', '04:19', 'Auftrag gestartet', 'Todolino · Kalender: Tagesansicht auf dem iPhone') +
	ev('gelb', '04:02', 'Frage an dich', 'Todolino · Wochenbericht aus dem Board bauen') +
	ev('gruen', '03:58', 'Auftrag fertig', 'Todolino · Etiketten neben dem Umschalter') +
	ev('grau', '03:20', 'Claude-Konto gewechselt', 'Konto 5 war zu 87 % verbraucht, weiter mit Konto 1'));
const yesterday = sec('Gestern') + card(
	ev('gruen', '22:40', 'Auftrag fertig', 'Wetter · Wetterwarnung als Mitteilung') +
	ev('gelb', '18:05', 'Speicherplatz knapp', 'Nur noch 38 GB frei'));
const older = `<div>${btn('Ältere Tage anzeigen')}</div>`;
const history = {
	run: () => win('Verlauf', 'run', head('Verlauf', 'Neueste zuerst') + filter() + events + yesterday + older),
	off: () => win('Verlauf', 'off', head('Verlauf', 'Neueste zuerst') + band('warnb', 'Offline seit 04:12', 'Antworten aus Todolino fehlen, bis die Verbindung steht.') + filter() + events + yesterday),
	err: () => win('Verlauf', 'run', head('Verlauf', 'Nicht lesbar') + band('errb', 'Das Protokoll lässt sich nicht lesen', 'Die Datei ist beschädigt. Aufträge laufen weiter. Die alte Datei bleibt als Kopie erhalten.', btn('Neu beginnen', 'prim'))),
	empty: () => win('Verlauf', 'run', head('Verlauf', 'Neueste zuerst') + filter('dis') + empty('clock', 'Noch nichts passiert', 'Gestartete und fertige Aufträge, Antworten und Kontowechsel stehen dann hier, Tag für Tag.'))
};

const quietToday = win('Verlauf', 'run', head('Verlauf', 'Neueste zuerst') + filter() + sec('Heute') + `<p class="note">Heute noch nichts passiert.</p>` + yesterday + older);

// ---------- Einstellungen ----------
const general = (planned = false) => sec('Allgemein') + card(
	setting('Beim Anmelden starten', 'Wächter und Auftragsannahme starten mit dem Mac.', check(true)) +
	setting('Mitteilungen', 'Wenn etwas deine Hilfe braucht.', check(true)) +
	setting('Geplante Karten wirklich starten', planned ? 'Karten mit Uhrzeit starten von selbst.' : 'Aus: Es wird nur angezeigt, was starten würde.', check(planned)));
const machine = sec('Rechner') + card(setting('Leistung für Builds', 'Mehr Kerne sind schneller und lauter.', field('4 starke Kerne ⌄')) + setting('Strom-Grenze 40 W', 'Gerade 35 W.', check(false)));
const account = (who, sub, action) => sec('Todolino') + card(setting(who, sub, action) + setting('Dieser Mac', 'Gekoppelt als „MacBook Pro“', btn('Entkoppeln …')));
const settings = {
	run: () => win('Einstellungen', 'run', head('Einstellungen', 'Änderungen gelten sofort.') + account('Angemeldet', 'todolino.example', btn('Abmelden')) + general() + machine),
	off: () => win('Einstellungen', 'off', head('Einstellungen', 'Änderungen gelten sofort.') + band('warnb', 'Offline: Konto-Änderungen gehen gerade nicht', 'Alles unter „Allgemein“ und „Rechner“ kannst du trotzdem ändern.') + sec('Todolino') + card(setting('Angemeldet', 'todolino.example · zuletzt erreicht 04:12', btn('Abmelden', 'dis')) + setting('Dieser Mac', 'Gekoppelt als „MacBook Pro“', btn('Entkoppeln …', 'dis'))) + general() + machine),
	err: () => win('Einstellungen', 'err', head('Einstellungen', 'Änderungen gelten sofort.') + band('errb', 'Anmeldung abgelaufen', 'Antworten aus Todolino und geplante Starts ruhen, bis du dich neu anmeldest.', btn('Neu anmelden', 'prim')) + sec('Todolino') + card(setting('Dieser Mac', 'Gekoppelt als „MacBook Pro“', btn('Entkoppeln …'))) + general() + machine),
	empty: () => win('Einstellungen', 'empty', head('Einstellungen', 'Noch nicht verbunden.') + sec('Todolino') + card(setting('Mit Todolino verbinden', 'Serveradresse eintragen und im Browser anmelden.', btn('Verbinden …', 'prim')) + setting('Dieser Mac', 'Koppeln geht nach dem Verbinden.', btn('Code eingeben …', 'dis'))) + general() + machine)
};

// ---------- Menü ----------
const menu = (c, title, sub, body, foot = ['Fenster öffnen', ic('pause', 13) + ' Annahme anhalten']) => `<div class="pop"><div class="ph1">${dot(c)}<div class="grow"><b>${title}</b><span>${sub}</span></div></div>${body}<div class="pfoot">${btn(foot[0])}${foot[1] ? btn(foot[1]) : ''}<span class="grow"></span><span class="quit">Beenden</span></div></div>`;
const mini = (disk = ['gruen', '86 GB frei']) => `<div class="mini"><span>${dot('gruen')}Claude-Konten<b>3 nutzbar</b></span><span>${dot(disk[0])}Speicher<b>${disk[1]}</b></span><span>${dot('gruen')}Rechner<b>36 %</b></span></div>`;
const menus = {
	run: menu('gruen', 'Alles läuft', 'Geprüft um 04:31', mini() + sec('Läuft gerade') + row(dot('blau'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · seit 12 Minuten') + sec('Wartet auf dich') + row(dot('gelb'), 'Wochenbericht aus dem Board bauen', 'Eine Frage offen') + `<div>${btn('In Todolino antworten')}</div>`),
	off: menu('gelb', 'Offline', 'Letzter Stand 04:12', band('warnb', 'Keine Verbindung zu Todolino', 'Ich versuche es weiter.') + mini() + sec('Läuft gerade') + row(dot('gelb'), 'Kalender: Tagesansicht auf dem iPhone', 'läuft weiter · Frist bis 04:42'), ['Fenster öffnen', 'Jetzt verbinden']),
	err: menu('rot', 'Braucht dich', 'Geprüft um 04:31', band('errb', 'Nur noch 9 GB frei', 'Geplante Aufträge warten.', btn('Speicher öffnen', 'prim')) + mini(['rot', '9 GB frei'])),
	empty: menu('grau', 'Noch nicht eingerichtet', 'Drei Schritte, etwa 2 Minuten', empty('play', 'Los geht’s', 'Verbinden, Mac koppeln, Ordner freigeben.', btn('Einrichten', 'prim')), ['Fenster öffnen', ''])
};

const menuPaused = menu('grau', 'Angehalten', 'Seit 04:33 keine neuen Aufträge', mini() + sec('Läuft noch zu Ende') + row(dot('blau'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · seit 14 Minuten'), ['Fenster öffnen', 'Wieder annehmen']);

// ---------- Dialoge und Erfolg ----------
const sheet = (title, text, body, buttons) => `<div class="sheet"><b>${title}</b><span>${text}</span>${body}<div class="acts">${buttons}</div></div>`;
const label = (t, c) => `<div class="lab"><span>${t}</span>${c}</div>`;
const connect = (body, ok = 'prim') => sheet('Mit Todolino verbinden', 'Die Adresse, unter der du Todolino im Browser öffnest.', body, btn('Abbrechen') + btn('Anmelden', ok));
const addr = field('https://todolino.example');
const setupDialogs = {
	connect: [
		['Verbinden · Adresse fehlt', '„Anmelden“ bleibt aus, bis eine Adresse da steht.', connect(field('https://…', true), 'dis')],
		['Verbinden · Adresse eingetragen', 'Ein Feld, ein Knopf.', connect(addr)],
		['Verbinden · wartet auf den Browser', 'Ist klar, dass es im Browser weitergeht?', sheet('Im Browser anmelden', 'Melde dich dort an und erlaube den Zugriff. Danach geht es hier von selbst weiter.', '<div class="wait"><i class="spin"></i> Warte auf den Browser</div>', btn('Abbrechen') + btn('Browser erneut öffnen'))],
		['Verbinden · Adresse antwortet nicht', 'Wortlaut.', connect(addr + '<em class="errt">Unter dieser Adresse antwortet kein Todolino. Prüfe die Schreibweise und dein Netz.</em>')]
	],
	folder: [
		['Ordner wählen · Projekt zuordnen', 'Nach dem Ordner-Fenster von macOS. Todolino wartet schon auf diesen Mac.', sheet('Ordner zuordnen', '~/Development/Xcode/weather', label('Projekt aus Todolino', field('Wetter · weather ⌄')) + label('Prüfbefehl (freiwillig)', field('scripts/test.sh', true)), btn('Abbrechen') + btn('Ordner freigeben', 'prim'))],
		['Ordner wählen · in Todolino noch nicht verbunden', 'Verbinden geht nur in Todolino. Ist der Weg verständlich?', sheet('Noch in Todolino verbinden', 'Für diesen Ordner wartet kein Projekt. Verbinde es in Todolino unter „Agenten und Runner“ mit „MacBook Pro“ und trage diese Ordner-Kennung ein:', field('3f9c1a7e-52b4-4d0e-9a61-0c8e2b7d41aa') + `<div>${btn('Kennung kopieren')}</div>`, btn('Später') + btn('Todolino öffnen', 'prim'))],
		['Ändern (Knopf in „Projekte“)', 'Alles zu einem Ordner an einer Stelle.', sheet('Wetter · weather', '~/Development/Xcode/weather', label('Prüfbefehl (freiwillig)', field('scripts/test.sh', true)) + label('Zeitlimit für den Prüfbefehl', field('30 Minuten ⌄')) + `<div>${btn('Freigabe entfernen …', 'quiet')}</div>`, btn('Abbrechen') + btn('Sichern', 'prim'))],
		['Freigabe entfernen', 'Folge und Rückweg.', sheet('Freigabe für „weather“ entfernen?', 'Dein Mac nimmt für Wetter keine Aufträge mehr an. Der Ordner und seine Dateien bleiben. Du kannst ihn jederzeit neu freigeben.', '', btn('Abbrechen') + btn('Freigabe entfernen', 'danger'))]
	]
};
const dialogs = [
	['Mac koppeln', sheet('Diesen Mac koppeln', 'Code aus Todolino › „Agenten und Runner“.', field('7K4M-2QXP'), btn('Abbrechen') + btn('Koppeln', 'prim'))],
	['Mac koppeln: Code falsch', sheet('Diesen Mac koppeln', 'Code aus Todolino › „Agenten und Runner“.', field('7K4M-2QXO') + '<em class="errt">Der Code stimmt nicht oder ist abgelaufen. Erzeuge in Todolino einen neuen.</em>', btn('Abbrechen') + btn('Koppeln', 'prim'))],
	['Unklaren Auftrag abbrechen', sheet('Auftrag abbrechen?', 'Ich habe nachgesehen: Im Ordner läuft kein Agent mehr. Der Auftrag gilt dann als abgebrochen. Was der Agent schon geändert hat, bleibt im Ordner liegen.', '', btn('Zurück') + btn('Auftrag abbrechen', 'danger'))],
	['Abbrechen geht noch nicht', sheet('Der Agent läuft noch', 'Im Ordner „todo-apple“ arbeitet noch ein Agent. Abbrechen geht erst, wenn er beendet ist.', '', btn('Schließen') + btn('Erneut prüfen', 'prim'))],
	['Geplante Karten scharf schalten', sheet('Geplante Karten wirklich starten?', 'Karten mit Uhrzeit und Erlaubnis starten dann von selbst auf diesem Mac, auch nachts. Du kannst das jederzeit wieder ausschalten.', '', btn('Abbrechen') + btn('Starts erlauben', 'prim'))],
	['Mac entkoppeln', sheet('Diesen Mac entkoppeln?', 'Er nimmt dann keine Aufträge mehr an. Deine Ordner und Dateien bleiben. Zum Zurückholen brauchst du einen neuen Code.', '', btn('Abbrechen') + btn('Entkoppeln', 'danger'))]
];
const success = [
	win('Aufträge', 'run', head('Aufträge', 'Bereit', btn(ic('pause', 13) + ' Annahme anhalten')) + band('okb', 'Auftrag abgebrochen', 'Der Ordner „todo-apple“ nimmt wieder Aufträge an.') + sec('Abgebrochen') + card(row(dot('grau'), 'Kalender: Tagesansicht auf dem iPhone', 'Todolino · abgebrochen 04:33 · in Todolino neu startbar', btn('Ansehen'))) + sec('Fertig') + done),
	win('Projekte', 'run', head('Projekte', 'In diesen Ordnern darf dein Mac arbeiten.', add()) + band('okb', '„weather“ ist freigegeben', 'Dein Mac nimmt jetzt Aufträge für Wetter an.') + folders())
];
const between = [
	['Danach · Annahme angehalten', 'Ist klar, dass nichts Neues kommt, und wie es weitergeht?', win('Aufträge', 'paused', head('Aufträge', 'Angehalten seit 04:33', btn('Wieder annehmen', 'prim')) + band('pauseb', 'Neue Aufträge werden nicht angenommen', 'Der laufende Auftrag arbeitet noch zu Ende.') + sec('Läuft') + card(jobRun) + sec('Fertig') + done)],
	['Während · Prüfen', 'Sieht man, dass gerade etwas passiert? Der alte Stand bleibt stehen.', win('Übersicht', 'run', head('Prüfe …', 'Stand 04:31 · dauert etwa eine Minute', `<span class="btn dis"><i class="spin"></i> Prüft</span>`) + overviewBody())],
	['Während · erstes Laden', 'Kurz nach dem Start: kein leeres Fenster.', win('Aufträge', 'load', head('Aufträge', '') + `<div class="empty"><i class="spin big"></i><b>Aufträge werden geladen</b></div>`)]
];
const icons = [['gruen', 'ok', 'Alles läuft', 'Haken im Kreis'], ['blau', 'play', 'Ein Auftrag läuft', 'Dreieck nach rechts im Kreis'], ['grau', 'pause', 'Angehalten', 'zwei Balken im Kreis'], ['gelb', 'off', 'Offline', 'durchgestrichenes WLAN'], ['gelb tri', '!', 'Achtung (z. B. Speicher wird knapp)', 'Warndreieck'], ['rot oct', 'hand', 'Braucht dich', 'Hand im Achteck'], ['grau sq', '?', 'Keine aktuellen Daten', 'Fragezeichen im Quadrat']];
const symbols = `<div class="syms">${icons.map(([c, i, t, form]) => `<div><span class="menubar"><span class="ms ${c}">${i === '?' || i === '!' ? i : ic(i, 13)}</span> 04:31</span><b>${t}</b><span class="form">${form}</span></div>`).join('')}</div>`;

// ---------- Andere Entwürfe ----------
const chips = (disk = ['gruen', '86 GB frei']) => `<div class="chips"><span>${dot('gruen')}3 Konten</span><span>${dot(disk[0])}${disk[1]}</span><span>${dot('gruen')}36 % Last</span></div>`;
const narrow = (st, title, sub, body) => `<div class="win slim"><main><div class="lights"><i></i><i></i><i></i></div><div class="seg"><span class="sel">Jetzt</span><span>Projekte</span><span>Verlauf</span><span>Mehr</span></div><div class="ph1">${dot(FOOT[st][0])}<div class="grow"><b>${title}</b><span>${sub}</span></div></div>${body}</main></div>`;
const slimRow = (c, t, sub) => card(row(dot(c), t, sub, ''));
const design2 = {
	run: narrow('run', 'Alles läuft', 'Geprüft um 04:31', chips() + sec('Braucht dich') + slimRow('gelb', 'Wochenbericht aus dem Board bauen', 'Eine Frage offen') + sec('Läuft') + slimRow('blau', TITLE, 'Todolino · seit 12 Minuten') + sec('Fertig') + done),
	err: narrow('err', 'Braucht dich', 'Geprüft um 04:31', chips(['rot', '9 GB frei']) + band('errb', 'Nur noch 9 GB frei', 'Geplante Aufträge warten.', btn('Speicher öffnen', 'prim')) + sec('Wartet') + slimRow('grau', 'Abhängigkeiten im Dashboard prüfen', 'geplant 04:15') + sec('Fertig') + done)
};
const inApp = (body) => `<div class="win"><nav><div class="lights"><i></i><i></i><i></i></div>${[['home', 'Für dich'], ['ok', 'Aufgaben'], ['folder', 'Projekte'], ['clock', 'Suchen']].map(([i, n]) => `<div class="nav">${ic(i)}<span>${n}</span></div>`).join('')}<div class="nav sel">${ic('chip')}<span>Dieser Mac</span></div><div class="foot"><span>Todolino-App</span></div></nav><main>${body}</main></div>`;
const design3 = {
	run: inApp(head('Dieser Mac', 'Runner läuft · geprüft um 04:31', btn(ic('pause', 13) + ' Annahme anhalten')) + sec('Läuft') + card(jobRun) + sec('Wartet auf dich') + card(jobWait) + sec('Fertig') + done + `<p class="note">Konten, Speicherplatz und Rechner bleiben in der Wächter-App. Es gäbe also zwei Orte.</p>`),
	err: inApp(head('Dieser Mac', '1 unklar') + band('errb', 'Bei einem Auftrag ist unklar, ob er noch läuft', 'Läuft kein Agent mehr, kannst du ihn abbrechen.', btn('Auftrag abbrechen …', 'prim')) + sec('Unklar') + card(row(dot('rot'), TITLE, 'Todolino · zuletzt gemeldet 02:11', btn('Ansehen'))) + sec('Fertig') + done)
};
const today = `data:image/png;base64,${readFileSync(here + 'heute-menu.png').toString('base64')}`;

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
	['Aufträge', jobs, { run: 'Laufend, wartend, fertig: fehlt dir eine Angabe je Auftrag?', off: 'Der laufende Auftrag bleibt sichtbar, Antworten ist aus.', err: 'Unklarer Auftrag: steht die Folge schon im Hinweis?', empty: 'Sagt die leere Seite, wie ein Auftrag hierher kommt?' }],
	['Projekte', projects, { run: 'Ordner je Projekt, mit Prüfbefehl.', off: 'Freigaben bleiben, neue erst mit Netz.', err: 'Ordner ohne Zugriff: führt der Knopf weiter?', empty: 'Erster Ordner.' }],
	['Verlauf', history, { run: 'Ereignisse in Alltagssprache statt Code-Namen.', off: 'Was fehlt ohne Netz?', err: 'Nur der Verlauf ist betroffen, der Rest läuft.', empty: 'Noch nichts passiert.' }],
	['Einstellungen', settings, { run: 'Alles Einstellbare an einem Ort.', off: 'Was geht ohne Netz noch?', err: 'Anmeldung abgelaufen.', empty: 'Noch nicht verbunden.' }]
];

const dlg = (list, prefix = 'Dialog · ') => list.map(([name, look, d]) => page(prefix + name, `Hier prüfen: ${look}`, pair(d)));
const flow = (name, look, w) => page(name, `Hier prüfen: ${look}`, both(w));
const viewPages = ([name, v, look]) => Object.keys(NAMES).map((s) => page(`${name} · ${NAMES[s]}`, `Hier prüfen: ${look[s]}`, both(v[s]())));
const JOB = { run: ['läuft', 'Das öffnet „Ansehen“. Reichen diese Angaben?'], off: ['offline', 'Frist ohne Netz.'], err: ['Fehler (unklar)', 'Steht die Folge vor dem Klick da?'], empty: ['noch ohne Schritte', 'Kurz nach dem Start.'], done: ['fertig', 'Ergebnis zuerst.'], stopped: ['abgebrochen', 'Was ist mit den Dateien?'] };

const pages = [
	page('Todolino Wächter fertigstellen', 'Konzept zur Karte CE056BDA, Fassung 2 · nur Entwurf, noch nichts gebaut', `<div class="doc"><h3>Vorschlag</h3>${part('Vorschlag')}<h3>Frage an dich</h3>${part('Frage an Lino')}${part('Drei Entwürfe')}</div>`),
	page('Neu in Fassung 2', 'Fassung 1 ist überholt', `<div class="doc">${part('Neu in Fassung 2')}<h3>Vier Zustände, gleiche Regeln</h3>${part('Zustände')}</div>`),
	page('Bestand und Lücken', 'Was die App heute kann und was zu „fertig“ fehlt · Paket = Reihenfolge beim Bauen', `<div class="doc">${part('Bestand und Lücken')}</div>`),
	page('Bau in Paketen', 'Jedes Paket ist für sich fertig und nutzbar', `<div class="doc">${part('Bau in Paketen')}</div>`),
	page('Menü heute und im Vorschlag', 'Hier prüfen: links ein echtes Bildschirmfoto von heute, rechts der Vorschlag.', `<div class="cmp"><div><b>Heute (muss gescrollt werden)</b><img src="${today}"></div><div class="th-light stage"><b>Vorschlag (Entwurf 1)</b>${menus.run}</div></div>`),
	flow('Entwurf 2 · schmales Fenster · läuft', 'Alles auf einer Seite, ohne Seitenleiste. Lieber so als Entwurf 1?', design2.run),
	flow('Entwurf 2 · schmales Fenster · Fehler', 'Reicht der Platz für Ursache und Knopf?', design2.err),
	flow('Entwurf 3 · in der Todolino-App · läuft', 'Aufträge neben deinen Aufgaben, Rechnerwerte woanders.', design3.run),
	flow('Entwurf 3 · in der Todolino-App · Fehler', 'Gleicher Fehler wie in Entwurf 1, anderer Ort.', design3.err),
	page('Entwurf 1 · Symbol in der Menüleiste', 'Hier prüfen: Jedes Zeichen hat eine eigene Form, auch ohne Farbe.', both(symbols)),
	...Object.keys(NAMES).map((s) => page(`Menü (Klick auf das Symbol) · ${NAMES[s]}`, `Hier prüfen: ${{ run: 'Reicht das ohne Fenster? Knöpfe heißen wie im Fenster.', off: 'Ist „offline“ sofort klar?', err: 'Das Dringende steht oben.', empty: '„Einrichten“ öffnet die Seite „Willkommen“.' }[s]}`, pair(menus[s]))),
	page('Menü (Klick auf das Symbol) · angehalten', 'Hier prüfen: Weg zurück.', pair(menuPaused)),
	...viewPages(views[0]),
	...dlg(setupDialogs.connect),
	flow('Einrichten · Schritt 2', 'Schritt 1 ist erledigt, Schritt 2 aktiv.', welcome(2)),
	page('Dialog · Mac koppeln', 'Hier prüfen: Wortlaut.', pair(dialogs[0][1])),
	page('Dialog · Mac koppeln: Code falsch', 'Hier prüfen: Wortlaut.', pair(dialogs[1][1])),
	flow('Einrichten · Schritt 3', '„Ordner wählen“ öffnet das Ordner-Fenster von macOS, dann die nächste Seite.', welcome(3)),
	...dlg(setupDialogs.folder.slice(0, 2)),
	...viewPages(views[1]),
	...Object.entries(JOB).map(([s, [n, look]]) => flow(`Ein Auftrag · ${n}`, look, job[s]())),
	...dialogs.slice(2, 4).map(([name, d]) => page(`Dialog · ${name}`, 'Hier prüfen: Wortlaut.', pair(d))),
	flow('Danach · Auftrag abgebrochen', 'Sieht man, dass es geklappt hat?', success[0]),
	...between.map(([name, look, w]) => page(name, `Hier prüfen: ${look}`, both(w))),
	...viewPages(views[2]),
	flow('Projekte · Ordner wartet auf Todolino', 'Nach „Später“ oder solange Todolino nicht verbunden ist.', waiting),
	...dlg(setupDialogs.folder.slice(2)),
	flow('Danach · Ordner freigegeben', 'Sieht man, dass es geklappt hat?', success[1]),
	...viewPages(views[3]),
	flow('Verlauf · heute noch leer', 'Gestern bleibt sichtbar.', quietToday),
	...viewPages(views[4]),
	...dialogs.slice(4).map(([name, d]) => page(`Dialog · ${name}`, 'Hier prüfen: Wortlaut.', pair(d)))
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
.btn.prim{background:var(--acc);border-color:var(--acc);color:#fff!important}.btn.dis{opacity:.4}.btn.quiet{color:var(--redink)!important}.btn.danger{background:#c9251c;border-color:#c9251c;color:#fff!important}
.spin{width:12px;height:12px;border:2px solid var(--line);border-top-color:var(--ink);border-radius:50%;display:inline-block}.spin.big{width:32px;height:32px;border-width:3px}
.row strong.errt{font-weight:700}
.band{display:flex;gap:11px;align-items:center;border-radius:10px;padding:10px 12px}.band div{flex:1}.band b{display:block}.band span{font-size:12px}.band svg{flex:none}
.pauseb{background:var(--side);color:var(--ink);border:1px solid var(--line)}.errb{background:var(--redbg);color:var(--redink)}.warnb{background:var(--ylbg);color:var(--ylink)}.okb{background:var(--okbg);color:var(--okink)}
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
.pop{width:364px;background:var(--bg);border:1px solid var(--line);border-radius:12px;box-shadow:0 10px 30px #0004;padding:12px;display:flex;flex-direction:column;gap:9px}
.ph1{display:flex;gap:10px;align-items:center}.ph1 b{display:block;font-size:15px}.ph1 span{font-size:12px;color:var(--mut)}
.mini{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:4px 10px}.mini>span{display:flex;gap:8px;align-items:center;padding:4px 0}.mini b{margin-left:auto}
.pfoot{display:flex;gap:6px;align-items:center;border-top:1px solid var(--line);padding-top:9px}.quit{font-size:12px;color:var(--mut)}
.sheet{width:360px;background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px;display:flex;flex-direction:column;gap:10px;box-shadow:0 10px 30px #0004}.sheet>b{font-size:15px}.acts{display:flex;gap:8px;justify-content:flex-end}.errt{color:var(--redink);font-size:12px}
.syms{width:880px;background:var(--card);border-radius:12px;padding:8px 24px;font-size:17px}.syms>div{display:flex;gap:20px;align-items:center;padding:11px 0}.syms>div+div{border-top:1px solid var(--line)}
.menubar{background:var(--side);border-radius:6px;padding:5px 14px;display:flex;gap:12px;align-items:center;font-size:14px}
.ms{width:21px;height:21px;border-radius:50%;display:grid;place-items:center;color:#fff;font-weight:800;font-size:13px}.ms.gelb{color:#1d1d1f}.ms.gruen{background:#1b7a34}.ms.blau{background:#0060d0}.ms.rot{background:#c9251c}.ms.grau{background:#66666b}
.ms.tri{width:25px;border-radius:0;clip-path:polygon(50% 0,100% 100%,0 100%);padding-top:6px;font-size:12px}.ms.oct{width:23px;height:23px;border-radius:0;clip-path:polygon(30% 0,70% 0,100% 30%,100% 70%,70% 100%,30% 100%,0 70%,0 30%)}.ms.sq{border-radius:3px}.form{margin-left:auto;font-size:14px;color:var(--mut)}
.doc{font-size:16px;display:flex;flex-direction:column;gap:12px}.doc h3{font-size:19px;margin-top:8px}.doc ul{padding-left:20px;display:flex;flex-direction:column;gap:6px}
.back{display:flex;gap:4px;align-items:center;color:var(--mut);font-size:12px;margin-bottom:-6px}
.facts{display:flex;gap:28px;padding:8px 0}.facts span{display:block;font-size:11.5px;color:var(--mut)}pre.steps{border:0}
.num.ok{background:#1b7a34;border-color:#1b7a34;color:#fff}.warnt{color:var(--ylink);font-weight:700}.lab{display:flex;flex-direction:column;gap:3px;font-size:12px}.wait{display:flex;gap:8px;align-items:center}
.win.slim{width:420px}.slim main{padding:12px 14px;gap:9px}.slim .lights{padding:0}.chips{display:flex;gap:6px}.chips span{flex:1;display:flex;gap:6px;align-items:center;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:6px 8px;font-size:12px}
.cmp{display:flex;gap:24px;align-items:flex-start}.cmp>div{width:448px;display:flex;flex-direction:column;gap:8px;align-items:center}.cmp img{width:440px;border:1px solid #ccc;border-radius:8px}
table{border-collapse:collapse;width:100%;font-size:14px}th,td{border:1px solid #ccc;padding:7px 9px;text-align:left;vertical-align:top}th{background:#efeff2}td:first-child{font-weight:600}code{font-size:.92em}
`;

const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 1000, height: 1546 } });
await p.setContent(`<!doctype html><meta charset="utf-8"><style>${css}</style>${pages.join('')}`);
await p.emulateMedia({ media: 'print' });
// Nichts darf abgeschnitten sein: weder auf der Seite noch im Fenster.
const cut = await p.evaluate(() => [...document.querySelectorAll('.page, .win, main, .pop, .pfoot, .sheet')].flatMap((e) => e.scrollHeight > e.clientHeight + 1 || e.scrollWidth > e.clientWidth + 1 ? [`${e.closest('.page').querySelector('h2').textContent} <${e.className || e.tagName}> ${e.scrollWidth}x${e.scrollHeight} > ${e.clientWidth}x${e.clientHeight}`] : []));
await p.pdf({ path: here + 'Todolino-Waechter-Konzept-v2.pdf', preferCSSPageSize: true, printBackground: true });
await b.close();
console.log(`${pages.length} Seiten`);
if (cut.length) { console.error('Abgeschnitten:\n' + cut.join('\n')); process.exit(1); }
