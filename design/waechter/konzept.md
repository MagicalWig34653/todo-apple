# Todolino Wächter fertigstellen – Konzept

Karte CE056BDA (Lino 07.12.), Stand 08.12.2026, Fassung 2. Nur Konzept, kein Bau. Mockups: `Todolino-Waechter-Konzept-v2.pdf` (erzeugt von `mockups.mjs`, die Tabellen unten sind seine Quelle).

## Vorschlag

- **Eine App.** Die vorhandene Menüleisten-App „Todolino Wächter“ bekommt den Runner dazu. Keine zweite App, nichts davon in der Todolino-Mac-App.
- **Kurzes Menü, ein Fenster.** Das Menü zeigt nur: geht alles, was läuft, was braucht dich. Alles andere steht im Fenster: Übersicht, Aufträge, Projekte, Verlauf, Einstellungen.
- **Die App zeigt und bedient, sie rechnet nicht.** Ampeln bleiben in `waechter.py`, Aufträge bleiben beim Programm `todo-runner`.

## Frage an Lino

Welchen Entwurf soll ich bauen? Empfehlung: Entwurf 1.

## Drei Entwürfe

| Entwurf | Dafür | Dagegen |
|---|---|---|
| 1 (Empfehlung): Wächter-App mit Fenster und Seitenleiste | Alles zum Mac an einem Ort; Platz für Auftrag, Ordner, Verlauf | Mehr zu bauen als Entwurf 2 |
| 2: Wächter-App als schmales Fenster | Alles Dringende auf einer Seite, nimmt wenig Platz weg | Auftrag, Ordner und Einstellungen werden eng |
| 3: Aufträge in die Todolino-Mac-App („Dieser Mac“) | Aufträge neben den Aufgaben | Zwei Orte für den Mac; die Todolino-App ist abgeschottet (TestFlight) und dürfte Ordner und Programme nur mit großem Umbau steuern |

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
| Geplante Starts | Fertig auf PR 1 (Trockenlauf als Standard), nicht in main und nicht installiert | PR prüfen und mergen; Scharfschalten erst mit deinem Okay und Testkarte | 0 |
| Runner: Aufträge | Nur Terminal: `status`, `logs`, `release`; läuft als launchd-Job `de.todo.runner` | Liste laufender, wartender, unklarer und fertiger Aufträge; unklaren Auftrag per Knopf abbrechen (das Programm prüft schon, ob der Agent noch läuft); Anhalten (gibt es auch im Programm noch nicht) | 2 |
| Runner: Projektordner | Nur Terminal: `approve`, `bindings`, `validation`, `budget` | Ordner wählen, Zuordnung zum Projekt sehen, Prüfbefehl ansehen | 3 |
| Runner: Einrichtung | Nur Terminal: `pair`, `doctor`, `launchd-plist` (installiert nichts) | Einrichtung in drei Schritten, Selbsttest in Alltagssprache, Autostart | 3 |
| Runner: Zuordnung und Entfernen | Projekt und Ordner verbinden geht nur angemeldet in Todolino; eine Freigabe lässt sich nicht per Befehl entfernen | App zeigt die wartenden Projekte oder die Ordner-Kennung zum Eintragen; neuer Befehl „Freigabe entfernen“ | 3 |
| Runner: ein Auftrag im Detail | Nur Protokolldatei | Schritte mit Uhrzeit und Ergebnis je Auftrag als JSON | 2 |
| Runner: Daten für die App | `status --json` liefert nur die Läufe | `status`, `doctor` und `bindings` vollständig als JSON (Änderung in diesem Repo) | 2 |
| Ältere Ereignisse | Liest die letzten 512 KB des Protokolls | Nach Tagen gruppiert, ältere nachladen; kaputtes Protokoll neu beginnen (alte Datei als Kopie) | 1 |
| Anmeldung | Todolino-Anmeldung mit Schlüsselbund | Knopf „Anmelden“ bleibt auch angemeldet aktiv; Serveradresse versteckt im dritten Reiter | 1 |
| Mitteilungen | Bei Ampelwechsel und Kontowechsel | Kommen doppelt (App und `waechter.py`) | 4 |
| Takt | App kann den Takt selbst fahren, launchd hat Vorrang | Alte launchd-Jobs sind noch geladen; Abschalten braucht dein Okay | 4 |
| Auslieferung | Mit Entwickler-Zertifikat signiert, von Hand nach /Applications kopiert | Developer ID und Notarisierung (Zertifikat fehlt), keine CI, kein Update-Weg | 4 |

## Bau in Paketen

| Paket | Inhalt | Fertig, wenn |
|---|---|---|
| 0 | PR 1 (geplante Starts) prüfen und mergen | main enthält den Trockenlauf, Tests grün |
| 1 | Neues Menü und Fenster mit Übersicht, Verlauf, Einstellungen; alle vier Zustände | Bilder aus der echten App hell und dunkel; E2E gegen Beispiel-`runtime/` |
| 2 | `todo-runner` JSON-Ausgaben und Anhalten; Ansicht Aufträge | E2E: App gegen echten Runner und Testserver, Abbrechen eines unklaren Auftrags |
| 3 | Einrichtung und Projektordner, neuer Befehl „Freigabe entfernen“ | E2E: leerer Mac-Zustand bis zum ersten Auftrag |
| 4 | Doppelte Mitteilungen, launchd, Signatur, CI | Installierte, notarisierte App; ein Takt, eine Mitteilung |

## Neu in Fassung 2

| Befund der Abnahme | Was sich geändert hat | Seiten |
|---|---|---|
| 1 Auftrag ansehen fehlte | „Ein Auftrag“: läuft, offline, unklar, ohne Schritte, fertig, abgebrochen; der Knopf heißt überall „Ansehen“ | 34–39 |
| 2 Einrichtung lückenhaft | Verbinden, Schritt 2 und 3, Ordner zuordnen, warten auf Todolino, Ändern, Freigabe entfernen | 20–24, 27–29, 50–52, 62 |
| 3 Zwei Symbole nur in der Farbe verschieden | Jedes Menüleisten-Zeichen hat eine eigene Form, dunklere Farben | 10 |
| 4 „Angehalten“ mit Offline-Zeichen | Eigenes Pausezeichen in Grau | 15, 43 |
| 5 Nur ein Entwurf | Entwurf 2 und 3 als Bilder, Vergleich auf Seite 1 | 1, 5–9 |
| 6 „Freigeben“ doppelt belegt | „Freigeben“ meint nur noch Ordner; beim Auftrag „Auftrag abbrechen“, Folge steht schon im Hinweis | 32, 36, 40–42 |
| 7 Verschiedene Namen in Menü und Fenster | „Speicher öffnen“, „Annahme anhalten“, „In Todolino antworten“ überall gleich | 11–19 |
| 8 Falscher Status | „Lade …“, „Noch kein Ordner“, „Bereit“; beim Prüfen bleibt alles stehen | 44, 45, 49 |
| 9 Rohwerte bei Konten | „3 nutzbar von 7“, Wechsel in einem Satz | 11, 16–19, 54 |
| 10 Verlauf nur heute | Heute, Gestern, „Ältere Tage anzeigen“ | 54, 55, 58 |
| Kleinigkeiten | Kaputtes Protokoll macht nicht mehr alles rot; Bild vom heutigen Menü; doppeltes „Lade“ entfernt | 5, 45, 56 |

**Neue Seiten:** 2, 5–9, 15, 20–24, 27–29, 34–39, 50–52, 58. **Geändert:** 1, 3, 4, 10–14, 16–19, 30–33, 40–49, 53–57, 59–62. **Gleich geblieben:** 25, 26, 63, 64.

## Zustände

| Zustand | Regel in jeder Ansicht |
|---|---|
| Läuft | Grüner Punkt, Stand mit Uhrzeit, eine Hauptaktion |
| Offline | Gelbes Band oben, letzter Stand bleibt sichtbar und trägt seine Uhrzeit; Knöpfe, die den Server brauchen, sind aus und sagen warum |
| Fehler | Rotes Band mit Ursache in einem Satz und genau einem Knopf, der weiterhilft |
| Leer | Kein leeres Fenster: ein Satz, was hier erscheint, und der nächste Schritt |
