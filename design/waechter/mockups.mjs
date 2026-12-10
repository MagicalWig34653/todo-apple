// Entwurf (kein App-Code): Mockups „Menüleiste“ und „Dieser Mac“, Konzept-PDF (Fassung 3.1) und Anhang mit den seltenen Fällen.
// Aufruf: node mockups.mjs <Ordner mit @playwright/test>   Prüfen: ./pruefen.sh
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
const { chromium } = createRequire(process.argv[2] + '/package.json')('@playwright/test');
const here = new URL('./', import.meta.url).pathname;

const P = {
	home: 'M3 11l9-8 9 8M5 10v10h14V10', play: 'M8 5l11 7-11 7z', folder: 'M3 6h6l2 2h10v11H3z',
	clock: 'M12 7v5l3 2M12 3a9 9 0 100 18 9 9 0 000-18z', gear: 'M12 9a3 3 0 100 6 3 3 0 000-6zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2',
	ok: 'M5 12l5 5 9-10', warn: 'M12 4l9 16H3zM12 10v5M12 18v.01', off: 'M4 4l16 16M5 10a10 10 0 014-2M19 10a10 10 0 00-6-3M8 14a6 6 0 012-1M12 19v.01',
	pause: 'M9 5v14M15 5v14', plus: 'M12 5v14M5 12h14', disk: 'M4 6h16v12H4zM8 14h.01M12 14h5', key: 'M8 15a4 4 0 110-8 4 4 0 010 8zM12 11h9v4M17 11v3',
	hand: 'M8 12V6a1.5 1.5 0 013 0v5M11 11V4.5a1.5 1.5 0 013 0V11M14 11V6a1.5 1.5 0 013 0v8c0 4-2 7-6 7-3 0-4-1-7-6-1-2 1-3 3-1l1 1', back: 'M15 5l-7 7 7 7',
	down: 'M6 9l6 6 6-6',
	search: 'M11 4a7 7 0 100 14 7 7 0 000-14zM20 20l-4-4',
	chip: 'M7 7h10v10H7zM10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4'
};
const ic = (n, s = 16) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="${P[n]}"/></svg>`;
const dot = (c) => `<i class="dot ${c}"></i>`;
const btn = (t, kind = '') => `<span class="btn ${kind}">${t}</span>`;
const band = (kind, title, text, action = '') => `<div class="band ${kind}">${ic(kind === 'pauseb stale' ? 'clock' : kind === 'warnb' ? 'off' : kind === 'warnb warni' ? 'warn' : kind === 'okb' ? 'ok' : kind === 'pauseb' ? 'pause' : kind.endsWith('infob') ? 'key' : 'warn', 20)}<div><b>${title}</b><span>${text}</span></div>${action}</div>`;
const empty = (icon, title, text, action = '') => `<div class="empty">${ic(icon, 40)}<b>${title}</b><span>${text}</span>${action}</div>`;
const card = (inner, cls = '') => `<div class="card ${cls}">${inner}</div>`;
const row = (lead, title, sub, trail = '') => `<div class="row">${lead}<div class="grow"><b>${title}</b><span>${sub}</span></div>${trail}</div>`;
const sec = (t, more = '') => `<div class="sec"><b>${t}</b>${more}</div>`;
const head = (title, sub, action = '') => `<header><div><h1>${title}</h1><span>${sub}</span></div>${action}</header>`;
const check = (on) => `<span class="sw ${on ? 'on' : ''}"><i></i></span>`;
const field = (v, ph = false) => `<span class="field ${ph ? 'ph' : ''}">${v}</span>`;

const JOB = 'Kalender: Tagesansicht auf dem iPhone';
const label = (t, c) => `<div class="lab"><span>${t}</span>${c}</div>`;

// ---------- Menüleiste ----------
const menu = (c, title, sub, body, mid = ic('pause', 13) + ' Annahme anhalten', open = btn('In Todolino öffnen')) => `<div class="pop"><div class="ph1">${dot(c)}<div class="grow"><b>${title}</b><span>${sub}</span></div></div>${body}<div class="pfoot">${open}${mid ? btn(mid) : ''}<span class="grow"></span><span class="quit">Beenden</span></div></div>`;
const mini = (disk = ['gruen', '86 GB frei']) => `<div class="mini"><span>${dot('gruen')}Claude-Konten<b>3 nutzbar</b></span><span>${dot(disk[0])}Speicher<b>${disk[1]}</b></span><span>${dot('gruen')}Rechner<b>36 % Last</b></span></div>`;
const menus = {
	run: menu('gruen', 'Alles läuft', 'Geprüft um 04:31', mini() + sec('Läuft gerade') + row(dot('blau'), JOB, 'Todolino · seit 12 Minuten') + sec('Wartet auf dich') + row(dot('gelb'), 'Wochenbericht aus dem Board bauen', 'Eine Frage offen') + `<div>${btn('Antworten')}</div>`),
	off: menu('gelb', 'Offline', 'Letzter Stand 04:12', band('warnb', 'Keine Verbindung zu Todolino', 'Ich versuche es weiter.') + mini() + sec('Läuft gerade') + row(dot('blau'), JOB, 'arbeitet noch bis 04:42'), 'Jetzt verbinden'),
	err: menu('rot', 'Braucht dich', 'Geprüft um 04:31', band('errb', 'Nur noch 9 GB frei', 'Speicher fast voll. Geplante Aufträge warten.', btn('Speicher öffnen', 'prim')) + mini(['rot', '9 GB frei'])),
	warn: menu('gelb', 'Achtung', 'Geprüft um 04:31', band('warnb warni', 'Speicher wird knapp', 'Geplante Aufträge warten.', btn('Speicher öffnen')) + mini(['gelb', '38 GB frei'])),
	stale: menu('grau', 'Stand veraltet', 'Letzte Prüfung 03:47', band('pauseb stale', 'Seit 44 Minuten keine Prüfung', 'Die Werte unten sind alt.', btn('Jetzt prüfen', 'prim')) + mini()),
	empty: menu('grau', 'Noch nicht eingerichtet', 'Zwei Schritte, etwa 1 Minute', empty('play', 'Los geht’s', 'Mac koppeln, Ordner freigeben.', btn('In Todolino einrichten', 'prim')), '', ''),
	paused: menu('grau', 'Angehalten', 'Seit 04:33 keine neuen Aufträge', mini() + sec('Läuft noch zu Ende') + row(dot('blau'), JOB, 'Todolino · seit 14 Minuten'), 'Wieder annehmen')
};
const icons = [['gruen', 'ok', 'Alles läuft'], ['blau', 'play', 'Auftrag läuft'], ['grau', 'pause', 'Angehalten'], ['gelb', 'off', 'Offline'], ['gelb tri', '!', 'Achtung'], ['rot oct', 'hand', 'Braucht dich'], ['grau sq', '?', 'Stand veraltet']];
const symbols = `<div class="syms">${icons.map(([c, i, t]) => `<div><span class="menubar"><span class="slot"><span class="ms ${c}">${i === '?' || i === '!' ? i : ic(i, 13)}</span></span>04:31</span><b>${t}</b></div>`).join('')}</div>`;

// ---------- Dieser Mac: Seite „Dieser Mac“ in der Todolino-App ----------
const side = () => {
	const area = (c, i, n, sel = '') => `<div class="nav ${sel}"><span class="tl" style="background:${c}">${ic(i, 13)}</span><span>${n}</span></div>`;
	const proj = (c, n) => `<div class="nav"><span class="hash" style="color:${c}">#</span><span>${n}</span></div>`;
	return `<nav><div class="lights"><i></i><i></i><i></i></div><div class="app">Todolino</div><div class="add">+ Aufgabe erstellen</div>${area('#3f6fe0', 'home', 'Für dich')}${area('#3f9a55', 'ok', 'Aufgaben')}${area('#c4842f', 'folder', 'Projekte')}${area('#7d7f88', 'search', 'Suche')}${area('#a8392c', 'chip', 'Dieser Mac', 'sel')}<div class="sh">Meine Projekte</div>${proj('#3f9a55', 'Todolino')}${proj('#3f6fe0', 'Wetter')}${proj('#8a52c4', 'Dashboard')}<div class="foot"><span class="av">L</span><span>Lino</span></div></nav>`;
};
const win = (body) => `<div class="win">${side()}<main>${body}</main></div>`;
const chips = (disk = ['gruen', '86 GB frei']) => `<div class="chips"><span>${dot('gruen')}<b>3</b> Claude-Konten nutzbar</span><span>${dot(disk[0])}<b>${disk[1]}</b></span><span>${dot('gruen')}Rechner <b>36 % Last</b></span></div>`;
const tabs = (sel) => `<div class="seg">${['Aufträge', 'Ordner', 'Verlauf', 'Einstellungen'].map((t) => `<span class="${t === sel ? 'sel' : ''}">${t}</span>`).join('')}</div>`;
const pauseBtn = () => btn(ic('pause', 13) + ' Annahme anhalten');
const view = btn('Ansehen');
const waiting = (sub = 'Todolino · wartet auf deine Antwort', action = btn('Antworten')) => sec('Wartet auf dich') + card(row(dot('gelb'), 'Wochenbericht aus dem Board bauen', sub, action));
const done = sec('Fertig') + card(row(dot('gruen'), 'Etiketten neben dem Umschalter', 'Todolino · fertig 03:58 · 14 Minuten · Review angefragt', view) + row(dot('gruen'), 'Wetterwarnung als Mitteilung', 'Wetter · fertig 02:40 · 22 Minuten', view));
const windows = {
	run: win(head('Dieser Mac', 'Alles läuft · geprüft um 04:31', pauseBtn()) + chips() + tabs('Aufträge') + sec('Läuft') + card(row(dot('blau'), JOB, 'Todolino · seit 12 Minuten · „Tests laufen“', view)) + waiting() + done),
	off: win(head('Dieser Mac', 'Offline · letzter Stand 04:12', btn('Jetzt verbinden')) + band('warnb', 'Keine Verbindung zu Todolino', 'Der laufende Auftrag arbeitet bis 04:42 weiter. Kommt bis dahin keine Verbindung, hört er auf. Die Änderungen bleiben im Ordner.') + chips() + tabs('Aufträge') + sec('Läuft') + card(row(dot('blau'), JOB, 'Todolino · arbeitet noch bis 04:42', view)) + waiting('Todolino · Antworten geht erst wieder mit Verbindung', btn('Antworten', 'dis')) + done),
	err: win(head('Dieser Mac', 'Braucht dich · geprüft um 04:31', pauseBtn()) + band('errb', 'Speicher fast voll: nur noch 9 GB frei', 'Geplante Aufträge starten erst wieder ab 50 GB frei.', btn('Speicher öffnen', 'prim')) + chips(['rot', '9 GB frei']) + tabs('Aufträge') + sec('Wartet auf Speicher') + card(row(dot('grau'), 'Abhängigkeiten im Dashboard prüfen', 'Dashboard · geplant 04:15', view)) + done),
	empty: win(head('Dieser Mac', 'Noch nicht eingerichtet') + `<p class="intro">Zwei Schritte, dann arbeitet dieser Mac Aufträge aus deinen Projekten ab.</p>` + card(
		row('<i class="num">1</i>', 'Diesen Mac koppeln', 'Ein Klick. Du bist schon angemeldet, ein Code ist nicht nötig.', btn('Mac koppeln', 'prim')) +
		row('<i class="num">2</i>', 'Projektordner freigeben', 'Nur in freigegebenen Ordnern darf gearbeitet werden.', btn('Ordner wählen …', 'dis'))) + `<p class="note">Schritt 2 wird aktiv, sobald der Mac gekoppelt ist.</p>`)
};

// ---------- Ausschnitte aus „Dieser Mac“ (ohne Seitenleiste) ----------
const pane = (title, inner) => `<div class="cap">${title}</div><div class="pane">${inner}</div>`;
const sheet = (title, text, body, buttons) => `<div class="sheet"><b>${title}</b><span>${text}</span>${body}<div class="acts">${buttons}</div></div>`;
const cancel = btn('Auftrag abbrechen …', 'quiet');
const jobHead = (sub) => `<div class="back">${ic('back', 13)} Aufträge</div>` + head(JOB, sub);
const steps = (list) => card(list.map(([t, s]) => `<div class="row"><time>${t}</time><span class="grow">${s}</span></div>`).join(''));
const jobPages = [
	pane('„Ansehen“ · Auftrag läuft', jobHead('Todolino · seit 12 Minuten') + steps([['04:19', 'Gestartet'], ['04:22', 'Dateien geändert'], ['04:28', 'Tests laufen']]) + `<div>${cancel}</div>`),
	pane('„Ansehen“ · Fehler: unklar, ob er noch läuft', jobHead('Todolino · zuletzt gemeldet 02:11') + band('errb', 'Seit 02:11 keine Meldung', 'Läuft kein Agent mehr, kannst du abbrechen.') + `<div>${cancel}</div>`),
	pane('Rückfrage vor dem Abbrechen', sheet('Auftrag abbrechen?', 'Der Agent wird beendet. Was er schon geändert hat, bleibt im Ordner liegen.', '', btn('Zurück') + btn('Auftrag abbrechen', 'danger'))),
	pane('Bis der Mac bestätigt', `<div class="wait"><i class="spin"></i> Wird abgebrochen. Der Mac beendet gerade den Agenten.</div>`),
	pane('Danach', band('okb', 'Auftrag abgebrochen', 'Der Ordner nimmt wieder Aufträge an. Neu starten geht an der Karte.'))
];
const command = (v) => label('Prüfbefehl (freiwillig)', `<div class="cmdline">${v}</div>`);
const noCommand = command(`<span class="none">Keiner</span>${btn('Befehl hinzufügen …')}`);
const folderRow = (c, project, sub) => row(dot(c), project, sub, btn('Ändern …'));
const folders = card(folderRow('gruen', 'Todolino', '~/Development/Xcode/todo · mit Prüfbefehl') + folderRow('gruen', 'Wetter', '~/Development/Xcode/weather · ohne Prüfbefehl'));
const folderPages = [
	pane('Reiter „Ordner“', head('Ordner', 'Nur hier darf dein Mac arbeiten.', btn(ic('plus', 13) + ' Ordner hinzufügen …')) + folders),
	pane('Neuer Ordner, nach der Ordner-Auswahl von macOS', sheet('Ordner freigeben', '~/Development/Xcode/weather', label('Projekt', field('Wetter ' + ic('down', 12))) + noCommand, btn('Abbrechen') + btn('Ordner freigeben', 'prim'))),
	pane('Danach', band('okb', '„weather“ ist freigegeben', 'Dein Mac nimmt jetzt Aufträge für Wetter an.')),
	pane('„Ändern …“', sheet('Wetter', '~/Development/Xcode/weather', noCommand + `<div>${btn('Freigabe entfernen …', 'quiet')}</div>`, btn('Abbrechen') + btn('Sichern', 'prim'))),
	pane('Rückfrage vor dem Entfernen', sheet('Freigabe für „weather“ entfernen?', 'Für Wetter nimmt dein Mac dann keine Aufträge mehr an. Ordner und Dateien bleiben.', '', btn('Abbrechen') + btn('Freigabe entfernen', 'danger'))),
	pane('Noch kein Ordner (leer)', empty('folder', 'Noch kein Ordner', 'Gib den Ordner eines Projekts frei, dann kann dein Mac dort arbeiten.', btn('Ordner hinzufügen …', 'prim')))
];
const ev = (c, t, title, sub) => row(`<time>${t}</time>${dot(c)}`, title, sub);
const setting = (name, sub, control) => row('', name, sub, control);
const morePages = [
	pane('Reiter „Verlauf“', sec('Heute') + card(ev('blau', '04:19', 'Auftrag gestartet', JOB) + ev('gelb', '04:02', 'Frage an dich', 'Wochenbericht aus dem Board bauen') + ev('grau', '03:20', 'Claude-Konto gewechselt', 'Konto 5 war zu 87 % verbraucht, weiter mit Konto 1')) + sec('Gestern') + card(ev('gruen', '22:40', 'Auftrag fertig', 'Wetterwarnung als Mitteilung')) + `<div>${btn('Ältere Tage anzeigen')}</div>`),
	pane('Reiter „Einstellungen“', card(setting('Gekoppelt als „MacBook Pro“', 'Aufträge kommen auf diesen Mac.', btn('Entkoppeln …', 'quiet')) + setting('Geplante Karten starten', 'Auch nachts, nur mit Erlaubnis an der Karte.', check(false)) + setting('Speicher', 'Knapp unter 50 GB, fast voll unter 25 GB.', '<b>86 GB frei</b>') + setting('Kerne für Builds', 'Mehr ist schneller, aber lauter.', field('4 ' + ic('down', 12))) + setting('Beim Anmelden starten', 'Symbol in der Menüleiste.', check(true)))),
	pane('Nach „Mac koppeln“', card(row(`<i class="num ok">${ic('ok', 14)}</i>`, 'Diesen Mac koppeln', 'Gekoppelt als „MacBook Pro“') + row('<i class="num">2</i>', 'Projektordner freigeben', 'Nur dort darf gearbeitet werden.', btn('Ordner wählen …', 'prim')))),
	pane('Nach „Annahme anhalten“', head('Dieser Mac', 'Angehalten seit 04:33', btn('Wieder annehmen', 'prim')) + band('pauseb', 'Neue Aufträge werden nicht angenommen', 'Der laufende Auftrag arbeitet noch zu Ende.')),
	pane('Erstes Laden', `<div class="wait"><i class="spin"></i> Aufträge werden geladen</div>`),
	pane('Fehler: Die Menüleiste läuft nicht', band('errb', 'Die Menüleiste läuft nicht', 'Ohne sie nimmt dieser Mac keine Aufträge an.', btn('Öffnen', 'prim'))),
	pane('Ohne Recht, Agenten zu starten', band('pauseb infob', 'Nur ansehen', 'Abbrechen, koppeln und Ordner freigeben darf nur, wer Agenten starten darf.'))
];

// ---------- Anhang: seltene Fälle ----------
const offband = (text) => band('warnb', 'Keine Verbindung zu Todolino', text);
const list = (action) => card(row(dot('gruen'), 'Todolino', '~/Development/Xcode/todo · mit Prüfbefehl', action) + row(dot('gruen'), 'Wetter', '~/Development/Xcode/weather · ohne Prüfbefehl', action));
const paired = (unpair) => setting('Gekoppelt als „MacBook Pro“', 'Aufträge kommen auf diesen Mac.', unpair);
const local = card(setting('Kerne für Builds', 'Mehr ist schneller, aber lauter.', field('4 ' + ic('down', 12))) + setting('Beim Anmelden starten', 'Symbol in der Menüleiste.', check(true)));
const stepOne = (action) => card(row('<i class="num">1</i>', 'Diesen Mac koppeln', 'Ein Klick, ohne Code.', action));
const openPages = [
	pane('„In Todolino öffnen“ · App nicht installiert (Meldung der Menüleiste)', sheet('Todolino fehlt auf diesem Mac', '„Dieser Mac“ ist eine Seite in der Todolino-App. Installiere sie und klicke noch einmal.', '', btn('OK', 'prim'))),
	pane('In Todolino · nicht angemeldet', empty('key', 'Du bist nicht angemeldet', 'Nach dem Anmelden öffnet sich „Dieser Mac“.', btn('Anmelden', 'prim'))),
	pane('Koppeln klappt nicht', band('errb', 'Koppeln hat nicht geklappt', 'Die Menüleiste hat nicht geantwortet. Der Mac ist nicht gekoppelt.') + stepOne(btn('Noch einmal koppeln', 'prim'))),
	pane('Koppeln · offline', offband('Koppeln geht erst wieder mit Verbindung.') + stepOne(btn('Mac koppeln', 'dis')))
];
const folderCases = [
	pane('Ordner · offline', offband('Freigaben ändern geht erst wieder mit Verbindung.') + head('Ordner', 'Letzter Stand 04:12', btn(ic('plus', 13) + ' Ordner hinzufügen …', 'dis')) + list(btn('Ändern …', 'dis'))),
	pane('Ordner · Fehler: kein Zugriff', band('errb', 'Kein Zugriff auf „weather“', 'Der Ordner wurde verschoben oder gesperrt. Für Wetter startet nichts.', btn('Neu wählen …', 'prim')) + card(row(dot('rot'), 'Wetter', '~/Development/Xcode/weather · kein Zugriff', btn('Ändern …')))),
	pane('Freigeben klappt nicht', sheet('Ordner freigeben', '~/Development/Xcode/weather', label('Projekt', field('Wetter ' + ic('down', 12))) + `<span class="errt">Nicht freigegeben: Todolino hat nicht geantwortet. Deine Auswahl bleibt stehen.</span>`, btn('Abbrechen') + btn('Noch einmal', 'prim')))
];
const historyPages = [
	pane('Verlauf · leer', empty('clock', 'Noch nichts passiert', 'Hier stehen Starts, Fragen und fertige Aufträge.')),
	pane('Verlauf · offline', offband('Du siehst den Stand von 04:12.') + sec('Heute') + card(ev('blau', '04:05', 'Auftrag gestartet', JOB))),
	pane('Verlauf · Fehler', band('errb', 'Verlauf lässt sich nicht laden', 'Die Menüleiste hat nicht geantwortet. Aufträge laufen weiter.', btn('Noch einmal', 'prim'))),
	pane('Aufträge · Achtung: Speicher wird knapp', band('warnb warni', 'Speicher wird knapp: 38 GB frei', 'Geplante Aufträge starten erst wieder ab 50 GB frei.', btn('Speicher öffnen')))
];
const settingPages = [
	pane('Einstellungen · offline', offband('Entkoppeln geht erst wieder mit Verbindung.') + card(paired(btn('Entkoppeln …', 'dis'))) + local),
	pane('Einstellungen · Fehler: Anmeldung abgelaufen', band('errb', 'Deine Anmeldung ist abgelaufen', 'Ändern geht erst nach dem Anmelden.', btn('Anmelden', 'prim')) + card(paired(btn('Entkoppeln …', 'dis')))),
	pane('Fehler: nicht mehr gekoppelt', band('errb', 'Dieser Mac ist nicht mehr gekoppelt', 'Er wurde in Todolino entfernt und bekommt keine Aufträge.', btn('Neu koppeln', 'prim'))),
	pane('Rückfrage vor „Entkoppeln …“', sheet('Diesen Mac entkoppeln?', 'Er bekommt keine Aufträge mehr. Ein laufender Agent wird dabei nicht beendet: Brich ihn vorher ab. Ordner und Dateien bleiben.', '', btn('Abbrechen') + btn('Entkoppeln', 'danger'))),
	pane('Rückfrage beim Einschalten', sheet('Geplante Karten wirklich starten?', 'Dein Mac beginnt dann auch nachts von selbst, aber nur bei Karten mit Erlaubnis.', '', btn('Abbrechen') + btn('Einschalten', 'prim')))
];

// ---------- Seiten ----------
const md = readFileSync(here + 'konzept.md', 'utf8');
const inline = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/\*\*(.+?)\*\*/g, '<b>$1</b>');
const block = (text) => {
	const lines = text.split('\n');
	if (lines[0].startsWith('|')) {
		const cells = (l) => l.slice(1, -1).split('|').map((c) => inline(c.trim()));
		return `<table><tr>${cells(lines[0]).map((c) => `<th>${c}</th>`).join('')}</tr>${lines.slice(2).map((l) => `<tr>${cells(l).map((c) => `<td>${c}</td>`).join('')}</tr>`).join('')}</table>`;
	}
	if (lines[0].startsWith('- ')) return `<ul>${lines.map((l) => `<li>${inline(l.slice(2))}</li>`).join('')}</ul>`;
	return `<p>${inline(lines.join(' '))}</p>`;
};
const part = (name) => `<h3>${name}</h3>` + md.split(`\n## ${name}\n`)[1].split('\n## ')[0].trim().split('\n\n').map(block).join('');
const page = (title, look, body) => `<section class="page"><h2>${title}</h2><p class="look">${look}</p>${body}</section>`;
const theme = (t, inner) => `<div class="th-${t} stage"><small>${t === 'light' ? 'Hell' : 'Dunkel'}</small>${inner}</div>`;
const both = (inner) => theme('light', inner) + theme('dark', inner);
const pair = (inner) => `<div class="side">${both(inner)}</div>`;
const grid = (...m) => `<div class="grid">${m.join('')}</div>`;

const pages = [
	page('Todolino Wächter: Menüleiste und „Dieser Mac“', 'Konzept Fassung 3.1 · Karte CE056BDA · noch nichts gebaut', `<div class="doc">${['Was du siehst', 'Seiten', 'Wo „Dieser Mac“ wohnt', 'Heute und was fehlt', 'Seit Fassung 2 behoben', 'Deine Antwort'].map(part).join('')}</div>`),
	page('Menüleiste · Symbol und Menü', 'Hier prüfen: Reicht ein Blick und ein Klick, um zu wissen, ob alles läuft?', pair(symbols) + pair(menus.run)),
	page('Menüleiste · offline, Achtung, Braucht dich, leer', 'Hier prüfen: Ist in jedem Fall klar, was los ist und was du tun kannst? Gelb heißt knapp, Rot heißt: Du musst handeln.', both(grid(menus.off, menus.warn, menus.err, menus.empty))),
	page('Dieser Mac · läuft', 'Hier prüfen: Die Seite in der Todolino-App. Siehst du in 3 Sekunden, was läuft und was auf dich wartet?', both(windows.run)),
	page('Dieser Mac · offline', 'Hier prüfen: Ist klar, was ohne Netz weiterläuft?', both(windows.off)),
	page('Dieser Mac · Fehler („Braucht dich“)', 'Hier prüfen: Eine Ursache, ein Knopf.', both(windows.err)),
	page('Dieser Mac · leer (erster Start)', 'Hier prüfen: Reichen diese zwei Schritte?', both(windows.empty)),
	page('Dieser Mac · Auftrag ansehen und abbrechen', 'Hier prüfen: Abbrechen gibt es nur hier. Rot ist nur, was etwas beendet oder entfernt.', pair(jobPages.join(''))),
	page('Dieser Mac · Ordner', 'Hier prüfen: Projekt wählen und fertig, nichts abtippen.', pair(folderPages.join(''))),
	page('Dieser Mac · Verlauf, Einstellungen, Sonderfälle', 'Hier prüfen: Fehlt dir im Verlauf oder in den Einstellungen etwas?', pair(morePages.join('')))
];
const extra = [
	page('Anhang 1 · Menüleiste und Öffnen', 'Seltene Fälle. Hier prüfen: Geht es von jeder Meldung aus weiter?', both(grid(menus.stale, menus.paused)) + pair(openPages.slice(0, 2).join(''))),
	page('Anhang 2 · Koppeln und Ordner', 'Seltene Fälle. Hier prüfen: Bleibt dein Stand stehen, wenn etwas nicht klappt?', pair(openPages.slice(2).join('') + folderCases.join(''))),
	page('Anhang 3 · Verlauf und Speicher', 'Seltene Fälle. Hier prüfen: Ist klar, wie alt der Stand ist und was weiterläuft?', pair(historyPages.join(''))),
	page('Anhang 4 · Einstellungen und Rückfragen', 'Seltene Fälle. Hier prüfen: Ist vor jedem Klick klar, was passiert?', pair(settingPages.join('')))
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
.gruen{background:#1f8a3b}.gelb{background:#b27a00}.rot{background:#e5372d}.blau{background:#1485ff}.grau{background:#85858a}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:2px 12px}
.row{display:flex;align-items:center;gap:11px;padding:8px 0}.row+.row{border-top:1px solid var(--line)}
.row .grow{flex:1;min-width:0}.row b{display:block;font-weight:600}.row span{color:var(--mut);display:block;font-size:12px}.grow{flex:1}
time{font-variant-numeric:tabular-nums;color:var(--mut);width:36px}
.btn{display:inline-flex!important;gap:5px;align-items:center;white-space:nowrap;padding:4px 11px;border-radius:6px;background:var(--btn);border:1px solid var(--line);color:var(--ink)!important;font-size:12px;font-weight:500}
.btn.prim{background:var(--acc);border-color:var(--acc);color:#fff!important}.btn.dis{opacity:.4}.btn.quiet{color:var(--redink)!important}.btn.danger{background:#c9251c;border-color:#c9251c;color:#fff!important}
.spin{width:12px;height:12px;border:2px solid var(--line);border-top-color:var(--ink);border-radius:50%;display:inline-block}.spin.big{width:32px;height:32px;border-width:3px}
.row strong.errt{font-weight:700}
.band{display:flex;gap:11px;align-items:center;border-radius:10px;padding:10px 12px}.band div{flex:1}.band b{display:block}.band span{font-size:12px}.band svg{flex:none}
.stale{background:var(--side)}.pauseb{background:var(--side);color:var(--ink);border:1px solid var(--line)}.errb{background:var(--redbg);color:var(--redink)}.warnb{background:var(--ylbg);color:var(--ylink)}.warni .btn{flex:none}.okb{background:var(--okbg);color:var(--okink)}
.sec{display:flex;font-size:12px;color:var(--mut);padding:2px 2px 0;margin-bottom:-4px}
.empty{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;text-align:center;color:var(--mut);padding:10px 40px}.empty b{color:var(--ink);font-size:16px}.empty span:not(.btn){max-width:380px}
.num{width:24px;height:24px;border-radius:50%;border:1.5px solid var(--mut);display:grid;place-items:center;font-weight:700;flex:none}
.note{font-size:12px;color:var(--mut)}
.seg{display:flex;background:var(--side);border-radius:7px;padding:2px;align-self:flex-start}.seg span{padding:3px 12px;border-radius:5px}.seg .sel{background:var(--card);font-weight:600}.seg.dis{opacity:.4}
.sw{width:36px;height:21px;border-radius:11px;background:var(--line);display:block!important;position:relative;flex:none}.sw i{position:absolute;top:2px;left:2px;width:17px;height:17px;border-radius:50%;background:#fff;box-shadow:0 1px 2px #0006}.sw.on{background:#2fb552}.sw.on i{left:17px}
.field{display:inline-block!important;min-width:150px;padding:4px 10px;border-radius:6px;border:1px solid var(--line);background:var(--card);color:var(--ink)!important;font-size:12px}.field.ph{color:var(--mut)!important}
.pop{width:364px;background:var(--bg);border:1px solid var(--line);border-radius:12px;box-shadow:0 10px 30px #0004;padding:12px;display:flex;flex-direction:column;gap:9px}
.ph1{display:flex;gap:10px;align-items:center}.ph1 b{display:block;font-size:15px}.ph1 span{font-size:12px;color:var(--mut)}
.mini{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:4px 10px}.mini>span{display:flex;gap:8px;align-items:center;padding:4px 0}.mini b{margin-left:auto}
.pfoot .btn{padding:4px 8px}.pfoot{display:flex;gap:5px;align-items:center;border-top:1px solid var(--line);padding-top:9px}.quit{font-size:12px;color:var(--mut)}
.sheet{width:360px;background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px;display:flex;flex-direction:column;gap:10px;box-shadow:0 10px 30px #0004}.sheet>b{font-size:15px}.acts{display:flex;gap:8px;justify-content:flex-end}.errt{color:var(--redink);font-size:12px}
.syms{width:880px;background:var(--card);border-radius:12px;padding:8px 24px;font-size:17px}.syms>div{display:flex;gap:20px;align-items:center;padding:11px 0}.syms>div+div{border-top:1px solid var(--line)}
.menubar{background:var(--side);border-radius:6px;padding:5px 14px;display:flex;gap:12px;align-items:center;font-size:14px}
.ms{width:21px;height:21px;border-radius:50%;display:grid;place-items:center;color:#fff;font-weight:800;font-size:13px}.ms.gelb{color:#1d1d1f}.ms.gruen{background:#1b7a34}.ms.blau{background:#0060d0}.ms.rot{background:#c9251c}.ms.grau{background:#66666b}
.ms.tri{width:25px;border-radius:0;clip-path:polygon(50% 0,100% 100%,0 100%);padding-top:6px;font-size:12px}.ms.oct{width:23px;height:23px;border-radius:0;clip-path:polygon(30% 0,70% 0,100% 30%,100% 70%,70% 100%,30% 100%,0 70%,0 30%)}.ms.sq{border-radius:3px}.form{margin-left:auto;font-size:14px;color:var(--mut)}
.back{display:flex;gap:4px;align-items:center;color:var(--mut);font-size:12px;margin-bottom:-6px}
.num.ok{background:#1b7a34;border-color:#1b7a34;color:#fff}.warnt{color:var(--ylink);font-weight:700}.lab{display:flex;flex-direction:column;gap:3px;font-size:12px}.wait{display:flex;gap:8px;align-items:center}
:root{--brand:#a8392c}
.page{gap:10px}
.doc{font-size:16px;display:flex;flex-direction:column;gap:9px}.doc h3{font-size:19px;margin-top:8px}.doc ul{padding-left:20px;display:flex;flex-direction:column;gap:5px}
table{border-collapse:collapse;width:100%;font-size:14px}th,td{border:1px solid #ccc;padding:6px 9px;text-align:left;vertical-align:top}th{background:#efeff2}td:first-child{font-weight:600}
.win{width:900px;height:640px}
nav{width:204px;gap:1px}.nav{padding:4px 8px}.app{font-weight:700;font-size:15px;padding:0 8px 8px}.add{color:var(--brand);font-weight:600;padding:0 8px 8px}.th-dark .add{color:#ff8a7a}
.tl{width:21px;height:21px;border-radius:6px;display:grid;place-items:center;color:#fff;flex:none!important}.hash{width:21px;text-align:center;font-weight:700;flex:none!important}
.sh{font-size:11px;color:var(--mut);font-weight:700;padding:12px 8px 3px}.av{width:22px;height:22px;border-radius:50%;background:#a8392c;color:#fff;display:grid;place-items:center;font-weight:700}
main{gap:9px}
.chips{display:flex;gap:8px}.chips>span{flex:1;display:flex;gap:6px;align-items:center;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:6px 10px;font-size:12px}
.intro{font-size:14px}
.cap{align-self:flex-start;font-size:12px;font-weight:700;margin-top:6px}
.pane{width:410px;background:var(--bg);border:1px solid var(--line);border-radius:10px;padding:10px 12px;display:flex;flex-direction:column;gap:8px;align-items:stretch}
.pane h1{font-size:16px}.pane .sheet{width:100%;box-shadow:none}.pane .empty{padding:4px 20px;gap:5px}.pane .row{padding:6px 0}
.cmdline{display:flex;gap:10px;align-items:center}.none{font-size:13px}
.grid{display:grid;grid-template-columns:364px 364px;gap:10px 30px;align-items:start}.grid .pop{gap:6px;padding:10px 12px}.grid .mini>span{padding:2px 0}.grid .row{padding:5px 0}.grid .empty{padding:0 20px;gap:5px}
.syms{width:100%;font-size:13px;padding:4px 14px}.syms>div{padding:6px 0;gap:14px}.slot{width:26px;display:grid;place-items:center}
`;

const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 1000, height: 1546 } });
const cut = [];
for (const [name, list] of [['Todolino-Waechter-Konzept-v3.1.pdf', pages], ['Todolino-Waechter-Konzept-v3.1-Anhang.pdf', extra]]) {
	await p.setContent(`<!doctype html><meta charset="utf-8"><style>${css}</style>${list.join('')}`);
	await p.emulateMedia({ media: 'print' });
	// Nichts darf abgeschnitten sein: weder auf der Seite noch im Ausschnitt.
	cut.push(...await p.evaluate(() => [...document.querySelectorAll('.page, .win, main, nav, .pane, .pop, .pfoot, .sheet')].flatMap((e) => e.scrollHeight > e.clientHeight + 1 || e.scrollWidth > e.clientWidth + 1 ? [`${e.closest('.page').querySelector('h2').textContent} <${e.className || e.tagName}> ${e.scrollWidth}x${e.scrollHeight} > ${e.clientWidth}x${e.clientHeight}`] : [])));
	await p.pdf({ path: here + name, preferCSSPageSize: true, printBackground: true });
	console.log(`${name}: ${list.length} Seiten`);
}
await b.close();
if (cut.length) { console.error('Abgeschnitten:\n' + cut.join('\n')); process.exit(1); }
