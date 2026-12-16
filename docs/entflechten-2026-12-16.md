# Pflege-Runde Todolino Apple, 16.12.2026 abends (f-febf3901)

**Kurz:** Zwei neue Kartenvorschläge. Zuerst Karte 1: Eine Chat-Nachricht, die auf Netz wartet, kann still verloren gehen.

Stand: `f7d758f`. Nur gelesen: kein Code, kein Build, kein Test, kein Simulator, kein TestFlight. Die Befunde stammen aus dem Code, keiner ist durch einen Lauf belegt.

## Karten (auf dem Board noch nicht angelegt)

Todolino ist in diesem Lauf nicht angemeldet. Projekt `A53494A1-2866-449C-970D-B978BE4D5816`. Vor dem Anlegen `search_tasks` (z. B. „wird von selbst gesendet“, „Meta-Zeile“, „Rückgängig Tafel“).

### Karte 1 (Prio hoch): „Chat: wartende Nachricht geht beim Verlassen des Gesprächs nicht verloren“
- **Befund:** Der Chat verspricht „wird von selbst gesendet“. Der Ausgang (`outbox`) liegt aber nur im `@State` der offenen Ansicht (`ProjectChatView.swift:239-245`, `.id(thread.key)` Z. 80; `ProjectChatModel.swift:96`). Wer ohne Netz sendet und das Gespräch, den Reiter oder das Projekt verlässt, verliert Ansicht und Modell. Die laufende Wiederholung (`retryLater`, `[weak self]`) versucht höchstens noch einmal, danach ist die Nachricht ohne Hinweis weg.
- **Ziel:** Der Ausgang lebt so lange wie die Anmeldung (ein Modell je Gespräch in `AppModel`), bei Abmeldung geleert. Kein zweiter Sendeweg. Überleben eines App-Neustarts ist nicht Teil; falls gewünscht, eigene Entscheidung.
- **Test (zuerst rot):** `ChatOutboxMacTests`: ohne Netz senden, Gespräch verlassen, Netz zurück, Gespräch neu öffnen. Die Nachricht ist genau einmal gespeichert. Dazu ein UI-Test gegen den echten Server (Verlassen und Zurückkehren), hell und dunkel.
- **Risiko:** klein bis mittel. Sichtbar (die wartende Zeile ist beim Zurückkehren noch da).

### Karte 2 (Prio mittel): „Entflechten: eine Karten-Fußzeile und ein Abhaken für Tafel und Liste“
- **Befund:** `metaLine` und `toggle()` stehen fast gleich in `BoardView.swift:340-376` und `TaskComponents.swift:357-397`. Sie laufen schon auseinander: Die Liste hakt über `setDone(…, undoManager:)` ab (Rückgängig mit ⌘Z oder Schütteln), die Tafel über `model.toggle` ohne Rückgängig.
- **Ziel:** ein Bauteil für die Fußzeile (Projektname und Termin abschaltbar), ein Abhak-Weg über `setDone`.
- **Test (zuerst rot):** UI-Test: auf der Tafel abhaken, rückgängig, Karte wieder offen. Fußzeile in Liste und Tafel vorher/nachher hell und dunkel.
- **Risiko:** klein. Sichtbar nur das neue Rückgängig auf der Tafel.

Keine dritte Karte: Mehr Belegtes mit genug Nutzen gibt es nicht.

## Offen aus der Vormittags-Runde (nicht neu anlegen)

- `76AB13D0` ist erledigt (PR #101).
- `DB61795D` (ungenutzte Namen und Texte) ist im Code noch offen: die geprüften Namen `visibleTasks`, `planExpanded`, `resumePrompt`, `associatedDomainPlaceholder` stehen je nur an ihrer Definition.
- `7755AFE4` (Fehler-Zuordnung Runner): nicht erneut geprüft, seitdem keine Runner-Änderung in den Swift-Dateien.

## Entflechten-Analyse und Ponytail-Audit (nur Bericht)

Was das Repo tut: Todolino für iPhone, iPad, Mac und Watch mit Kern `TodoCore` und Mac-Runner. Angenommene Last: eine Person bis kleines Team.

| Nr. | Art | Stelle | Befund | Folge |
|---|---|---|---|---|
| 1 | Fehler, Datenverlust | `ProjectChatView.swift:239` | Ausgang stirbt mit der Ansicht | Karte 1 |
| 2 | Kopie | `BoardView.swift:340`, `TaskComponents.swift:357` | Fußzeile und Abhaken doppelt, verschieden | Karte 2 |
| 3 | verschluckter Fehler | `SyncEngine.swift:101` `try? store.commit` | Nachsortierung wird bei Schreibfehler nicht gemerkt, beim nächsten Start neu berechnet | keine Karte, seit 05.12. bekannt |
| 4 | Debug-Schalter | `DebugWindowShots.swift` | `TODO_DEBUG_PROJECT_TAB`, `_WINDOW_ALPHA`, `_DUMP`, `_SETTLE`, `_VARIANTS` nennt kein Skript und kein Test | nur Debug-Build; bei `DB61795D` mit ansehen |

Urteil: brauchbar, zuerst Karte 1.
Nicht geprüft: Telefon-Kern, Kalender, Pipeline/Deploy, Sync-Kern (nur Stichprobe), Runner, Server, PWA.
`regelwerk_pruefen.py --artefakte`: „Artefakte in Ordnung“, nichts zu beheben.

## UI-Kurzblick (nur vorhandene Bilder)

Ansicht: Anmeldung, iPhone, `docs/screenshots/login-iphone-light.png` und `-dark.png`. Die Bilder sind vom 30.10.; sie zeigen noch „Todo“, der heutige Text ist „Todolino“ (`app.title`). Ich habe selbst geschaut (kein frischer Prüfer).

- Noten: Hierarchie 8, Fläche 6, Farben 8, Typografie 8, Übersicht 9, Plattform-Gefühl 7.
- Drei Änderungen (Geschmack): (1) den äußeren Kasten um Server und Knopf weglassen (Kasten im Kasten). (2) Inhalt senkrecht mittig, unten bleibt rund ein Drittel leer. (3) „Konto erstellen“ näher an den Hauptknopf (16 pt).
- Text: keine Änderung. Bleibt: Zeichen, ein klarer Hauptknopf, Server mit Häkchen.
- Skizze: Zeichen · Todolino · Satz · [Server ✓ ›] · [Mit Passkey anmelden] · Konto erstellen, als Block mittig.
- Ergebnis: kein klarer Fehler, keine Karte. Ein Review nur, wenn Lino die Anmeldung anfassen will; vorher neue Bilder.
