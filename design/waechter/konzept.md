# Todolino Wächter fertigstellen – Konzept

Karte CE056BDA (Lino 07.12.), Stand 08.12.2026. Nur Konzept, kein Bau. Mockups: `Todolino-Waechter-Konzept-v1.pdf` (erzeugt von `mockups.mjs`, die Tabellen unten sind seine Quelle).

## Vorschlag

- **Eine App.** Die vorhandene Menüleisten-App „Todolino Wächter“ bekommt den Runner dazu. Keine zweite App, nichts davon in der Todolino-Mac-App.
- **Kurzes Menü, ein Fenster.** Das Menü zeigt nur: geht alles, was läuft, was braucht dich. Alles andere steht im Fenster: Übersicht, Aufträge, Projekte, Verlauf, Einstellungen.
- **Die App zeigt und bedient, sie rechnet nicht.** Ampeln bleiben in `waechter.py`, Aufträge bleiben beim Programm `todo-runner`.

## Frage an Lino

Soll der Runner (arbeitet Aufträge aus Todolino auf deinem Mac ab) in die Wächter-App? Empfehlung: ja. Alternative: in die Todolino-Mac-App; die ist abgeschottet (TestFlight) und dürfte Ordner und Programme nur mit großem Umbau steuern. Bilder: „Aufträge“ und „Projekte“, Seiten 13 bis 20.

## Bestand und Lücken

Gelesen: `todolino-waechter` main f898414 (installiert in /Applications, Build vom 03.12.), Zweig `k2/geplante-starts` a4f4f8b (PR 1, offen), `TodoRunner` in diesem Repo.

| Bereich | Kann heute | Fehlt zu „fertig“ | Paket |
|---|---|---|---|
| Leistensymbol | Ampel grün/gelb/rot, „?“ bei alten Daten, setzt sich nach Bildschirmwechsel neu ein | Eigene Zeichen für offline und angehalten; Auftrag läuft ist nicht erkennbar | 1 |
| Menü | Kontingent, Codex, Platte, Jetzt prüfen, Watt-Grenze, Builds, Anmeldung, letzte 5 Ereignisse und Kontowechsel | Rund 740 Punkte hoch mit Scrollen; Status, Einstellungen und Protokoll gemischt | 1 |
| Übersichtsfenster | Drei Reiter: Ereignisse, Ressourcen, Einstellungen | Kein Gesamtbild; Ressourcen sind Rohwerte („läuft: ja · CPU: 2“); Ereignisarten heißen wie im Code | 1 |
| Rechner und Builds | P-Kerne wählbar, E- und P-Platz, Netz, Arbeitsspeicher, Container als Rohwerte | Der Rechner führt heute bis zu 6 Build-Plätze, die App zeigt 2 | 1 |
| Fehler und offline | Meldung bei fehlender oder alter `status.json`; „getrennt“ bei Todolino | Kein Offline-Zustand mit letztem Stand; Fehler ohne Knopf zum Beheben | 1 |
| Codex und Kontowechsel | Codex-Verbrauch und letzte 5 Wechsel im Menü | Ziehen um: Codex in die Übersicht, Wechsel in den Verlauf | 1 |
| Geplante Starts | Fertig auf PR 1 (Trockenlauf als Standard), nicht in main und nicht installiert | PR prüfen und mergen; Scharfschalten erst mit Linos Okay und Testkarte | 0 |
| Runner: Aufträge | Nur Terminal: `status`, `logs`, `release`; läuft als launchd-Job `de.todo.runner` | Liste laufender, wartender, unklarer und fertiger Aufträge; Freigeben per Knopf (das Programm prüft schon, ob der Agent noch läuft); Anhalten (gibt es auch im Programm noch nicht) | 2 |
| Runner: Projektordner | Nur Terminal: `approve`, `bindings`, `validation`, `budget` | Ordner wählen, Zuordnung zum Projekt sehen, Prüfbefehl ansehen | 3 |
| Runner: Einrichtung | Nur Terminal: `pair`, `doctor`, `launchd-plist` (installiert nichts) | Einrichtung in drei Schritten, Selbsttest in Alltagssprache, Autostart | 3 |
| Runner: Daten für die App | `status --json` liefert nur die Läufe | `status`, `doctor` und `bindings` vollständig als JSON (Änderung in diesem Repo) | 2 |
| Anmeldung | Todolino-Anmeldung mit Schlüsselbund | Knopf „Anmelden“ bleibt auch angemeldet aktiv; Serveradresse versteckt im dritten Reiter | 1 |
| Mitteilungen | Bei Ampelwechsel und Kontowechsel | Kommen doppelt (App und `waechter.py`) | 4 |
| Takt | App kann den Takt selbst fahren, launchd hat Vorrang | Alte launchd-Jobs sind noch geladen; Abschalten braucht Linos Okay | 4 |
| Auslieferung | Mit Entwickler-Zertifikat signiert, von Hand nach /Applications kopiert | Developer ID und Notarisierung (Zertifikat fehlt), keine CI, kein Update-Weg | 4 |

## Bau in Paketen

| Paket | Inhalt | Fertig, wenn |
|---|---|---|
| 0 | PR 1 (geplante Starts) prüfen und mergen | main enthält den Trockenlauf, Tests grün |
| 1 | Neues Menü und Fenster mit Übersicht, Verlauf, Einstellungen; alle vier Zustände | Bilder aus der echten App hell und dunkel; E2E gegen Beispiel-`runtime/` |
| 2 | `todo-runner` JSON-Ausgaben und Anhalten; Ansicht Aufträge | E2E: App gegen echten Runner und Testserver, Freigeben eines unklaren Laufs |
| 3 | Einrichtung und Projektordner | E2E: leerer Mac-Zustand bis zum ersten Auftrag |
| 4 | Doppelte Mitteilungen, launchd, Signatur, CI | Installierte, notarisierte App; ein Takt, eine Mitteilung |

## Zustände

| Zustand | Regel in jeder Ansicht |
|---|---|
| Läuft | Grüner Punkt, Stand mit Uhrzeit, eine Hauptaktion |
| Offline | Gelbes Band oben, letzter Stand bleibt sichtbar und trägt seine Uhrzeit; Knöpfe, die den Server brauchen, sind aus und sagen warum |
| Fehler | Rotes Band mit Ursache in einem Satz und genau einem Knopf, der weiterhilft |
| Leer | Kein leeres Fenster: ein Satz, was hier erscheint, und der nächste Schritt |
