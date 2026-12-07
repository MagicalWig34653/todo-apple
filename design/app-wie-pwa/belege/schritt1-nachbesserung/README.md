# Umbau Schritt 1, Nachbesserung (Auftrag f-b6526273, Karte 1B8D2CE0)

Bilder und Messungen zur Nachbesserung nach der Abnahme f-fd4bb6d2. Alle Bilder sind in `inventar.md` aufgeführt (Zustand | Bild | Anhang). Jedes App-Bild hat eine PWA-Entsprechung gleichen Namens (`pwa/pwa-<gerät>-…`), gleiches Backend, gleiches Konto, gleicher Tag (B13).

# Nachforderung zum Upload-Tor Build 40 („Als Nächstes“, Fehleranzeige)

| Punkt | Stand | Beleg |
|---|---|---|
| (1) Eintrag unter `anzeigen` im Nachweis | geliefert | `runtime/nachweise/todolino-apple-41/nachweis.json` (Build 41, weil sich der Code geändert hat; Build 40 wird nicht hochgeladen) |
| (2) Bildfolge vorher, während, nachher | geliefert | `iphone/iphone-aufgaben-als-naechstes-vorher`, `…-fehler`, `…-nachher` (drei verschiedene Bilder, im Inventar beschriftet) |
| (3) Tests zum Verschwinden bei Fehler, Abbruch, nichts Neues | rot dann grün | TodoCore `UpNextOutcomeTests` (rot: Typ fehlte; grün 4/4). UI: `testUpNextErrorGoesAwayAfterReloadBeforeDuringAfter`, `…WhenTheAnswerIsEmpty` (nichts Neues), `…StaysWhenTheRequestBreaksOffAndGoesAfterTheNextAnswer` (Abbruch der Anfrage), `testUpNextLeavingWhileLoadingShowsNoErrorAndTheListComesAfterwards` (Abbruch durch Wegschalten: **rot mit altem Code**, „a cancelled load is no error“, grün mit Korrektur). Die drei anderen UI-Tests waren auch mit altem Code grün (Beschreibung des Verhaltens, kein Rot-Beweis) |
| (4) Lauf gegen das echte Backend | geliefert, mit Grenze | Proxy-Log und Backend-Log desselben Laufs im Nachweisordner. Die Fehler (500, Verbindungsabbruch, leere Antwort) spielt der Testproxy ein, das echte Backend kann man nicht auf Zuruf scheitern lassen; Vorher und Nachher stammen vom echten Backend (`forwarded: True`, GET `/v1/planning/up-next` im Backend-Log) |

Gefunden dabei: ein abgebrochenes Laden (Ansicht verlassen) wurde als Ladefehler gewertet und zeigte die Fehleranzeige, obwohl nichts gescheitert war (`bba65e1` hatte `try?`). Jetzt `UpNextOutcome` in TodoCore: Antwort (auch leer) löscht den Fehler, Fehler und Verbindungsabbruch zeigen ihn, ein Abbruch ändert nichts.

# Runde 2 (Abnahme f-b6526273: „Block“, Befunde B1–B14)

Alle Bilder in diesem Ordner sind in Runde 2 neu aufgenommen (Inventar: `inventar.md`, 170 Bilder, keine zwei mit gleichem Inhalt). „Größte Schrift“ = AccessibilityXXXL.

| Befund | Stand | Commit / Beleg |
|---|---|---|
| B1 Blocker: Liste/Kalender bei großer Schrift | behoben | `bba65e1`, `7749b0a` (Ohne Termin bricht nicht mehr im Wort); `PlanControlsUITests` (3 Tests rot mit altem Code, grün mit neuem); Bilder `iphone/iphone-aufgaben-{hell,dunkel}-gross`, `…-kalender-{hell,dunkel}-gross` |
| B2 Mac dunkel: Seitenleiste weiß, Auswahl 1,8 : 1 | Ursache Aufnahmewerkzeug (cacheDisplay zeichnet die dunkle AppKit-Seitenleiste weiß); echte App war dunkel | `5f7d6fa`: Aufnahme aus dem Window-Server, ein Aussehen je App-Lauf; Prüfung misst Seitenleistenhintergrund und Auswahlkontrast (dunkel 8,79 : 1, hell 17,5 : 1, Grenze 4,5 : 1); Bilder `mac/mac-feed-dark`, `mac/mac-tasks-dark` |
| B3 Push Frage/Review | behoben | `2b0bfd1`: Push geht auf eine echte offene Karte; Test rot mit erfundener Kennung („nicht mehr offen“), grün mit echter; Bilder `push/*-question-*`, `push/*-review-*` zeigen die umrandete offene Karte |
| B4 vier gleiche, falsch benannte Bilder | behoben | `5f7d6fa` (mac-tasks-dark), `49ecd42` (mac-zeit-board mit eigenem Seed `E2E_SEED=zeit`); `iphone-kalt-review-hell` zeigt jetzt ein echtes Review; SHA-256 über alle Bilder: 0 Doppelte |
| B5 „Größte Schrift“ war AccessibilityXL | behoben | `2b0bfd1`, `e85db70`: Tour und Push-Tests mit AccessibilityXXXL; iPad-Seitenleiste bei größter Schrift breiter und schließt nach der Auswahl (`7749b0a`) |
| B6 „Als Nächstes“ Fehlerzustand | behoben | `bba65e1`: Meldung + „Neu laden“; `testUpNextSaysWhenItCannotBeLoadedAndReloads`; `iphone/iphone-aufgaben-als-naechstes-fehler`, `ipad/…-fehler` |
| B7 iPad-App und iPad-PWA im selben Konto | geliefert | `ipad/*` und `pwa/pwa-ipad-*` aus demselben Lauf und Backend |
| B8 TestFlight-Build / B9 CI-/Testlauf-Beleg | siehe Rückmeldung | Nachweis am Upload-Tor; kein CI-Lauf an der Karte, Testläufe im Rückmeldungstext |
| B10 Bedienung unter den Titel „Aufgaben“ | behoben | `bba65e1`: Titel oben, Liste/Kalender und Filter darunter (`testControlsSitUnderTheTitle`) |
| B11–B14 Nits | nach Ermessen | siehe `docs/STATUS.md` |

Tests, die im Umbau veraltet waren (Suche nach „Überblick“, iPad-Hochformat startet ohne Seitenleiste), sind in `8e26c02` an das echte Verhalten angepasst, nicht abgeschwächt.

# Runde 1

## Befund → Commit / Beleg
| Befund | Stand | Commit / Beleg |
|---|---|---|
| B1 Als Nächstes in Aufgaben | behoben | `981c1bc`; Test `testTasksHasUpNextAndKeepsItsTitle`; Bild `iphone/…aufgaben-als-naechstes-*`, `ipad/…`, `mac/mac-upnext-*`; Eintrag 05.12. in `docs/entscheidungen.md` korrigiert (`d0152d5`) |
| B2 Ein Name „Überblick“, „Alle in Aufgaben“ | behoben | `981c1bc`; `AppWordingTests` (rot mit 5 Schlüsseln, dann grün), `testForYouUsesTheNamesOfThePWA` |
| B3 Weitere Ansichten oben, mit Bild | behoben | `981c1bc`; `testMoreViewsAreAnnouncedAtTheTop` (zwei Tipps je Ziel, obere Bildschirmhälfte); Bild `…weitere-ansichten-*` |
| B5 Pflichtprüfungen | belegt | Kontrast, größte Schrift, VoiceOver siehe unten; `SidebarAttentionUITests.testLight` und `PushDeepLinkUITests.testLargeTextReachesTheSameDestinations` grün (Ursachen: Backend-Binary vom 03.12. zu alt; veraltete Testannahme seit 65124E26) |
| B6 Marken am Reiter „Für dich“ | begründet | iOS erlaubt je Reiter genau ein Badge; Für dich zeigt die dringendere Marke (Warnung), die zweite Zahl steht in „Braucht dich“ und in der Seitenleiste (iPad/Mac). Bild iPhone/iPad/Mac Für dich |
| B7 Titel „Aufgaben“ | behoben | `981c1bc`; alle Segmente und Kalender zeigen „Aufgaben“ (Bilder) |
| B8 Etiketten mit Text | behoben | `981c1bc`: „Filter und Etiketten“ mit Text und Symbol, auch bei größter Schrift |
| B9 „+“ am iPad überall | behoben | `981c1bc`; `testPadPlusIsInEveryArea` (iPad grün) |
| B10 Bilder | geliefert | Mac (22), Weitere Ansichten, Kalender, Avatar-Menü, Push-Landungen (28), größte Schrift (iPhone und iPad) |
| B11 doppeltes „Todolino“ | behoben (iPhone) / begründet (iPad) | Seitenleistentitel am iPhone leer (`981c1bc`). Das „Todolino“ links neben Datum in der iPad-Statuszeile ist der Fenstertitel von iPadOS und bleibt in jedem Bereich gleich (`ipad/ipad-fuer-dich-hell.jpg`); der Rahmen um den gewählten Eintrag ist der Systemfokus der Seitenleiste |
| B12 nur prüfen | geprüft | iPad Hochformat: Seitenleiste wie im Konzept, bei größter Schrift als Überlagerung (`ipad/ipad-aufgaben-dunkel-gross.jpg`), alle Einträge lesbar |
| B13 App und PWA gleiches Konto, gleicher Tag | erledigt | `scripts/pwa-shots.mjs` läuft im selben Lauf wie die App-Tour gegen dasselbe Backend |
| B14 STATUS „keine CI-Checks“ | korrigiert | `docs/STATUS.md` Nachtrag 06.12. |

## Kontrast (WCAG, berechnet aus den Pixelwerten der Bilder, `scripts/kontrast-messung.py`)
| Stelle | hell | dunkel |
|---|---|---|
| Hinweis „Offen und nicht blockiert …“ | 5,7 : 1 | 7,2 : 1 |
| „Filter und Etiketten“ (Akzent) | 5,7 : 1 | 5,7 : 1 |
| Segment „Heute“ | 18,1 : 1 | 12,9 : 1 |
| Weitere Ansichten, Kopfzeile | 5,8 : 1 | 7,2 : 1 |
| Weitere Ansichten, Zeilen (Jetzt …) | 19,6 : 1 | 15,1 : 1 |
| Karte, graue Zeitangabe | 5,2 : 1 | 6,4 : 1 |
Alle neuen oder geänderten Texte liegen über 4,5 : 1.

## Größte Schrift
iPhone und iPad, hell und dunkel: `*-gross.jpg` (Für dich, Aufgaben, Projekte, Suche), Push-Landungen `push/iphone-gross-*`. `testLargeTextReachesTheSameDestinations` grün; „zuletzt geändert“ und die Zeitzeile brechen um statt abzuschneiden. iPad: Seitenleiste klappt bei größter Schrift zu und öffnet als Überlagerung.

## VoiceOver
Belegt durch UI-Tests auf Accessibility-Ebene: „Weitere Ansichten“ ist eine Schaltfläche (Trait Button, Label „Weitere Ansichten“, Wert „Jetzt, Überblick, Aktivität, Brain“), Seitentitel haben die Kennung `screenTitle`, Segmente sind native Auswahl mit Namen, das Etikettenzeichen hat sichtbaren Text als Namen, Zeilen bleiben die bisherigen `TaskRow` (Titel, Fälligkeit, Projekt). Nicht geprüft: Sprachausgabe mit echtem VoiceOver auf dem Gerät (steht als Gerätetest-Punkt an den Karten).

## Selbstabnahme (Soll / Ist)
| Soll | Ist |
|---|---|
| S1 Aufgaben hat Heute, Anstehend, Als Nächstes, Eingang wie die PWA | erfüllt (Bilder iPhone/iPad/Mac, Test) |
| S2 Ein Name je Ding („Überblick“) | erfüllt (`AppWordingTests`) |
| S3 Weitere Ansichten oben in Für dich, höchstens 2 Tipps | erfüllt (Test, Bild) |
| S4 Hell und dunkel, größte Schrift | erfüllt (Bilder iPhone, iPad, Mac hell/dunkel; größte Schrift iPhone und iPad) |
| S5 Kontrast 4,5 : 1 | erfüllt (Tabelle) |
| S6 Push-Landungen unverändert erreichbar | erfüllt (9 von 9 Tests, Bilder) |
| S7 VoiceOver | teilweise: Namen und Traits per Test, echte Sprachausgabe am Gerät offen |
| S8 Build auf TestFlight | wartet auf Upload-Tor (Build 38 nicht hochgeladen) |

Befund aus den Bildern (kein Teil dieses Auftrags): Mac, dunkel, Für dich: die Schaltfläche „Annehmen“ an einer Review-Karte ist sehr blass (Zustand „deaktiviert“ oder zu schwacher Kontrast); beim Brain als Hinweis.
Push-Landung „Rückfrage“ bei größter Schrift öffnet die Projektseite mit der Aufgabe in der Liste, nicht die Karte selbst; unverändertes bisheriges Verhalten.
