# Todolino Wächter: Menüleiste und Fenster

Karte CE056BDA, Stand 08.12.2026, Fassung 3. Nur Konzept, kein Bau. PDF: `Todolino-Waechter-Konzept-v3.pdf` (erzeugt von `mockups.mjs`, Seite 1 kommt aus diesem Text; Prüfung `./pruefen.sh`).

Lino 08.12. zur Fassung 2: „Varianten irgendwie verwirrend. Nicht klar was welcher Entwurf ist. Entwurf 1 als Menüleisten App ist gut. Als volle App finde ich die breite Entwurf 3 Variante gut“. Daraus: **Menüleiste** = Symbol und Menü der Wächter-App (Fassung 2, S. 10–15). **Fenster** = die breite Seite „Dieser Mac“ in der Todolino-Mac-App (Fassung 2, S. 8–9).

## Was du siehst

**Menüleiste:** Oben am Bildschirm sitzt ein Symbol, und ein Klick darauf zeigt dir, ob alles läuft, was gerade passiert und was auf dich wartet.

**Fenster:** Die neue Seite „Dieser Mac“ in der Todolino-App, breit mit Seitenleiste, auf der du Aufträge, Ordner, Verlauf und Einstellungen siehst und steuerst.

Beides steht hier hell und dunkel, in den Fällen läuft, offline, Fehler und leer.

## Seiten

| Seite | Was |
|---|---|
| 2–3 | Menüleiste: Symbol, Menü, alle Fälle |
| 4–7 | Fenster: läuft, offline, Fehler, leer |
| 8 | Fenster: Auftrag ansehen und abbrechen |
| 9 | Fenster: Ordner |
| 10 | Fenster: Verlauf, Einstellungen, Sonderfälle |

## Seit Fassung 2 behoben

| Punkt | Jetzt | Seite |
|---|---|---|
| Lange Ordner-Kennung zum Abtippen | Weg: Du wählst das Projekt, die App verbindet selbst | 9 |
| Grauer Beispieltext sah aus wie eingetragen | Da steht „Keiner“ und ein Knopf zum Hinzufügen | 9 |
| Abbrechen an zwei Stellen | Nur noch in „Ansehen“ beim Auftrag | 8 |

## So baue ich

- Erst die Verbindung zwischen Menüleiste und Todolino-App ausprobieren, sie ist der unsichere Teil.
- Dann Symbol und Menü, danach das Fenster mit Aufträgen.
- Zuletzt Ordner, Einrichtung und Einstellungen.

## Deine Antwort

Passt das so? Ein „Ja“ reicht, dann baue ich. Wenn das Fenster eine eigene App sein soll statt einer Seite in Todolino, sag Bescheid.

## Wer macht was

- **Menüleiste (App „Todolino Wächter“, Repo `todolino-waechter`):** Symbol und Menü, sonst nichts. Ihr bisheriges Übersichtsfenster entfällt. Sie führt alles aus, was den Mac anfasst (Runner steuern, Ordner-Zugriff, Kerne, Speicher). Ampeln rechnet weiter `waechter.py`, Aufträge führt weiter `todo-runner` aus.
- **Fenster (Todolino-Mac-App, dieses Repo):** Seite „Dieser Mac“. Sie wächst aus der vorhandenen Seite „Agenten & Runner“ (`AgentsView`); keine zweite Seite für dasselbe. Auf Geräten ohne Menüleiste bleibt die Seite wie heute (Geräte und Aufträge).
- **Was die Todolino-App selbst darf (angemeldeter Mensch, Vertrag `contracts/agents.yaml` im Hauptrepo):** Kopplungscode erzeugen (`POST /v1/agents/devices`), Projekt und Ordner verbinden (`POST /v1/agents/bindings`), Auftrag abbrechen (`POST /v1/agents/jobs/{id}/stop`). Darum kein Code-Abtippen und keine Ordner-Kennung.
- **Was sie nicht darf:** Die Mac-App läuft abgeschottet (`ENABLE_APP_SANDBOX`). Status, Ordner-Auswahl und Kopplung laufen deshalb über die Menüleiste. Wie die beiden auf dem Mac sprechen (z. B. XPC über eine gemeinsame App-Gruppe), ist **nicht erprobt** und der erste Bauschritt. Klappt es nicht, kommt vor dem Weiterbauen eine Rückfrage.

## Bestand und Lücken

Gelesen: `todolino-waechter` main f898414 (installiert in /Applications, Build vom 03.12.), Zweig `k2/geplante-starts` a4f4f8b (PR 1, offen), `TodoRunner` und `App/Shared` in diesem Repo.

| Bereich | Kann heute | Fehlt zu „fertig“ | Paket |
|---|---|---|---|
| Verbindung der beiden Apps | nichts | Erprobung: Todolino-App liest Status der Menüleiste und gibt Befehle weiter | 1 |
| Leistensymbol | Ampel grün/gelb/rot, „?“ bei alten Daten | Eigene Formen je Zustand, offline, angehalten, Auftrag läuft | 2 |
| Menü | Kontingent, Codex, Platte, Watt-Grenze, Builds, Anmeldung, Ereignisse, Kontowechsel; rund 740 Punkte hoch | Kurzes Menü (S. 2–3); der Rest zieht ins Fenster | 2 |
| Übersichtsfenster der Wächter-App | Reiter Ereignisse, Ressourcen, Einstellungen | Entfällt, sobald das Fenster steht | 3 |
| Geplante Starts | Fertig auf PR 1 (Trockenlauf als Standard) | Prüfen und mergen; Scharfschalten erst mit Linos Okay und Testkarte | 0 |
| Runner: Aufträge | Terminal `status`, `logs`, `release`; Seite „Agenten & Runner“ zeigt Geräte und Aufträge (nur lesen) | „Dieser Mac“ mit Ansehen und Abbrechen; Anhalten fehlt auch im Programm | 3 |
| Runner: Daten für die Apps | `status --json` liefert nur die Läufe | `status`, `doctor`, `bindings` und Schritte je Auftrag als JSON | 3 |
| Runner: Ordner und Einrichtung | Terminal `pair`, `approve`, `bindings`, `validation` | Koppeln und Freigeben aus dem Fenster, Autostart | 4 |
| Freigabe entfernen | Weder Befehl noch Server-Endpunkt | Beides ergänzen (Runner und Hauptrepo) | 4 |
| Mitteilungen, Takt, Auslieferung | Mitteilungen doppelt; alte launchd-Jobs; Entwickler-Zertifikat, von Hand kopiert | Eine Mitteilung, ein Takt (Abschalten mit Linos Okay), Developer ID und Notarisierung | 5 |

| Paket | Fertig, wenn |
|---|---|
| 0 | main der Wächter-App enthält den Trockenlauf, Tests grün |
| 1 | Die Todolino-App (abgeschottet) liest einen Status der Menüleiste, als E2E belegt |
| 2 | Bilder aus der echten App hell und dunkel; E2E gegen Beispiel-`runtime/` |
| 3 | E2E: App gegen echten Runner und Testserver, Auftrag abbrechen |
| 4 | E2E: ungekoppelter Mac bis zum ersten Auftrag, ohne Terminal |
| 5 | Installierte, notarisierte App; ein Takt, eine Mitteilung |

## Zustände

| Zustand | Regel |
|---|---|
| Läuft | Grüner Punkt, Stand mit Uhrzeit |
| Offline | Gelbes Band, letzter Stand mit Uhrzeit bleibt; Knöpfe, die den Server brauchen, sind aus und sagen warum |
| Fehler | Rotes Band mit Ursache in einem Satz und höchstens einem Knopf, der weiterhilft |
| Leer | Ein Satz, was hier erscheint, und der nächste Schritt |
| Lädt / prüft | Alter Stand bleibt stehen; beim ersten Laden Ladezeichen mit Satz |
| Ohne Recht | „Nur ansehen“ mit Grund; ändernde Knöpfe aus |
| Menüleiste läuft nicht | Rotes Band im Fenster mit „Öffnen“ |
| Abbrechen | „Wird abgebrochen“, bis der Mac das Ende bestätigt; erst dann „Auftrag abgebrochen“. Auch ein unklarer Auftrag geht nur über diesen einen Knopf |
| Rückfrage | Vor „Auftrag abbrechen“, „Freigabe entfernen“, „Entkoppeln“ und dem Einschalten von „Geplante Karten starten“ |
