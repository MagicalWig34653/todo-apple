# Apple – Status

Hier stehen nur die laufenden Nachträge. Älteres: `docs/archiv/STATUS-bis-2026-12-10.md`. Neue Nachträge oben anfügen.

## 02.01.2027 – Build 119 in TestFlight (`648EAA28`)

- Brain hat den Nachweis freigegeben; iOS 0.1.1 (119) aus `release/tf-648eaa28` (455dced7) hochgeladen, VALID, Gruppe „intern“ (bekommt alle Builds), „Was testen“ (de-DE) gesetzt und zurückgelesen.
- Offen nur: grüner Mac-Lauf für PR #225 (Bündel c702de8d wartet), dann mergen. Die roten Tests auf `main` brauchen eine eigene Karte.

## 02.01.2027 – Mac-Lauf zu PR #225 neu angestellt (`648EAA28`)

- Lauf 53246663193 abgebrochen; „UI (system)“ war rot mit Tests, die auch auf `main` rot sind (Lauf 53203677710: NowBlock, PipelineExecution, Brain). Eigene Karte nötig.
- `origin/main` eingemischt (c702de8d), baut lokal; `bundle/2026-12-30-648eaa28` steht darauf und wartet auf einen Mac.
- Kein Merge, kein Upload, bis das Brain den Nachweis zu Build 119 freigibt.

## 02.01.2027 – Board und Liste am iPhone: Nachforderung zum Nachweis Build 119 (`648EAA28`)

- Beim Tippen lief der Projektname hinter Zurück-Knopf und „Assistent“: die Leiste oben ist jetzt gefüllt (`toolbarBackground`). Test zählt dunkle Pixel dort, vorher rot (6603), jetzt grün.
- Tests belegen jetzt auch: „Offline“ verschwindet wieder, Tastatur zu nach leerer Zeile (Board und Liste), leeres Projekt vor/während/nach der ersten Aufgabe.
- `PhoneProjectUITests` 6 grün (Tempotest übersprungen), Tastaturtest zusätzlich dunkel und große Schrift grün.
- Laden: Board und Liste haben im Normalbetrieb keinen Ladezustand (mit Sync-Engine aus dem lokalen Speicher, `BoardModel.load`); das Gerippe gibt es nur im REST-Ersatzweg.
- „Überblick“ steht im „…“-Menü nur bei Projekten, an denen Agenten arbeiten (Vorgabe des Servers).
- Nebenfund: schlägt ein UI-Test fehl, kann `xcodebuild` beim Aufräumen hängen bleiben (hier 16 min, selbst beendet).
- Build 119 neu archiviert (`release/tf-648eaa28` 455dced7), Nachweis erneut beim Brain. Offen: Freigabe, Upload, Mac-Lauf 53246663193 (noch in der Warteschlange), Merge PR #225.

## 02.01.2027 – Board und Liste am iPhone: Tastatur, rote Tests (`648EAA28`, f-4b022d58)

- Board: Die Eingabezeile bleibt samt Vorschlagsleiste über der Tastatur (lokal gemessen und im Bild, hell).
- Liste: Die unterste Zeile lag halb unter der Tastatur (`scrollTo` auf die Zeile plus 4 pt Luft). `testAddLineStaysAboveTheKeyboard` hell, dunkel, groß, dunkel+groß grün (Liste 498+40 = 538 ≤ 540); mit den Dateien vor `becc6fdd` rot (931 > 540).
- Die 8 roten Tests aus Lauf 52656348902 sind lokal grün (11 von 11: `OverviewFilterUITests` + 2 `TodoUITests`). Ursache: gewollte neue Oberfläche; iOS gibt Menüeinträgen keine Test-Kennung, die Tests suchen „Überblick“ am iPhone über den Namen.
- `PhoneProjectUITests` auf frischem Server: 5 grün, Tempotest übersprungen. Laden und Offline-Bilder aufgenommen.
- Offen: Mac-Lauf 53246663193, Merge PR #225, Upload von Build 119 (nach Upload-Tor).
- Nebenfunde (nicht geändert): erstes Laden zeigt unter „Meine Projekte“ nur „Kein Projekt ausgewählt“; die Meldung „Offline“ liegt über den Beschriftungen der Tab-Leiste.
- Nebenfund: `scripts/ui-tests.sh` hat auch auf `main` `2400CODE_SIGNING_ALLOWED=NO` (Leerzeichen fehlt).

## 01.01.2027 – Mac-App Paket 5: Stand beim Nachziehen der Doku (`3DC6164F`, f-c769fe42)

- `todolino-waechter` PR 11 bis 16 sind gemergt; letztes DMG ist Build 69 (`~/Downloads/Todolino-Waechter-69.dmg`, PR 16), Review D442BBC9 angenommen. Der Eintrag vom 22.12. weiter unten ist der damalige Stand (Build 52).
- Offen: Lino installiert die App (vorher die laufende beenden); `orchestrator` PR 3 ist noch nicht gemergt und hat Konflikte; alte launchd-Jobs nur mit Linos Okay abschalten.

## 01.01.2027 – Teilen-Menü: Nachforderung zum Upload-Tor (`2ED1127F`, f-6d8b10c8, Build 118)

- Mac: „Fertig“ ist auch im inaktiven Fenster lesbar. Der Hinweis „kein Schreibrecht“ verschwindet beim Projektwechsel. Die Labels im Teilen-Menü bleiben erhalten, solange die App noch nicht abgeglichen hat.
- Das Update meldet am Mac nicht ab: die alte Sitzung wandert in den gemeinsamen Schlüsselbund (signierter Test `testAnExistingLoginKeychainSessionSurvivesTheUpdate`, `TEST_RUNNER_TODO_KEYCHAIN_REAL=1`).
- Offen: nur eine zu große Datei geteilt → Titel leer, „Speichern“ erst nach Eingabe eines Titels.
- TestFlight: Build 118 (iOS und Mac, aus `3725a193`) nach Freigabe des Brain hochgeladen, verarbeitet, nur interne Gruppe; nichts extern zugewiesen oder eingereicht.
- Die schwarze Schrift in der Seitenleiste auf `mac-app-wartet-dunkel` entsteht nur beim Rendern außerhalb des Bildschirms; im echten Fenster ist sie lesbar.

## 29.12.2026 – Teilen-Menü an iPhone, iPad und Mac (`2ED1127F`, f-7ea402c7, PR #163)

- Fertig wie angenommen: alle Dateiarten, Labels, Datei erneut senden, Senden/Lesen/abgelehnt, Mac-Erweiterung `Todo-macOS-Share`.
- Andere Dateiarten als Fotos und PDF brauchen den Server-Stand aus todo#444; bis Lino ihn einspielt, meldet das Fenster „kam nicht beim Server an“.
- Abmelden wartet nicht mehr auf das Zurücksetzen der Zahl am App-Symbol (hing im Simulator bis über 40 s).
- Tests: `ShareMenuUITests` (lokal über `scripts/ui-tests.sh`, nicht bei GitHub), `ShareMacTests` (Mac; Teilen-Menü des Systems selbst nicht gefahren, Modell und Ansicht schon).

## 31.12.2026 – Nachtlauf rot, die letzten zwei Gruppen (`582B1D5A`, f-7ce1199f, PR #215)

Aus Lauf 52843048142 (nur `assignments` und `cards` rot). Vier Ursachen, kein Test gestrichen:

- Push im laufenden Betrieb (`AssignmentUITests/test6`): der nachgestellte Push kam nach festen 10 s, auf dem langsamen Mac also vor der Suche. Er kommt jetzt erst, wenn die Suche steht.
- Titel weg beim Schnell-Hinzufügen: die Test-Navigation wechselte den Reiter während des Tippens (lokal nachgestellt: nur „t“ blieb im Feld). Die Tests warten jetzt auf den Reiter.
- Lade-Test der Konten: der pulsierende Platzhalter ließ XCUITest bis zum Ende des Ladens warten. Im Test steht er still (`TODO_DEBUG_STILL_PLACEHOLDERS`).
- `cards` über 120 Minuten je Aufruf: jetzt zwei Aufrufe mit denselben Klassen.

Zweite Runde nach Lauf 53018855541 (`tours`, `server-e2e` grün; `assignments` nur ein Abfrage-Timeout im dunklen Lauf):

- Push öffnet Frage (`PushNavigationUITests`): auch hier kam der Push nach fester Zeit. Er kommt jetzt auf Abruf, wenn die Seite steht.
- Assistent, Antwort mit Formatierung: die gefragte Karte ist in den Testdaten erledigt und damit nicht im Kontext des Assistenten. Der Test öffnet sie zuerst wieder. Wartezeit auf die Freigabe 20 → 60 s.
- Fälligkeit: der Test scrollte schon beim Laden und schob die Zeile unter die Kopfleiste (sichtbar seit dem Jahreswechsel). Er wartet jetzt und holt die Zeile zurück; Dialog-Wartezeit 5 → 30 s.
- Wiederholung: zweiter Tipp auf die Zeile nur, wenn sie noch antippbar ist; Menü-Wartezeit 15 → 60 s.

Dritte Runde nach Lauf 53061097954 (`decide` grün):

- **App-Fehler behoben:** Wer „Assistent“ antippte, während die App noch lud, sah nichts (der Knopf meldete „geöffnet“, das Fenster kam nicht). Die Bindung las `isOpen` hinter einem nicht beobachteten Merker (`AssistantSheet`). Lokal mit gebremsten Server-Antworten vorher rot, nachher grün.
- Fälligkeit: Die Zeile wird mit gemessenem Ziehen in die Bildmitte geholt (ein ganzer Wisch pendelte); die Wischgeste wird einmal wiederholt, wenn nichts aufklappt. Lokal hell und dunkel grün.
- Assistent tippt erst, wenn die Tastatur da ist. Übergabe-Test wartet 90 statt 45 s auf die Karte.

Vierte Runde nach Lauf 53092791834 (Fälligkeit, Freigabe, Übergabe grün; wieder vier andere Tests an Wartezeiten rot):

- Konten-Platzhalter: Suche nach Lage statt `isHittable` (der Treffertest wiederholte sich auf dem langsamen Mac über 40 s, bis das Laden vorbei war).
- Längere Wartezeiten: Frage-Link (Suchfeld 30 → 90 s), Projektliste im Assistent-Test (30 → 90 s), Schnell-Hinzufügen-Vorschau (5 → 30 s).
- Übersetzt, lokal nicht gelaufen (Simulator belegt).
- Lauf 53117972863: `assistant` ganz grün. Rot, **offen**: `AssistantAccountsUITests` Lade-Platzhalter (Abschnitt wird erst nach den 55 s Verzögerung erreicht), `DuePresetsEverywhere` über den 15 Minuten je Test, `LabelManagement` Lösch-Dialog nennt „0 Aufgaben“ (Ursache ungeklärt, kann ein App-Fehler sein). `main` eingearbeitet; PR #215 nicht zusammengeführt. Offen: Die GitHub-Macs sind so langsam, dass je Lauf andere Tests an Wartezeiten scheitern.

Fünfte Runde (Frist bis 02.01. 12:00), die drei Ursachen aus Lauf 53117972863:

- Konten-Platzhalter: Der Test-Proxy hält die Antwort offen und schickt alle 5 s ein Leerzeichen (`keepalive`), bis der Test sie freigibt. Vorher lief eine feste Verzögerung ab, bevor der Abschnitt erreicht war.
- Fälligkeit: ein Test je Farbschema statt beide in einem (682 s in einem Lauf, im nächsten über dem Limit von 15 Minuten). Alle Prüfungen unverändert.
- Label löschen: kein App-Fehler. Der Dialog gehörte zum Nachbar-Label „zuhause“ (hat in den Testdaten keine Aufgabe), weil der Wisch die Nachbarzeile traf. Der Test prüft jetzt, dass die Wisch-Knöpfe auf seiner Zeile liegen.

Sechste Runde: Lauf 53141426849 – `assignments` grün, `cards` 23 von 24. Rot war nur die Großschrift-Meldung „Zugriff verweigert“: Sie verschwindet nach 8 s, der langsame Mac misst später. In diesem Test bleibt sie stehen (`TODO_DEBUG_KEEP_SAVE_STATUS`).

Lauf 53162410919 (`cards`): Großschrift grün. Rot: Label löschen (der Rechtswisch zum Schließen ging auf neuem iOS eine Seite zurück; jetzt schließt ein kurzes Scrollen) und Frage-Link bei Fehler (Suchfeld 30 → 90 s).

## 30.12.2026 – Nachtlauf, Nachfolger (`582B1D5A`, f-6ce37f65, PR #215)

- `main` (bis `aebd8307`) eingearbeitet. Behoben: Projekt sprang beim Testen zurück auf die Liste, Termine über den Jahreswechsel, Reiterleiste im offenen Gespräch, Lasttest-Daten, Anruf-Knopf-Test, Auswahl-Skript (feste iOS-Version), Zeitgrenze des Assistent-Jobs.
- Noch ohne gesicherte Ursache: Abmelden nach beendeter Sitzung (`AccountSwitchUITests`), Push öffnet Karte (`AssignmentUITests/test6`), angenommener Anruf endet sofort (`IncomingCallUITests`). Die ersten beiden zeigen bei Rot jetzt Bild und Ansichtsbaum.
- Prüfung: GitHub-Lauf 52768308562 (betroffene Gruppen). Lokal war der Mac zu ausgelastet.
- Ergebnis: Anmeldung, Chat, „Für dich“ grün. Rot: `IncomingCallUITests` angenommener Anruf (2), `DuePresetsEverywhere` und `QuickAddPreview/testNextWeekPreset` (getippter Titel kommt auf dem langsamen Mac nicht im Feld an, Ursache offen), Tempo-Test über 15 min (Zeitrahmen jetzt 20 min), `AssignmentUITests` test6 (Kaltstart per Push zeigt „Für dich“ statt Karte) und einmal test4, `SelectionPendingTests` alle 8 (Skript startete ohne deutsche Sprache; behoben, noch ungeprüft).
- Assistent-Gruppe seit den Änderungen nicht gelaufen. **`main` ist nicht grün** (letzter voller Lauf 52626337039 rot), PR #215 nicht gemergt.

<<<<<<< HEAD
=======


>>>>>>> release/tf-648eaa28
## 30.12.2026 – Board und Liste am iPhone wie die Web-App (`648EAA28`, f-3ccfaa9e)

- Neu: `App/Shared/PhoneProject.swift`, `PhoneProjectBoard.swift`, `PhoneProjectList.swift`; nur iPhone. Vorlage: `todo` origin/main `c1f1bb5c`.
- Geprüft (iPhone-Simulator, lokales Backend aus `todo` origin/main): `PhoneProjectUITests` (Ablauf, größte Schrift, Vergleichsbilder, leeres Projekt). CI-Gruppe `cards`.
- Tempo (Median aus 7, 60 zusätzliche Karten, vorher = neue Seite abgeschaltet): Öffnen 0,84 s / 0,84 s, zum Board 0,45 s statt 0,63 s, zur Liste 0,51 s statt 0,79 s. Messung: `TODO_SPEED=1` (als `TEST_RUNNER_TODO_SPEED`), `testSpeedOfOpeningAndSwitching`.
- Bilder Web-App neben App: `scripts/pwa-board-shots.mjs`.
- Offen: echtes Gerät; TestFlight erst nach dem Upload-Tor.

- **Offener Fehler:** Beim Anlegen im Board verdeckt die Tastatur die Eingabezeile (Liste nicht geprüft). `scrollTo` auf die Zeile im waagerechten Scrollbereich wirkte nicht; `app.keyboards.frame` enthält die Vorschlagsleiste nicht und taugt deshalb nicht als Prüfung.
- TestFlight-Build 116 (Branch `release/tf-648eaa28` = Stand 114 + diese Seite) ist archiviert, wird wegen dieses Fehlers **nicht** hochgeladen. Nächste Nummer: 117.
- PR #225 ist offen; der Mac-Lauf auf `bundle/2026-12-30-648eaa28` wartet.
<<<<<<< HEAD

=======
>>>>>>> release/tf-648eaa28

## 30.12.2026 – Kleine iPhone-Änderung prüft Linos Mac (`670699E0`, f-f3d652b9)

- Roter Test `testQuestionTakesAnOwnAnswerAndReviewAsksForTheNote` behoben, zwei Fehler im Test, die App ist richtig: die Antwort ging in das erste Antwortfeld, das oft zu einer anderen Frage gehört (Korrektur aus #215, wortgleich übernommen); und die Prüfung „die Frage ist weg“ fand den Fragetext in der Meldung „… hat eine Frage beantwortet“. Jetzt: Antwortknöpfe der Karte weg und „→ Erst beides skizzieren“ sichtbar. Lokal 6 von 6 grün (PhoneForYou-Auswahl).
- Die Warteschlange des Orchestrators prüft solche Bündel zuerst auf Linos Mac (Entscheidung vom 30.12., `docs/entscheidungen.md`).
- Echter Durchlauf, Probe PR #228 (Logo auf „Für dich“ 46 → 40 pt, nicht gemergt, 6 Tests grün): Push 11:50, Warteschlange startet nach 2 min, Ergebnis am PR nach 15 min. Lauf 13 min, davon knapp 5 min Warten auf den Simulator hinter einer anderen Sitzung. **10 Minuten nicht erreicht:** die Tests allein brauchen 7 min (`testForYouReadsLikeThePhoneViewOfTheWebApp` 4 min).
- Lauf der Testkorrektur (PR #227): 26 min, davon rund 11 min Warten; ein Test lief doppelt, das ist im Rezept behoben.
- Offen: `PlanControlsUITests` (in `GeruestUITests.swift`) steht in keiner CI-Gruppe.

## 29.12.2026 – Stufe 2 je Bildschirm (`670699E0`, f-ae4577b0, PR #220)

- Eine kleine Änderung an einem Bildschirm aus `SCREENS` (`scripts/ci-areas.py`) fährt vor dem Merge nur dessen Tests; reine iPhone-Dateien keine Mac-Tests. Nachts und von Hand alles. In `main` mit `c51fc4d` nach grünem Bündel 52469945171.
- Probe (Logo auf „Für dich“ verkleinert, 6 Tests): GitHub 36 min Job, 63 min mit Warten (Lauf 52469919349); Linos Mac 9:42 und 8:29 min. Bei GitHub bleibt es über 10 Minuten.
- **Rot, nicht von dieser Änderung:** `PhoneForYouUITests/testQuestionTakesAnOwnAnswerAndReviewAsksForTheNote` („the answered question leaves the list“), bei GitHub und lokal, auch ohne Probeänderung und mit der Testkorrektur aus #215. Server-Stand der lokalen Läufe: todo `63779b1`.
- Offen: lokales Rezept für todo-apple in `config/mac_queue.json` (Orchestrator); `PlanControlsUITests` (in `GeruestUITests.swift`) steht in keiner CI-Gruppe und läuft bei GitHub nie.

## 28.12.2026 – Kleine iPhone-Änderung in 10 Minuten (`670699E0`, f-f2def26a): Ziel nicht erreichbar, Werkzeug-Bau wird wiederverwendet

- Gemessen, Job `UI (main)` (Lauf 52131670456, 41 min): Aufbau 3,5 · erster Start des Simulators 5 · Testdaten-Werkzeug bauen und befüllen 5,3 · App und Tests bauen 6,4 · 27 Tests 20,6 (davon 9 übersprungene iPad-Tests gut 3).
- Versucht und zurückgenommen: bauen, während der Simulator startet (Lauf 52237009038): bis zum ersten Test 20,6 statt 16,7 min; die Macs mit 3 Kernen bremsen sich gegenseitig.
- Geändert: das gebaute Testdaten-Werkzeug (`TodoCore/.build`) kommt aus dem Zwischenspeicher, solange `TodoCore` und Xcode gleich bleiben. Kein Test geändert, der volle Lauf bleibt voll.
- Warum nicht 10 min: schon Aufbau ohne einen Test braucht über 10 min; die Gruppe `for-you` 53 min, `chat` über 100 min. Dazu Wartezeit auf einen Mac (28.12.: 63 min).

## 27.12.2026 – Nachtlauf rot, Issue 212 (`582B1D5A`, f-a7b212aa)

- PR #210 ist in `main`. Testfixes und Zeitgrenzen je Test/Aufruf: PR #215 (`brain/nightly-red-212`), noch nicht gemergt.
- Entscheidung (Brain, 27.12. 16:35): #215 erst mergen, wenn die Gruppen mit geänderten Tests auf dem aktuellen Kopf grün sind; der Nachtlauf darf sonst noch einmal rot sein.
- Handlauf 52105395865 (`41cab47c`) abgebrochen; Ersatz 52131027701 (`10981ceb`) nur mit den zehn betroffenen Gruppen. Um 19:05 lief davon nur `for-you`: `SidebarAttentionUITests` grün, rot nur `PhoneForYouUITests` (Antwort ging an die falsche Karte), behoben in `2318c70a`, dort noch nicht gelaufen. Neun Gruppen warten.
- 27.12. 19:41: 52131027701 wurde beim Aufräumen abgebrochen. Neu gestartet: 52154027369 (`d088f374`, dieselben zehn Gruppen). Um 20:19 alle noch in der Warteschlange; **nicht doppelt starten**.
- 28.12. 22:26: 52159076839 (10 Gruppen) endete abgebrochen: rot `system`, `chat`, `push`, `cards`, `for-you`; `decide` abgebrochen, vier Gruppen nie gestartet. Ursachen der roten Aufrufe behoben in `e1219e35` (u. a. 45-Minuten-Grenze war zu knapp, jetzt 2 h). Neu gestartet auf `e1219e35`: **52388972202**. Davor läuft noch der Nachtlauf 52180192881 auf `main`.
- Offen aus 52037687117 ohne Fix: `AssignmentUITests.test6` (kalter Push öffnet die Karte nicht), `AssistantAccountsUITests.testLoadingShowsPlaceholderRows…`, `AssistantUITests` (gespeicherte Frage), `IncomingCallUITests` (Gespräch), Gruppe `selection` noch ohne Ergebnis.
- Nebenfund: Der Server hat `security.deployPrivateTargets` entfernt; `TodoCore/Sources/TodoCore/DeployAllowList.swift` und der Abschnitt in der App sind damit ohne Wirkung (eigene Entscheidung nötig).
- Nächster Schritt: 52388972202 auswerten, danach `for-you` und rote Gruppen auf dem Kopf neu starten, #215 mergen, Lauf aller Gruppen auf `main`, #212 schließen.

## 28.12.2026: ⌘N-Korrektur auf TestFlight (Karte `60774370`, f-7f81b823)

- Build 114 (iOS und macOS) hochgeladen, ersetzt das nie hochgeladene Archiv 106; Einzelheiten in `docs/TESTFLIGHT.md`. Gebaut aus `release/tf-60774370` (Stand 111 plus Korrektur).
- Offen: Zusammenführen der Korrektur nach `main`; iPad-UI-Test nur auf dem Arbeitszweig gelaufen, nicht auf dem Release-Stand.

## 26.12.2026: Sicherheitsalarme zeitkritisch und in der App erkennbar (Karte `6B3F41C9`, f-9f44d66b, PR #196)

- Keine Critical Alerts: Schalter, Entitlement und Build-Flag entfernt. Die App hat `com.apple.developer.usernotifications.time-sensitive` (Vorlage ShowerNow); der Server setzt `interruption-level: time-sensitive` nur für Alarme (todo#372).
- Alarm erkennbar in Karte, „Für dich“, „Jetzt“ und Karten-Chat.
- Geprüft: `SecurityAlarmUITests` auf einem iPhone-Simulator (iOS 27.3), hell und dunkel, gegen ein Wegwerf-Backend: bestanden. Die Nutzlasten aus `PushMessage.payload()` kommen per `simctl push` an; iOS zeigt beim Alarm „DRINGLICH“ (zeitkritisch), bei der normalen Rückfrage nicht (dafür `TEST_RUNNER_TODO_UITEST_PUSH_DIR`, signierter Simulator-Build). In CI prüft der Test nur die Ankunft. Kontrast des Kennzeichens im dunklen Karten-Chat 5,50 : 1. Zustellung über APNs und das Durchbrechen eines Fokus sind nicht auf einem Gerät geprüft.
## 28.12.2026 – ⌘N legt die Aufgabe im offenen Projekt an (`60774370`, f-7f81b823)

- Branch `brain/cmd-n-project-60774370`. Befund: Auf der Projektseite stimmte ⌘N schon, im Überblick eines Projekts landete die Aufgabe in „Eingang“.
- Fix: `AppModel.openProjectID` (Projektseite und Überblick) statt `selectedProjectID` für die Schnelleingabe aus dem Menü.
- Prüfung: `scripts/mac-window-e2e.sh --cmd-n <App>` (echtes ⌘N über das Menü, echtes Backend, eigene Bundle-ID bauen), `OpenProjectMacTests`, iPad: `TodoUITests/testPadCommandNPreselectsOpenProject` (GitHub fährt nur iPhone, lokal mit `TODO_UITEST_TYPE`).

## 26.12.2026 – Mac-Läufe gebündelt (`DCDF05FC`, f-4a437b3e)

- `bundle/2026-12-26-3` ab `main`: CI-Umbau aus #192 (samt #191), #198, #200 und `brain/bundled-mac-runs-dcdf05fc` (`2456ffb`). Regeln: `docs/CI.md`.
- Nicht dabei: die App-Änderungen aus PR #203 (#201, #202, #196, #190, #189). Ihre neuen Testklassen (`BarReadabilityUITests`, `SecurityAlarmUITests`, `PushSpeedUITests`) und `instant.yml` kommen mit ihnen; jede neue Klasse braucht dann eine Gruppe in `scripts/ci-areas.py`, sonst ist `ci-areas-test.py` rot.
- Erster Volllauf 51996539777: alle iPhone-Gruppen grün (auch `main`, laut #198 rot; der alte Lauf war noch ohne deutsche Testsprache). Rot nur `DeployCompareMacTests.testCompare…`: die Dateizeile lag unterhalb des 760-pt-Testfensters, Fenster jetzt 1600 pt. Diese Klasse lief vorher nie bei GitHub.
- **Ergebnis (27.12., 01:10):** Volllauf 52017026578 auf `ace64b3` mit `test-scope (full)` grün; PR #207 nach `main` gemergt (`29ff1fc`). #191, #192, #198 gemergt, #200 als enthalten geschlossen.
- Arbeitszweig ohne Mac-Job belegt: Lauf 52029471773 (`linux-check (small)`).
- **Nachzuholen, gebündelt:** die abgebrochenen Mac-Läufe von #204 (`bundle/2026-12-26-2`), #205, #206, #201 und #202. Diese Zweige brauchen vorher `main` (neuer Workflow).
- Offen (Orchestrator): `validiere.py` findet auf dem Merge-Commit keinen Lauf (nach dem Merge läuft nichts), und ein späterer Push desselben Commits auf einen Arbeitszweig verdeckt den Bündel-Lauf.
- **Nachtrag nach der Abnahme (27.12.):** kleine Änderung im Bündel belegt (#209, Lauf 52068152323: nur Mac-Runner, `test-scope (small)`, 5,5 min). `test-scope (full)` heißt nur noch ein Lauf mit allen iPhone-Bereichen (#211, Lauf 52068786283: Risiko-Bündel heißt `test-scope (small)`; 2 h 24 min, meist Warten auf Macs). Das Bündel #207 (`ace64b3`, vor dieser Änderung `full`) ist kein Release-Beleg.
- **Volllauf auf `main` (52037687117) ist fertig und rot** (27.12., 18:22; 16 h, meist Warten auf Macs). Der Lauf hat den Befund selbst als Kommentar an [#212](https://github.com/MagicalWig34653/todo-apple/issues/212) gemeldet. Die Behebung läuft in PR #215; `selection` braucht zusätzlich die Laufzeit-Variable in `scripts/ui-tests-selection.sh`. Bis grün kein Release.


## 26.12.2026 – CI in drei Stufen (`DCDF05FC`, f-ed481d6b)

- `tests.yml` + `scripts/test_level.py` (Test: `scripts/test_level_test.py`), Sammel-Job `test-scope (docs|small|full)`, `nightly.yml`, `pictures.yml`, `cache.yml`. Baut auf PR #192 (enthält #191) auf, beide sind damit abgelöst.
- Bekannt rot: iPhone-Gruppe `main` (`TodoUITests`, schon auf PR #192, Lauf 51776686458). Sie läuft vor dem Merge bei gemeinsamen oder unbekannten Dateien und jede Nacht.
- 26.12. (f-db7492eb): `main` mit #188 eingearbeitet (`ios-ui.yml` bleibt gelöscht, Seed `MINE` steht jetzt in `scripts/ci-areas.py`), Mac-Tests laufen auf Deutsch.
- Offen: iPhone-Gruppen dauern über 10 Minuten; eine kleine Änderung an einem Bereich mit Oberflächentest verfehlt das Ziel.

Stand 26.12. 10:00 (PRs: #198 Umstellung, #199 kleine Änderung als Entwurf, #200 Doku; #199 und #200 bauen auf #198 auf):

- Doku-Stufe belegt: Lauf 51922980924 grün, `test-scope (docs)`, längster Job 15 s.
- Klein: Lauf 51922974311 wartet auf einen Mac (Job „Mac runner“).
- Voll: Lauf 51922893347 (#198); Linux-Jobs grün, sieben Mac-Jobs warten (davor kontoweit 36).
- Nicht zusammengeführt. Nachtlauf von Hand geht erst, wenn `nightly.yml` auf `main` liegt.
- Nächster Schritt (ab 15:00): Läufe lesen; bei Rot nur in `UI (main)` Linos Antwort abwarten, anderes Rot beheben; nach dem Merge #200 auf `main` umhängen, #199 schließen, `gh workflow run nightly.yml`, #192 und #191 schließen.

## 25.12.2026 – iPhone-Oberflächentests nachts alle, im PR nur geänderte Bereiche (`582B1D5A`, f-539bbed2)

- `ios-ui.yml`: Zeitplan 22:17 UTC + von Hand (alle Gruppen), PR „Ready for review“ (betroffene Bereiche), Meldung roter Nachtläufe als Issue. Gruppen und Aufrufe: `scripts/ci-areas.py`, `scripts/ci-ui-run.py`, `scripts/ci-nightly-report.sh`.
- Enthält PR #191. Der Zeitplan wirkt erst auf `main`.
- 26.12. (f-0f417b45): `main` (PR #188, #194) und PR #191 eingearbeitet, Selbsttest läuft mit `PhoneForYouUITests`, Gruppe `tours` neu, Meldung roter Nachtläufe nur noch mit Testgruppen auf Deutsch. PR #198 (Teststufen) enthält PR #192 und ersetzt `ios-ui.yml`; nach dem Merge von #192 dort `main` einarbeiten.
- Offen: erste Nachtläufe werden voraussichtlich rot (frühere Teil-Läufe waren es); Fehler einzeln nachziehen. `DeployCompareUITests` laufen nicht auf GitHub.

## 25.12.2026 – Keine alten Reiterleisten in der App (`11F45981`, f-defd939e)

- Code durchsucht: keine Reiterleiste mit Unterlinie oder beigen Zählern. Kein Code geändert.
- Belege hell und dunkel: `docs/screenshots/view-switchers-11F45981/` (vorhandene Bilder; dunkler Überblick Stand 15.12.). Nicht im Bild: Deploy-Blatt, „Aufgaben“-Segmente, Chat-Filter (nur im Code geprüft).
- Offen: Die Projekt-Reiter sind eckiger als das System-Segment (Liste/Board, Überblick). Ob angeglichen wird, entscheidet Lino.

## 24.12.2026 – Neues App-Symbol: Upload vorbereitet, wartet auf das Upload-Tor (`37259666`, f-d1478a72, PR #181)

- `origin/main` eingemischt (`18468af`), Buildnummer 104 reserviert (`06ea44d`); App-Quellen gegenüber `cf13ef4` sonst unverändert.
- Icon-Bilder (iPhone, iPad, Mac, Watch, Browser) und Nachweise: `orchestrator/runtime/nachweise/f-d1478a72/`, `todolino-apple-104.json`, `todolino-apple-mac-104.json`.
- **Kein Archiv 104:** die Build-Warteschlange (`sparsam`) war dreimal länger als 20 Minuten belegt (zuletzt 21:25 bis 21:46). CI auf `06ea44d` (Lauf 51648753815) stand um 22:19 noch in der GitHub-Warteschlange. `f-d1478a72/upload-befehl.sh` baut es nach, prüft das Tor und lädt hoch.
- Nächster Schritt: Brain sichtet die Bilder, PR #181 zusammenführen, dann `upload-befehl.sh`. iOS-Build 103 ist durch 104 ersetzt und wird nicht mehr hochgeladen.

## 24.12.2026 – „Für dich“ am iPhone wie die PWA (`59C7CAC4`, Teil 1, f-91d1a1ea)

- Vorlage: `todo` origin/main `a1181bbdbb04343a4b2b564ff5f204ebbdc0cce7`. Neu: `App/Shared/PhoneForYou.swift`, `PWALook.swift`, Geist-Schriften (`scripts/build-text-fonts.py`), Logo `PWALogo`.
- Daten, Sync und Aktionen unverändert. iPad/Mac unverändert. Start/„Übersicht“ und die übrigen Reiter sind Teil 2.
- Abnahme-Befunde bearbeitet (Stand 24.12. abends): große Schrift, eigene Antwort und Anordnung der Antworten, zweiter Bestätigungsschritt, Zugriffsanfrage, eigene Pläne, Zähler am iPhone wie die Web-App, Chat-Karte, orange „Jemand anderem geben“ im Dunkeln. Bildpaare der ganzen Seite aus demselben Datenstand, Abweichungen, Inventar: `docs/screenshots/iphone-for-you/`.
- GitHub-Workflow „iOS UI“ (`.github/workflows/ios-ui.yml`, Image `xcode-27`, Start per Push auf `ci/ios-ui/**`).
- Vergleichslauf ohne die Änderung (51565797968): dort scheitern schon neun `TodoUITests` (Konto-Menü, Detail, Projekte, Schnellerfassung), `ChatForYouUITests` hell/dunkel, `TabSwitchUITests`, `test6PushTap…` und `testVisitedPagesShowContentAtOnce` (Grenze 1,8 s auf den GitHub-Macs nie eingehalten).
- Stand 25.12. (GitHub): „iOS UI“ 51663227568 (`2d3ef38`): for-you und pairs grün, chat mit denselben zwei Fehlern wie ohne die Änderung. 51715667709 (`43e8068`): `TodoUITests` komplett grün (auch die neun, die ohne die Änderung scheitern: Die Debug-Startansicht warf frühe Tipps zurück), Zuständigkeit bis auf `test6PushTap…` (scheitert auch ohne die Änderung) grün. Konten-Gruppe (`AccountSwitchUITests`) seit 05:16 ohne Mac in der Warteschlange; im Lauf davor verschluckter Tipp auf „Aufgaben“.
- Tempo (`InstantUITests`, Median „erneut öffnen“): ohne Änderung 2,5 s und 3,25 s, mit 3,6 s und 3,5 s; erster Aufruf 3,35/6,3 s gegen 4,8/5,0 s. Die Streuung zwischen zwei Läufen desselben Stands ist größer als der Abstand; „nicht langsamer“ ist damit nicht belegt. Die besuchten Seiten (Projekt, Karte, Steuerzentrale, Jetzt) ändert dieser Zweig nicht.
- 25.12. abends (zweite Abnahme): Ladefehler am iPhone in den Worten der Web-App ohne Hinweisfenster; Testdaten und Test für eigene Einträge und zweiten Löschschritt. Lokal nur Syntaxprüfung (Mac-Last bis 460, Simulator durch eine Nachtaufzeichnung belegt), Tests auf den GitHub-Macs ausstehend.
- GitHub (25.12. 17:30, noch in der Warteschlange): „iOS UI“ auf diesem Zweig (for-you, pairs, speed, main, assignments, accounts), rot mit altem Code auf `test-red/59c7cac4` (51814588057, for-you), Tempo ohne die Änderung auf `test-base/59c7cac4` (51814664695, nur die neue Messung `testForYouOpensAgain`). Beide Hilfszweige nach der Auswertung löschen.
- Offen: Ergebnisse der GitHub-Prüfung ansehen (neue Tests, Bilder, Tempo; „Für dich“ selbst hat noch keinen Messwert), dann PR #188 mergen, sobald die PR-Prüfung zum Zusammenführungsstand grün ist; TestFlight-Build 105 nach dem Upload-Tor (`orchestrator/runtime/nachweise/todolino-apple-105.json`, `f-91d1a1ea/upload-befehl.sh`).

## 24.12.2026 – macOS-Warteschlange bei GitHub entlastet (f-bfdaaa95)

- `App`: Plan-Job auf Linux wählt die Bereiche, ein gemeinsamer Mac-Job statt zwei kurzer, Simulator-Jobs nur bei PRs (Entwurf: betroffen, fertig: alle).
- `iOS UI` auf main (bisher nur auf `ci/ios-ui/**`-Branches): Abbrechen veralteter Läufe, höchstens 3 Jobs gleichzeitig, Push testet nur betroffene Bereiche, manuell alles.
- Offen: Branch `brain/iphone-for-you-59c7cac4` bringt eine eigene `ios-ui.yml` mit; beim Zusammenführen die Fassung von main nehmen (Gruppen stehen in `scripts/ci-areas.py`).

## 24.12.2026 – Ohne Laden und Springen, zweite Abnahmerunde (`C5E985D4`, f-486944e5)

- Karte: bis Anhänge, Verlauf und Aktivität da sind, stehen Platzhalter statt leerer Abschnitte. Bekanntes Konto öffnet beim Start sofort, ohne auf den Server zu warten. „Für dich“ und „Überblick“ zeigen beim Laden keine Nullen mehr. Begonnene Vorschaubild-Downloads laufen zu Ende, die ersten zwölf werden vorab geholt.
- Gemessen (Sekunden erster/zweiter Besuch, großer Bestand, Last 150–320), 0,3 s: Projekt 2,0/0,9, Karte 1,0/0,6, Überblick 1,3/1,0, Jetzt 1,0/1,0. 2 s: Projekt 0,7/0,9, Karte (vorab geholt) 5,0/0,6, Überblick 1,4/0,8, Jetzt 1,1/1,0.
- Karten mit 50 und 200 Anhängen, 2 s: nie geöffnet 7–10 s Platzhalter, alle sichtbaren Bilder nach 19–21 s; zweites Öffnen Inhalt nach 1,0–1,1 s, Bilder nach 11–17 s gemessen (samt Scrollen des Tests), höchstens 3 noch fehlende Downloads. Die Grenze liegt bei vier Server-Anfragen nacheinander zu je 2 s; die Vorschau liefert zudem das Original (Karte 0192C7E4).
- Ersetzt die Angabe „0,5–0,9 s bis zum Anhang-Abschnitt“ vom 23.12.: gemessen war nur die Überschrift.
- Geprüft: macOS-Tests 193, 0 Fehler (Stand `2322d5c`; danach nur `build-for-testing`, der Testlauf hängt beim Start, wenn die DerivedData auf der SSD liegt). `InstantUITests` im Simulator grün. CI (Workflow „App“, Lauf 51544888172 auf `296d221`): TodoCore-Tests und zwei Filter-Jobs grün; „filtering and saving“ durch einen neueren `main`-Push abgebrochen.
- Offen: Größe des Vorschaubild-Speichers unbegrenzt; iPad und Mac nicht angesehen; Installation auf echtem Gerät.
- iOS-Build 103 (Stand `91452ed`) ist archiviert und wartet auf das Upload-Tor. Build 100 nicht mehr hochladen.

## 24.12.2026 – Gespeicherte Filter wie in der Web-App (`5B836055`, f-c8d4efab, PR #174)

- Nach dem Merge von PR 88 gefunden: die PWA speichert seit dem 19.12. auch Zuständigkeit, Meilenstein und Frist; die App ließ sie beim Speichern und Anwenden fallen. Behoben, Hinweistext „werden noch nicht mitgespeichert“ entfernt.
- Tests laufen auf GitHub-Macs (Workflow „App“); vor dem Merge alle grün (Lauf 51519954990), darunter die am 24.12. offen gebliebenen `OverviewFilterUITests` und `OverviewFilterStatesMacTests`.
- Build 102 (iOS und macOS, Stand `62afe75`) ist seit 24.12. auf TestFlight: `VALID`, Gruppe „intern“, deutsches „Was testen“ gesetzt, extern zuweisbar (`READY_FOR_BETA_SUBMISSION`).

## 24.12.2026 – Überblick-Filter gemergt (PR 88, `5B836055`, f-1ec4fe17)

- `origin/main` eingemergt; einziger Konflikt `docs/entscheidungen.md` (beide Einträge behalten). Kein neuer Code, kein Deploy, kein Release.
- Geprüft auf `b18e06f`: TodoCore 947/0 (52 übersprungen), CI „Runner“ grün; iPhone-Simulator nur `testDeletedMilestoneIsNamedAndCanBeRemoved` bis zum Bild (`docs/screenshots/ueberblick-filter-5b836055/merge-b18e06f-iphone-hell-meilenstein-weg.png`).
- Damals offen (übrige `OverviewFilterUITests`, `OverviewFilterStatesMacTests`): inzwischen auf GitHub-Macs grün (Workflow „App“, Lauf 51565033100 auf `main` `a0b9ef6`, enthält `3c0af0e`).

## 24.12.2026 – Agenten-Büro: E2E auf GitHub-Macs, Bild der wartenden Figur (`7BBD6482`, f-916ef955)

- `.github/workflows/office.yml`: `scripts/mac-office-e2e.sh` mit `scripts/fixtures/office-report.json` (echte Meldung, alle Namen und IDs erfunden, Sätze wörtlich). Artefakt `office-mac-pictures`, darin `echt-wartet-hell/dunkel.png` (Figur angeklickt).
- `todolino://office` öffnet das Büro: `testTheWindowOpensAndLeadsIntoTheMainWindow` grün; ohne die Büro-Zeile in `TodoApp.swift` rot („waited for office window from todolino://office“, Actions-Lauf 51519220355). Der echte Klick auf Linos Mac ist offen.
- Das Skript baut mit eigener Bundle-ID (`de.linolaske.todo.officeshots`) und testet auf Deutsch. Lokal gehört DerivedData auf die interne Platte.
- Nebenfund: Die App hat nur deutsche Texte; auf einem englisch eingestellten Gerät erscheinen die Textschlüssel (z. B. `office.state.stuck`).

## 24.12.2026 – Grüne Schrift im Hellen dunkelgrün (`B381F508`)

- Neue Textfarbe `DoneText` (#0C5C30, wie `--ok` der Web-App) für grüne Wörter und Zahlen; Punkte, Häkchen, Flächen, `TileGreen` und Dunkel unverändert. Kontrast vorher/nachher: grau 3,95 → 6,74, creme 3,63 → 6,20.
- Geprüft: `DeviceStyleMacTests` (rot ohne die Änderung) und `DeviceLookUITests/testGreenStatusColours` vorher/nachher. Toddler-Katalog gleich (design-languages PR #1, `1df5151`).
- Build 101 (iOS) enthält auch den Stand von Build 100; Build 100 nicht mehr hochladen.
- Mac-Testläufe: die unsignierte Test-App hängt beim Start, wenn die DerivedData auf der externen SSD liegt (`open()`).

## 24.12.2026 – Icon mit neuem Orange, helle Fassung hellgrau (`37259666`, f-d2e4cda6)

- App-Icon (iPhone, iPad, Mac, Watch) und Anmelde-Logo aus dem Hauptrepo `design/icon/apple`; alle PNG mit Display-P3-Profil, das Logo ist jetzt PNG (1x–3x) statt SVG.
- `scripts/check-icon.py` prüft Profil, Orange und hellen Grund: erst rot (5), dann 0 Fehler.

## 23.12.2026 – Nachbesserung nach der Abnahme (`C5E985D4`)

- Karte: Agent-Block, Verknüpfungen und Ablauf werden mit den übrigen Feldern zugleich geholt; sichtbare Kartenzeilen holen ihren Inhalt vorab (eine Karte zur Zeit, höchstens drei Anfragen, damit der Tipp nicht wartet).
- Anhänge: nur ein kleines Vorschaubild je Bild wird gemerkt (je Konto, beim Abmelden gelöscht), höchstens vier Downloads zugleich, Zeilen entstehen erst beim Sichtbarwerden. Die Originalgröße der Server-Vorschau bleibt offen (Server, Karte 0192C7E4).
- Zähler „Fragen“/„Reviews“ und die Marke sinken beim Tipp; 10 s lang hebt eine ältere Antwort sie nicht wieder an.
- Abmelden löscht den Merkspeicher als Erstes (vorher hinter dem Push-Abbau, der im Simulator hängt; das Hängen selbst besteht weiter).
- Großer Messfall: `TODO_SEED_BIG=1` (1.500 Karten, 900 erledigt, Karten mit 50 und 200 Anhängen), Test `InstantUITests/testCardsWithManyAttachments`.
- Gemessen (Sekunden erster/zweiter Besuch, großer Bestand, Last 260–540), 2 s Verzögerung, vorher → nachher: Überblick 4,7/3,5 → 0,9/1,5, Jetzt 3,6/3,2 → 0,8/0,9. Anhang-Karten: nachher 0,5–0,9 s bis zum Anhang-Abschnitt, Vorschaubilder werden nicht erneut geladen.
- Offen: Projekt und Karte bei 2 s mit großem Bestand sind auf dem Endstand nicht gemessen (Test bricht dort beim Antippen von „Jetzt“ bzw. an der Zeitgrenze ab; Maschine überlastet, interne Platte 13 GB frei).

## 23.12.2026 – Toddler-Farben mit Display P3 (`B381F508`, f-9db01394, f-e86b3e5f), Stand 20:15

- Neue Werte im Asset-Katalog (`display-p3`), neues `StatusAlarm` für gefüllte rote Flächen und Punkte (`Color.asDot`), rote Schrift in `DueOverdue`. Werte, Regeln und gemeldete Kontraste: `docs/entscheidungen.md`. Gilt durch den gemeinsamen Katalog auch für iPad und Mac.
- TestFlight: iOS-Build 99 (Stand `ae6164c`) verarbeitet, interne Gruppe „intern“, extern zuweisbar (nicht zugewiesen, nicht eingereicht), „Was testen“ de-DE gegengelesen, ohne Exportbeschränkung.
- Achtung: Das für iOS-Build 100 (`C5E985D4`) gebaute Archiv ist ohne diese Farben. Vor dessen Upload von `main` mit neuer Nummer neu archivieren.
- Offen: Kontraste entscheidet Lino; Ansehen am echten iPhone.

## 23.12.2026 – Agenten-Büro in der Mac-App (`7BBD6482`, f-b0930e90)

- Eigenes Fenster „Agenten-Büro“: je Platz eine Figur mit Name, Projekt, Karte und Zustand; Klick zeigt die Angaben, „Karte öffnen“ und „Chat öffnen“. Zugang: Menü „Fenster“, Knopf auf „Dieser Mac“, `todolino://office`.
- Daten: `GET /v1/seats` (`TodoCore/Sources/TodoCore/Office.swift`), Ansicht `App/Shared/OfficeView.swift`.
- Tests: `OfficeTests`, `AgentOfficeMacTests`, echter Lauf gegen ein lokales Backend: `scripts/mac-office-e2e.sh <Meldung.json>`.
- Abnahme Runde 2: Der Hinweis zu Plätzen ohne Figur nennt die Zahlen der Kopfzeile. Offen, nicht in der App lösbar: Grenze von 24 Plätzen (Meldung und Server), Menüleisten-Eintrag (todolino-waechter#12).
- TestFlight: Mac-Build 99 am 23.12.2026 hochgeladen, interne Gruppe. PR #162 noch nicht gemergt.
- Abnahme f-b0930e90 (Needs changes) behoben: Dauer ab Zustand, gezählte Plätze erklärt, Claude/Codex an der Figur, Sperrgrund in Worten (auch Schlüsseltext behoben), Ladeansicht und Kontrast, Test für Öffnen des Fensters und Sprung zu Karte und Chat.

## 23.12.2026 – iPhone ohne Laden und Springen (`C5E985D4`, f-486944e5)

- Gemerkte Serverantworten je Server und Konto (`TodoCore/ResponseCache`), jede Ansicht zeigt zuerst den letzten Stand; Nachbarseiten und wartende Karten werden nach dem ersten Abgleich vorgeladen (`App/Shared/AppModel+Instant.swift`).
- Beantwortetes und Entschiedenes verschwindet beim Tipp; zurück nur bei Fehler (mit Meldung und getipptem Text). Ältere Antworten werden verworfen. Abgehakte Karten springen in den Datumslisten nicht zurück.
- Messung mit 30 Projekten, 600 Karten (`scripts/seed-load.py`), erneutes Öffnen bei 2 s Verzögerung, vorher → nachher: Überblick 2,8 → 0,9 s, Jetzt 2,7 → 0,8 s, Projekt 0,9 → 0,9 s, Karte 6,4 → 0,6 s (Grundzeit des Testwerkzeugs ca. 0,5–0,9 s). Beide Antwort-Tests (`InstantUITests`) vorher rot, nachher grün.
- Lauf: `TODO_UITEST_LOAD=1 TODO_TOUR_OUT=<ordner> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/InstantUITests`.
- Unter `TODO_DEBUG_TOKEN` (Testläufe) startet die App mit leerem Merkspeicher.
- Überblick: beim erneuten Öffnen blitzt kein Platzhalter mehr auf (`commandSnapshots`, im Video vor der Korrektur gesehen).
- Karte beim ersten Besuch: vorgeladen sind nur die ersten 8 wartenden Karten; bei den übrigen steht der Titel sofort, Frage und Chat kommen erst mit der Serverantwort.
- Nebenfund (auch auf `main` rot): `LogoutUnsentUITests.testNothingUnsentSignsOutAtOnce`; „Abmelden“ hängt im Simulator in `PushCoordinator.accountWillSignOut`, bevor der Server gefragt wird.
- Offen: echtes Gerät, iPad; Größe des Merkspeichers ist bis zum Abmelden nicht begrenzt; volle UI-Suite nicht komplett gelaufen (betroffene 12 Klassen).

## 23.12.2026 – Teilen-Menü auf iPhone und iPad (`2ED1127F`, f-68796b79)

- Neu: Share-Erweiterung `App/Share/` (Target `Todo-Share`), Ablage und Senden in `TodoCore/ShareBox.swift`, App-Seite `App/Shared/AppModel+Share.swift` und `ShareQueueView.swift` (Hinweiszeile nur, solange etwas nicht gesendet ist). `DuePreset`/`DueFormat`/`Space`/`FlowLayout` liegen jetzt in `App/Shared/SharedBasics.swift`.
- Tests: `TodoCore/Tests/TodoCoreTests/ShareBoxTests.swift`, `App/UITests/ShareMenuUITests.swift` (Safari, ohne Netz, Foto). `scripts/ui-tests.sh` signiert den Simulator-Build jetzt ad hoc.
- Neue Kennungen beim nächsten signierten Archiv: App-ID `de.linolaske.todo.share`, App-Gruppe `group.de.linolaske.todo`.
- Offen: andere Dateiarten (Server), Mac-Erweiterung.
- Nachtrag: UI-Tests 3/3 grün, Mac-Bau grün, PR #163 (CI grün). Bilder: `docs/screenshots/share-menu-2ED1127F/`.
- **TestFlight blockiert:** Build 97 ist reserviert, das Archiv scheitert an der fehlenden App-Gruppe (siehe `docs/entscheidungen.md`). Nächster Schritt: Gruppe im Entwicklerkonto anlegen, dann `TODO_BUILD_NUMBER=97 scripts/testflight-archive.sh`, Upload-Tor, PR #163 mergen.
- Abmelden ohne Ungesendetes (`testNothingUnsentSignsOutAtOnce`) ist auch auf `origin/main` rot (Abnahme 23.12.), also kein Fehler dieser Änderung; gehört in eine eigene Karte.
- Nach der Abnahme (23.12.): Labels, erneuter Dateiversand, Sende- und Leseansicht, Projektwahl bei „abgelehnt“, Kontrast der „Fertig“-Knöpfe.

## 23.12.2026 – „Erledigt“ klappt immer zu und auf (`CB3212DB`, f-3bf5312b)

- Projektseite (Liste): „Erledigte anzeigen“ bestimmt nur noch den Startzustand (`App/Shared/ProjectPage.swift`, `doneToggled`). Ein Wechsel des Schalters gilt wieder.
- Tests: `DisclosureStateMacTests` erst rot (`f008754`, 1 Fehler), auf `dc23922` (mit Geräte-Look) 4/4 grün; `DisclosureStateUITests` (iPhone-Simulator, lokales Backend) 2/2 grün.
- Bilder: `docs/screenshots/completed-fold-CB3212DB/`. PR #159 gemergt (`7b328da`). TestFlight: macOS 98 und iOS 118 enthalten die Korrektur (`docs/TESTFLIGHT.md`).
- 02.01.2027: `DisclosureStateMacTests` auf `main` (`5f7512d`) 4/4 grün. Der erneute iPhone-Lauf kam wegen belegtem Simulator nicht dran; iPhone-Beleg bleibt der Lauf vom 23.12.

## 23.12.2026 – iPhone im Geräte-Look, erster Schritt (`622FE789`, f-c1f56a88)

- Tasten, Abhak-Tasten, Sprechtaste mit Tagesanzeige, System-Leiste (Suche als Such-Tab, klein beim Scrollen), eigene Symbole, Haptik in `Theme.swift`; Akzent Orange, Status als Ampel, Hellgrau/Creme/Dunkel; Seitentitel in Doto. Entscheidungen: `docs/entscheidungen.md`.
- Tests: `DayProgressTests`, `DisplayFontTests`, `DeviceStyleMacTests`, `DeviceBarUITests` und `DeviceLookUITests` (echtes lokales Backend; Bilder im Ergebnisbündel). Jeweils zuerst rot, außer `DeviceLookUITests` (nach dem Bau als Durchlauf ergänzt).
- TestFlight **noch nicht**: erst sieht Lino die Bilder an der Karte.
- Offen: Bei der größten Textgröße wird bei einem sehr langen Projektnamen die vierte Zeile halb abgeschnitten (`ProjectPage.header`). Vorschlag `.layoutPriority(1)` am Titelfeld, noch nicht geprüft.
- Offen: echtes Gerät (Haptik), iPad, Aufnahme-Vollbild und die Neugestaltung von Für dich/Board/Aufgabe (nicht im ersten Schritt), Akzentwahl aus dem Konto.

## 22.12.2026 – Mac-App Paket 5: notarisierter Wächter, ein Takt, eine Mitteilung (`3DC6164F`, f-ed1d4a40)

- Code liegt in `todolino-waechter` (PR 11) und `orchestrator` (PR 3), beide noch nicht gemergt; dieses Repo hält nur den Stand.
- Nachforderung nach der Abnahme (f-665b387d): Ein voller Lauf hält die schnellen Prüfungen nicht mehr auf; je Art läuft höchstens einer. `melde` schreibt unter Sperre. Anzeigename „Todolino Wächter“.
- Gebaut und geprüft: Build 52 als `~/Downloads/Todolino-Waechter-52.dmg` (Commit `b04b1f3`, „Notarized Developer ID“, App und DMG angenommen). Erststart mit Download-Kennzeichen: macOS fragte einmal nach, dann lief die App. Bei geladenen launchd-Jobs startete sie in 3 Minuten keine Prüfung. Probe neben einem echten vollen launchd-Lauf: die schnellen Prüfungen liefen weiter. Ein Testereignis ergab eine Mitteilung. Bild (gezeichnet, kein Bildschirmfoto): `docs/screenshots/mac-release/summary-light.png` (dunkel: `summary-dark.png`).
- Offen: Lino installiert die App; Merge von PR 3 und PR 11; Abschalten der zwei launchd-Jobs nur mit Linos Okay (`todolino-waechter/scripts/retire-launchd.sh --apply`).

## 22.12.2026 – Löschen nur nach Rückfrage (`0149A439`, f-0314810d)

- Projekt (Seitenleiste, Menü „Mehr“) und Aufgabe (Wischen, Liste, Board, Aufgabenfenster, VoiceOver-Aktion) fragen vor dem Löschen: `App/Shared/DeleteConfirmation.swift`.
- Tests: `DeleteConfirmationUITests` (6 Wege, hell und dunkel, echtes lokales Backend; erst rot: 5 Wege löschen ohne Frage, 1 ohne die gemeinsame Frage), `DeleteConfirmationMacTests` (2). Bilder: `docs/screenshots/delete-confirm-0149A439/`.
- Mac-Bild `mac.png` (hell und dunkel, 23.12.): die ausgelieferte `DeleteConfirmation.swift` mit Platzhalter-Modell per `swiftc` übersetzt und offscreen gerendert, nicht aus der laufenden App; das System-Glas wird offscreen nicht gezeichnet und ist durch eine schlichte Fensterfarbe ersetzt.
- Achtung beim Testen: der Server hat kein `GET /v1/projects/{id}` und `/v1/tasks/{id}` (immer 404); Vorhandensein über die Listen prüfen.
- TestFlight: enthalten in 0.1.1 (96), hochgeladen, Gruppe „intern“, „Was testen“ ergänzt. Build 95 entfällt. Ungeprüft: iPad, echtes Gerät. Mac-Build mit der Rückfrage noch nicht hochgeladen.
- Nebenfunde (nicht geändert): Nach „Projekt löschen“ über das Menü „Mehr“ springt das iPhone auf „Für dich“ statt in die Projektliste; im Aufgabenfenster ist der Projektname oben abgeschnitten.

## 22.12.2026 – Testserver der Mac-Läufe nur an einer Stelle (`C9CF07AF`, f-79a0edd5)

- `scripts/lib/test-server.sh` startet und stoppt den Wegwerf-Server für `mac-{window,push,foryou,link-shots,link-handover}*.sh`. `mac-review-files-e2e.sh` entfällt: `scripts/mac-window-e2e.sh --review-files <App>`.
- Vorher/nachher gleich (Backend aus todo `d2ba0f1c`, ein Debug-Build): push 14 Zustellungen + 2 Kaltstarts/0 Fehler, foryou 22 Bilder/0 Fehler, link-shots 18 Bilder, link-handover 5 Schritte OK, review-files 5 Dateien. window schlägt vorher wie nachher mit denselben 10 Meldungen fehl (dunkle Seitenleiste `#6C6C6E`), offen.
- Die zwei Link-Läufe nie gleichzeitig: beide benutzen die App-Kennung `de.linolaske.todo.linkshots`.
## 24.12.2026 – `1EFDA6B6` gegen `main` geprüft (f-10302caf)

- Nichts zu bauen: alle vier Stellen nutzen weiter `DuePreset`; Build 96 ist für iOS und macOS auf TestFlight.
- Lauf auf heutigem `main` (nach der Abnahme): `DuePresetsEverywhereUITests` 1/1, alle vier Stellen hell und dunkel, jede Wahl nach Neustart am Task. Bilder: `orchestrator/runtime/nachweise/todolino-apple-96/f-10302caf/`.

## 22.12.2026 – Fälligkeits-Vorwahlen nur einmal (`1EFDA6B6`, f-6dd0944d)

- `DuePreset` (`Theme.swift`) ist die einzige Liste; Dialog, Kontextmenü, Aufgabenfenster und Schnell-Hinzufügen bauen daraus. Neu sichtbar: „Nächste Woche“ beim Schnell-Hinzufügen, Chips brechen um.
- Tests: `QuickAddDuePresetsMacTests` (rot 3b25b7b), `QuickAddPreviewUITests/testNextWeekPreset` (rot f0a0da5; Durchlauf bis „Demnächst“, hell, dunkel, größte Schrift).
- PR #147 gemergt (`7c9e797`), Buildnummer 94 über PR #151. Mac-Suite 163/0, iPhone-Schnell-Hinzufügen 4/4.
- TestFlight 0.1.1 (94), iOS und macOS aus `d7feecc`: archiviert, **noch nicht hochgeladen** (Bildsichtung Brain offen). Danach `orchestrator/runtime/nachweise/todolino-apple-94/upload-befehl.sh`.
- Abnahme-Befunde B1–B4 behoben: gewählter Chip gefüllt und als ausgewählt angesagt, sonntags nur eine Markierung, eigene Uhrzeit sichtbar, Kalender am iPhone als Blatt. Mac-Suite 168/0, iPhone-UI-Tests Schnell-Hinzufügen 5/5.

## 22.12.2026 – Abmelden fragt bei ungesendeten Änderungen (`0B4637C0`, f-51802a6d)

- Avatar-Menü, Einstellungen, Mac-Einstellungsfenster und „diese Sitzung“ rufen `requestLogout`; Rückfrage `App/Shared/LogoutQuestion.swift`. Abgelaufene Sitzung unverändert.
- `AccountSwitchTests` (macOS, 30): neuer Test rot in `4783627`, dann grün. E2E `App/UITests/LogoutUnsentUITests.swift` über `scripts/ui-tests.sh` (Proxy-Regel `mutations`).
- PR #146 in `main` (`196c7cb`). TestFlight-Build 94 ist überholt (enthält B1–B3, **nicht hochladen**); Nachfolger ist Build 96: iOS seit 22.12. auf TestFlight (VALID, interne Gruppe, extern READY_FOR_BETA_SUBMISSION, „Was testen“ de-DE gesetzt). Mac 96 seit 23.12. auf TestFlight (VALID, interne Gruppe, extern READY_FOR_BETA_SUBMISSION, „Was testen“ de-DE gesetzt und zurückgelesen).
- Nicht angesehen: iPad, Mac-Fenster.
- Mac-Tests nur mit `-derivedDataPath` auf der internen Platte: von der externen Platte hing der Test-Host beim Laden. `INFOPLIST_KEY_LSBackgroundOnly=YES` hält ihn unsichtbar.

## 22.12.2026 – Neues Logo B2 (`AB57FEDE`, f-c052435c)

- App-Symbol aus `App/Icon/Assets.xcassets` (ein Bild je Größe, bis 64 px einreihig), Logo auf dem Anmeldebildschirm. Quelle: Hauptrepo `design/icon/apple`; das Icon-Composer-Paket ist entfernt.
- `scripts/check-icon.py` rot (774d034), dann 0 Fehler; iOS- und Mac-Build ok; Home-Bildschirm und Anmeldung im Simulator hell/dunkel angesehen.
- PR #144 gemergt. TestFlight 0.1.1 (93) aus `d49a2b4` am 22.12. über das Upload-Tor hochgeladen (iOS und macOS). iOS und macOS in der Gruppe „intern“, „Was testen“ `de-DE` gesetzt und zurückgelesen.
- Offen: echtes Gerät, Watch-Oberfläche.

## 22.12.2026 – Konzept Teilen-Menü (`2ED1127F`, f-94eb8567)

- Konzept-PDF (11 Seiten, 10 für Lino und 1 für Agenten, Mockups iPhone/iPad/Mac, hell und dunkel): `docs/concepts/share-menu/concept.pdf`; Quelle `concept.typ` und `mockups/render.py`. Kein App-Code, kein Test, kein TestFlight.
- Wartet auf Linos Entscheidung (drei Fragen auf Seite 1). Ungeprüft: Verhalten der Mail-App am Gerät, HIG-Prüfung durch eine zweite Person.

## 22.12.2026 – Assistenten-Konten in den Einstellungen (`5EFACBBD`, f-170164d3)

- Server-Administratoren sehen unter Einstellungen den Abschnitt „Assistent“: Konten mit Zugang, „Konto eintragen“, „Entfernen“; Ladefehler mit „Erneut laden“. Kern `TodoCore/AssistantAccounts.swift`, Oberfläche `AssistantAccountsSection.swift` (iPhone, iPad, Mac).
- Tests: `AssistantAccountsTests` (4, erst rot in ac66920), `AssistantAccountsUITests` (3, hell und dunkel, echtes lokales Backend über `scripts/ui-tests-assignments.sh` mit `TODO_ASSIGN_ONLY=AssistantAccountsUITests`).
- Geprüft auf `34982f3`: TodoCore 922 Tests, 52 übersprungen, 0 Fehler; `DeployCompareMacTests` 10/0 (ad hoc signiert); CI „Runner“ grün. Mac-, iPad-Ansicht nicht angesehen. TestFlight-Build 90 archiviert, Upload wartet auf die Bildsichtung.
- Lokal nötig: ein Backend-Binary ab 07.12. (`TODO_BACKEND_BIN`); der Haupt-Checkout steht auf 03.12. und kennt den Assistenten nicht.

Nachtrag (Abnahme f-170164d3, Befund 3): Während des Ladens und nach „Erneut laden“ stehen Überschrift und Platzhalterzeilen; die Konten laden neben den übrigen Einstellungen. UI-Tests 5/5 hell und dunkel. Auf einem Server ohne Assistenten verschwindet der Platzhalter nach der Antwort wieder (nur Administratoren).

## 20.12.2026 – Nachbesserung nach Abnahme (7BB1167B, 6A354909, f-5d5e620f)
- Rollenanfrage: „vergeben“ gefüllt mit `onBrand`-Schrift (hell 5,7 : 1, dunkel 6,3 : 1), „Ablehnen“ grau mit Textfarbe (15,9 bzw. 9,9 : 1); bei größter Schrift abgerundete Flächen in voller Breite statt Oval. Hinweis „nicht mehr offen“ sagt, dass die Anfrage entschieden oder hinfällig ist. Neuer Test für die größte Schrift.
- `test1cHandoverHasTheSameGapAboveAndBelow`: Ursache war der Test. Seit „Mit dem Brain sprechen“ auf der Fragekarte steht, maß er an dessen Trennlinie vorbei bis zu „Ja“. Bis zur Linie sind die Abstände gleich (27,7/27,7 und 51,3/51,3 Punkte).
- `testRealCallShowsTheServersReason` läuft mit `TODO_UITEST_PHONE=1` (Zustimmung ablehnen, Karte zeigt den Grund des Servers).
- Läufe auf 1160e13 (Backend aus todo `main`, lokal): Mac 160/0, TodoCore 904/0 (52 übersprungen), iOS-UI grün: RoleAsk 3/3, Brain 8/8, PhoneEntry/PhoneEntryLive/DisclosureState 9/9, PhoneCall/LabelManagement/PushGrouping 14/14, AttachmentViewer 12/12, DeployAllowList/QuestionLink 8/8, OverviewFilter 6/6, Pipeline (einzeln wiederholt), Sidebar und ChatForYou (je Test einzeln, frische Testdaten). Unter Rechnerlast über 200 liefen Abfragen in Zeitüberschreitungen (Brain, Pipeline); im Wiederholungslauf grün.
- Einheitlicher Lauf auf Stand 6055c8e (App-Code identisch mit Build 88 / 818999f; Backend todo `main` 9914bd4d, lokal; 22.12. nachts): AttachmentViewer 12/12, PhoneCall/LabelManagement/PushGrouping 14/14, IncomingCall mit `TODO_UITEST_PHONE=1` 8/8 (0 übersprungen, auch `testRealCallShowsTheServersReason`: der Test verschiebt in den Ruhezeiten des Servers die Ruhezeit des Kontos), Zuweisungen hell 12/12 (`test1c` grün, Abstände 27,7/28,3 und 51,3/52,3 bzw. 51,7/51,7 Punkte), RoleAsk 3/3. Die 28 `DeployCompareUITests` brauchen `E2E_SFTP_IMAGE=atmoz/sftp:latest`, `DOCKER_DEFAULT_PLATFORM=linux/amd64` und rund 190 s je Test (~90 Minuten); die Container starten, die ersten drei Läufe waren grün/Wiederholung, der Gesamtlauf steht aus.
- Auf dem Stand 6055c8e noch nicht gelaufen (Brain soll Ausschlüsse entscheiden oder Zeit geben): Zuweisungen dunkel, Kontowechsel, Auswahl-Editor, NowBlock, PlanControls, Geruest, Push*-Gruppen, Recurrence, TabSwitch, ReviewNoteLock, TodoUITests, IncomingCall ohne PHONE, ChatTab, DeletionBundle, ConfirmationOrder, ServerE2E-Helfer, Assistant, iPad, Touren, `DeployCompareUITests`. Aufrufe: `scripts/ui-tests.sh`, `ui-tests-assignments.sh`/`-selection.sh` nehmen eine Testliste (`TODO_ASSIGN_ONLY`, `TODO_SELECTION_ONLY`); dieselben Klassen waren auf 1160e13 grün (siehe oben).
- TestFlight: Build 88 (Stand 818999f, enthält den Kontrast) ist archiviert (`/private/tmp/todolino-tf-rollen88`), noch **nicht hochgeladen**: Das Upload-Tor wartet auf die Bildsichtung des Brain; danach `runtime/nachweise/todolino-apple-rollen/upload-befehl-88.sh`, „Was testen“ per `asc` setzen und zurücklesen.

## 21.12.2026 – Ereigniszeilen: „erledigt“ nur einmal (Abnahme f-d2bc91db, Befund 1)

- Bei einer erledigten Karte zählt nur ihr neuester Statuswechsel als „hat die Karte erledigt“; Übernehmen und Ins-Review-Geben erscheinen nicht mehr so. Test zuerst rot (2 Fehler), dann grün (`ChatEventsTests`, 10 Tests); TodoCore 914 Tests grün. Der Seed `CHAT` schreibt jetzt den Ablauf Übernehmen, Review, Annehmen und eine neuere Nachricht; `testEventsLight/Dark` prüfen genau drei Zeilen. Bilder neu in `docs/screenshots/ereigniszeilen/`.
- Die PWA (`web/src/lib/chat.ts`) hat denselben Fehler und ist nicht Teil dieses Auftrags (Hinweis ans Brain).

## 22.12.2026 – `#` im Assistenten-Feld, Nachforderung (`67DE135B`, f-b50fc8e6)

- Die Kartenvorschläge gab es im Assistenten schon seit Chat 10b (07.12., `ChatPickList`, dieselbe Liste wie im Projekt-Chat); keine zweite Lösung. Dazu: Kennungen der Vorschläge bleiben erhalten (PR #127).
- Abnahme-Nachforderung: (1) Nach der Auswahl zeigt das Feld nur `#Titel`; die Kennung bleibt unsichtbar und geht beim Senden mit (`ChatRefs.shown/expand/collapse`, `picks` im Chat und `draftRefs` im Assistenten). Gilt auch für den Projekt-Chat (`@Name` ebenso). Die PWA setzt weiter den rohen Text ein; das Brain entscheidet über ihren Teil. (2) Die Liste scrollt ab etwa viereinhalb Zeilen und lässt das Feld erreichbar. (3) Ohne Treffer steht „Keine passende Karte“ / „Keine passende Person“. Außerdem: der Hinweis im Feld „Weitere Frage …“ nennt wieder `#`.
- Nachprüfung 1: Verweis bleibt auch bei „Titel?“, „Titel.“, „(#Titel)“ (nur Buchstabe/Ziffer direkt davor oder dahinter zählt nicht); wenige Karten geben eine kurze Liste (gemessene Höhe statt ViewThatFits); zwei Karten mit gleichem Titel erscheinen als „#Titel“ und „#Titel (2)“ und bleiben getrennt (`ChatRefs.uniqueShown`). Tests rot (UI: Liste 222 pt, „?“-Verweis fehlte; Kern: Kompilierfehler), dann grün: `testPunctuationAndSameTitles*`, `testCardSuggestions*` (Liste < 190 pt), `testManyCards*`, ChatTab `testLight`/`testMessagesDark`, `swift test` 920 Tests. Neue Bilder `…-karten-1-liste` (3 Karten) und `-7/-8-fragezeichen`.
- Tests: `ChatTests` rot (Kompilierfehler, Funktionen fehlten), dann grün; UI `testCardSuggestions*` (Feld zeigt nur den Titel) und `testManyCardsAndNoMatch*` (8 Karten, scrollt, kein Treffer) rot, dann grün gegen den echten Server; `swift test` in TodoCore 918 Tests grün; `ChatTabUITests/testLight` und `testMessagesDark` grün. Bilder: `docs/screenshots/assistant-hash-67DE135B/` (hell und dunkel, iPhone).
- Nicht geprüft: iPad, Mac, VoiceOver und große Schrift am Gerät.

## 21.12.2026 – Ereigniszeilen im Projekt-Chat (`35024EC5`, f-d2bc91db)

- Zwischen den Nachrichten des Projekt-Chats stehen Zeilen „… hat ein Review angefragt / eine Rückfrage gestellt / die Karte erledigt: #Titel“ (wie die PWA, Logik `ChatEvents`, Quelle `GET /v1/activity`).
- Test zuerst rot (`ChatEventsTests`, 8 Tests, Zeilen `nil`), dann grün; `ChatTabUITests/testEventsLight` und `testEventsDark` gegen den echten Server (Seed CHAT um Review und erledigte Karte erweitert), Bilder in `docs/screenshots/ereigniszeilen/`. TodoCore: 912 Tests grün.

## 20.12.2026 – iOS-UI-Tests auf aktuellem main (6A354909) und Build 84 in TestFlight (f-5d5e620f)
- Lauf über `scripts/ui-tests.sh` in Blöcken gegen das lokale Backend aus todo `main` mit PR #225. Stand nach allen Blöcken: 238 verschiedene Tests, 192 grün, 45 übersprungen (iPad, Bilder-Touren, Assistant mit Runner u. a.), 1 rot. Dazu Zuweisungen (hell), Kontowechsel (hell, dunkel) und Auswahl-Editor (hell, alle grün; dunkel abgebrochen) über die Zusatzskripte. Nicht gelaufen: `DeployCompareUITests` (28, braucht SFTP-Umgebung).
- Behoben: zwei veraltete bzw. zu frühe Prüfungen (`PushGroupingUITests`, `QuestionLinkUITests`); der Sprung zur Rollenanfrage bei laufender App (#121).
- Rot (nicht behoben, Karte bleibt offen): `AssignmentUITests.test1cHandoverHasTheSameGapAboveAndBelow`, auch auf der Aufgabenkarte; vermutlich liegt seit „Mit dem Brain sprechen“ ein Knopf zwischen „Weitergeben“ und den Antworten (nicht nachgewiesen).
- Offen: `IncomingCallUITests.testRealCallShowsTheServersReason` wird übersprungen (Server ab 1.96.0 legt ohne Sprachfunktion keinen Anruf an; mit Sprachfunktion öffnet sich das Gespräch statt der Karte, dafür gibt es noch keinen Ablauf).
- Unter hoher Rechnerlast hängen auf frischen Simulatoren gelegentlich die Mitteilungsabfragen (`PushAccountUITests`, erste Tests); im Wiederholungslauf grün.
- Build 84 (nur iOS, `e9c4c83`) in TestFlight: `VALID`, Gruppe „intern“ im Test, für externe Gruppen zuweisbar, „Was testen“ (de-DE) gesetzt und zurückgelesen.

## 20.12.2026 – Rollenanfragen in „Für dich“ mit Sprung aus der Mitteilung (7BB1167B, f-5d5e620f)
- `App/Shared/RoleAskSection.swift` (neu), `TodoCore/RoleAsk.swift`: offene Anfragen (`GET /v1/me/role-requests`) stehen in „Für mich“, „vergeben“/„Ablehnen“ direkt dort, Zähler zählt mit. Tipp auf die Mitteilung `TODO_ROLE_REQUEST` scrollt zur Anfrage und umrandet sie; ist sie nicht mehr offen, kommt ein Hinweis.
- Server: PR #225 gemergt (`dee6f255`, `RoleAsk.id`), kein Deploy. Ohne neuen Server-Stand führt der Tipp zur ersten offenen Anfrage des Projekts.
- `RoleAskUITests` (`TODO_UITEST_SEEDS=ROLEASK`): rot ohne Umsetzung (`83d9fb4`, 0/2), grün 2/2. Dabei behoben: die Karte zeigte `role.comment` statt „Kommentieren“.

- Nachbesserung: Lief die App beim Tipp schon, überholte das parallele Neuladen der Liste den Sprung (kein Rahmen, Sprungziel blieb liegen). Eine überholte Ladung antwortet jetzt mit dem neueren Stand; `RoleAskUITests` prüft den Rahmen kalt und warm (vorher warm rot, danach 2/2).

## 20.12.2026 – Build 82 (iOS) in TestFlight, PR #117 gemergt (92516C58, f-5fc084fa)
- Upload 01:36 („Upload succeeded“), App Store Connect `b9e4198c-8ed2-44fb-b23d-f4fe5939c033`, Stand `VALID`; „Was testen“ (de-DE) gesetzt und zurückgelesen (⚠ als „Warnzeichen“, Apple lehnt das Zeichen ab).
- PR #117 gemergt (`8f85b4c`), CI auf main grün. Nur iOS, kein Server-Deploy.

## 19.12.2026 – Abnahme-Befunde zu wartenden Deploys (92516C58, `bb732bc`)
- Reiter „Für dich“ zählt alles (⚠ solange etwas blockiert); Vorschau nennt Ziel, Test/Prod, Projekt, Karten; „läuft“ wird alle 3 s nachgefragt; Sperrhinweis sagt „Antippen zum Prüfen“; Tastatur verdeckt „Ablehnen“ nicht mehr.
- Grün: TodoCore 899 (52 übersprungen), `testWaitingDeploys` hell/dunkel, dazu Prod, FolderDelete, OwnOldState, Fetch, ChoiceAndDelete, Diff, PushTap (hell), Mac `build-for-testing`.
- Bekannt, unabhängig von der Änderung: Der erste Deploy-UI-Test eines Laufs scheitert manchmal am Menü „Mehr“ (Kaltstart); im zweiten Lauf grün.

## 19.12.2026 – Wartende Deploys im Überblick mit Zähler, bestätigen und ablehnen (92516C58, f-6cf94bea)
- `App/Shared/WaitingDeploys.swift`: Abschnitt auf „Für dich“, „Überblick“, „Jetzt“; Zähler am Reiter „Für dich“, ruhige Zahl mit Papierflieger am Projekt. `DeployPlanView`: „Ablehnen …“ mit freiwilligem Grund (Kommentar an der Karte), Bestätigen ab Bearbeiten-Recht. Löst den offenen Punkt aus 5BD05C0D.
- Test zuerst rot (`WaitingDeployTests`, `testWaitingDeploysLight`). Grün: TodoCore 898 (52 übersprungen), `testWaitingDeploysLight`/`Dark` gegen echtes lokales Backend (mainRepo `76a10bc1`, `TODO_DEPLOY_UI_TEST=testWaitingDeploysLight scripts/deploy-ui-e2e.sh`), Mac `build-for-testing`. Mac-Tests nicht ausgeführt (keine Fenster auf dem Mac).
- Für den E2E-Lauf `E2E_SFTP_IMAGE=atmoz/sftp:latest` (das Alpine-Image stirbt unter Emulation).

## 19.12.2026 – Tipp auf die Deploy-Mitteilung öffnet den wartenden Plan (5BD05C0D, f-3adb771f)
- Ziel `.deployPlan` in `TodoCore/Push.swift` (auch für die Erinnerung, gleiche Nutzlast); `ProjectPage` öffnet das Deploy-Blatt direkt auf der Vorschau, zurück geht es zu den Zielen. Überholte Pläne zeigen keinen Ausführen-Knopf mehr.
- Test zuerst rot (`PushTests`: `PushLink` ohne `deployPlan`). E2E: `TODO_DEPLOY_UI_TEST=testPushTapOpensTheWaitingPlanWideDark scripts/deploy-ui-e2e.sh`.
- Falle: `atmoz/sftp` gibt es nur für amd64, sein sshd stirbt unter der Emulation von Colima. Für den Lauf ein natives arm64-Image mit denselben Skripten gebaut und per `docker`-Wrapper untergeschoben.
- TestFlight: Build 80 (iOS und Mac, Stand `80a2993`) ist archiviert, aber **nicht hochgeladen**: Das Upload-Tor wartet auf die Bildsichtung des Brain. Dann `orchestrator/runtime/nachweise/todolino-apple-80/upload-befehl.sh` (Archive in `/private/tmp/todolino-tf-80`), danach „Was testen“ aus `was-testen.txt` per `asc` setzen und zurücklesen.
- Offen (vorhanden, nicht Teil der Karte): Die App zeigt „Ausführen“ nur mit manage, der Server erlaubt seit deploy.yaml 1.13.0 edit; „Ablehnen“ gibt es in der App nicht.

## 18.12.2026 – „Runner installieren“ auf „Dieser Mac“ (1B8250E4, f-c0b1a5cf)
- Lino (18.12.): Die Runner-Installation per Oberfläche gehört noch in Paket 4.
- „Todolino Wächter“ bringt den Runner mit (`Contents/Helpers/todo-runner`, gebaut aus `TodoRunner`) und installiert ihn auf Knopfdruck nach `~/.local/bin`; ein vorhandener bleibt unangetastet. Die App zeigt „Der Runner fehlt noch“ mit „Runner installieren“; ohne mitgelieferten Runner bleibt die Anleitung.
- Geprüft: Tests zuerst rot; `ThisMacPageMacTests` 23, WaechterKern 143, TodoCore 891, Runner 201. Ende zu Ende gegen den Server von origin/main: ohne Runner, ungekoppelt → installieren, koppeln, Ordner, erster Auftrag, Abbruch, Freigabe entfernen, Entkoppeln, alles per Klick.
- Fehlt der Runner, zeigt die Seite nur Kopf, Band und Knopf (Befund der Selbstprüfung; Mac-Suite 158 grün).
- Nicht per Oberfläche: der Wächter selbst (Paket 5, siehe oben: notarisiertes DMG) und das Aktualisieren von Wächter und Runner.
- Ausgeliefert: PR #114 und todolino-waechter PR #10 gemergt, TestFlight macOS 0.1.1 (78).
- Falle: Der Ende-zu-Ende-Test braucht einen aktuellen Server. Ein alter Build ohne die Widerruf-Route antwortet 404, die App wertet das als „schon entfernt“, und die Liste bleibt stehen.
- TestFlight macOS 0.1.1 (79) enthält auch den Fix für „Nur ansehen“. Offen zu Linos Maßstab vom 3.12.: Der Wächter selbst lässt sich nur per Terminal installieren (Paket 5, Karte 3DC6164F). Ein Wächter ohne eingebauten Runner oder ein älterer zeigt „Der Runner hat ein Problem“ statt des Knopfs.

## 18.12.2026 – Aufräumen: Lease-Schleife und Meta-Zeile nur einmal (224C30DA, 6A354909, f-166cf6f8)
- Runner: `LeaseKeeper` (`keep`, `supervise`) ersetzt je zwei Kopien in `VoiceWorker` und `AssistantWorker`; Verhalten gleich. Test zuerst rot (Typ fehlte), dann `swift test` in `TodoRunner` 198 Tests grün.
- App: `TaskMetaLine` ersetzt die Meta-Zeilen in `TaskRow` und `BoardCard`; Code unverändert verschoben. `TaskMetaLineMacTests` (rot, dann grün, jetzt auch Fälligkeit und Liste/Board), Todo-macOS 157 Tests grün, Todo-iOS Build grün.
- Abnahme-Nachforderung: `MetaLineRealMacTests` rendert die echte `TaskRow` und `BoardCard` (volle, leere, erledigte Aufgabe; hell/dunkel; normale und größte Schrift) auf Stand 181a293 und nach dem Umbau: alle 8 Bildpaare pixelgleich (`docs/screenshots/meta-zeile/vorher-*.png`, `nachher-*.png`). Aufruf: `TEST_RUNNER_TODO_TOUR_OUT=<Ordner> TEST_RUNNER_TODO_META_PREFIX=vorher|nachher xcodebuild test … -only-testing:Todo-macOS-Tests/MetaLineRealMacTests ENABLE_APP_SANDBOX=NO`. Ohne Unteraufgaben im Bild (Zähler ist nicht von außen setzbar).
- Runner: je Worker neue Tests „Frist abgelaufen“ (und „Server weg vor der Frist“), auf 181a293 und nach dem Umbau grün; 201 Tests. Abbruch gibt es nur beim Assistenten (schon getestet).
- Beschriftete Vergleichsbilder (links vorher, rechts nachher, „Hier prüfen“): `docs/screenshots/meta-zeile-vergleich/` (8 Stück).
- iOS-UI-Tests nicht gelaufen: kein aktueller Backend-Build auf dieser Maschine (Hauptrepo 35 Commits hinter origin/main); Ersatz sind die pixelgleichen Renders der echten Ansichten.

## 18.12.2026 – VoiceOver sagt die Reiter-Zahl wie die Web-App (A3A7ACFA, f-a9326835)

- „Für dich“: „n warten auf dich“ (bei blockierenden „, davon m blockierend“), „Projekte“: „n neu“. Ab iOS 18 über die Tab-API, iOS 17 unverändert. Sichtbar ändert sich nichts.
- Test zuerst rot (`b0ebde7`, „2 Objekte“), dann grün (`cb56d0f`, `ChatForYouUITests` hell/dunkel, `SidebarAttentionUITests` hell/dunkel).
- Nicht geprüft: VoiceOver am echten Gerät, iPad, iOS 17 (kein Simulator da).

## 17.12.2026 – Vier Chat-Lücken zur Web-App (135EF4F8, E98B659A, BD823DC0, 6086C2C7, f-4250ec25)

- Zähler: „Für dich“ zählt Gespräche mit, der Reiter „Projekte“ zeigt „n neu“.
- `#`-Verweis auf eine Karte ohne Leserecht: „Karte ohne Zugriff“, ohne Titel und Link.
- VoiceOver sagt neue Nachrichten in offenen Gesprächen an (Chat-Reiter und Kartenfenster).
- Rückweg aus früheren Assistent-Gesprächen: „‹ Zurück zum Gespräch“. Auf dem iPhone entfällt in „Frühere Gespräche“ der Titel „Assistent“ (er wurde zu „Assi…“ gekürzt).
- Test zuerst rot (`27d244b`), dann je Karte ein Fix (`8ed5ebd`, `9271c7d`, `90734d5`, `cfbd767`).
- Nicht geprüft: VoiceOver am echten Gerät, iPad.

## 17.12.2026 – Bedienungshilfen: Aufklapper-Zustand und größte Schrift (C98E4DD3, 152847DF, f-dbf2bcf3)

- C98E4DD3: „Erledigt“ (Projektseite) und „Aktivität“ (Kartenfenster) melden VoiceOver „ausgeklappt“/„eingeklappt“ (vorhandene Texte `now.block.*`). Test zuerst rot (`0f3da3a` Mac, `DisclosureStateMacTests`), dann grün (`992e92f`); iPhone `DisclosureStateUITests` ebenfalls ohne Fix rot, mit Fix grün.
- 152847DF: Ursache war die Anruf-Leiste, die bei größter Schrift „Filter und Etiketten“ verdeckte. Ihre Schrift wächst jetzt nur bis `accessibility1` (Entscheidung 17.12.). `PlanControlsUITests` zuerst rot, dann grün (prüft Überdeckung und Antippen).
- Geprüft: TodoCore 885/0 (52 übersprungen), Mac 145/0, Runner 195/0, iPhone-UI 72 Tests der betroffenen Klassen, 23 übersprungen, 0 Fehler (nicht die volle UI-Suite).
- Gemergt (PR #104, `296c52a`), TestFlight 0.1.1 (75) iOS und macOS hochgeladen.
- Nicht geprüft: VoiceOver-Ansage am echten Gerät, iPad.
- Offen (Hinweis Brain): „Filter und Etiketten“ zeigt als große Überschrift „Labels“ statt „Etiketten“.
- Nebenbefund, nicht geändert: Steht „Erledigte anzeigen“ an (Standard), ist der Abschnitt immer offen und der Klappknopf „Erledigt“ bewirkt nichts.

## 17.12.2026 – Keine Schlüsselbund-Abfragen mehr durch Agenten-Builds (162EDA41, f-b69e3867)

- Debug-Mac-App: Sitzung nur im Speicher (`SessionStores.forServer`); nach jedem Neustart der Debug-App neu anmelden. Release/TestFlight und iOS unverändert.
- Runner: Debug-Build nimmt Datei-Secrets (`defaultSecretStore`), `realKeychainRoundTrip` läuft nur auf GitHub.
- Test zuerst rot: `SessionStoreTests.testTheAppNeverBuildsAKeychainStoreItself` (AppModel, PushDelegate).
- Nicht geprüft: Linos Bestätigung am Bildschirm, dass kein Dialog mehr kommt.

## 17.12.2026 – Aufräumen und eine Fehler-Zuordnung im Runner (DB61795D, 7755AFE4, f-e0c116fc)

- Entfernt: `visibleTasks`, `planExpanded`, `inboxCount`, `associatedDomainPlaceholder` (samt veraltetem TODO), `resumePrompt` und 24 Texte aus `Localizable.xcstrings` (`attachment.replaced` erst nach dem Merge: PR #86 hatte seine einzige Verwendung entfernt). Vorher je Name gesucht, auch zusammengesetzt.
- `RunnerServerError(status:reason:)` ersetzt die zwei Kopien in `RunnerServer.swift` und `Voice/VoiceServer.swift`; Verhalten unverändert (Tabellentest beider Wege, vorher und nachher grün).

## 16.12.2026 – Eine Nachrichten-Darstellung für Kartenfenster und Chat (`76AB13D0`, f-0e22d4f8)

- `ChatMessageContent` (Text mit Verweisen oder Dateiliste) zeichnet den Inhalt im Kartenfenster, im Chat und in der Zeile „wird gesendet“. Blasen, Namen und Zeiten bleiben je Ansicht.
- Sichtbar sind nur die zwei Lücken der Karte: Kartenfenster zeigt `#`/`@` als Chips, der Chat zeigt Datei-Nachrichten. Beim Senden stehen keine Rohkürzel mehr.
- Zuerst rot (`272a79f`), dann grün (`06b8179`). Bilder vorher/nachher: `docs/screenshots/nachrichten/`; die 24 Mac-Zustandsbilder unterscheiden sich nur in Uhrzeiten.
- Geprüft: TodoCore 882/0 (52 übersprungen), Mac 142/0, iPhone-UI Chat (6/0), Todo und Push (32 grün, 8 übersprungen, 1 Wackler im zweiten Lauf grün), ChatForYou je Test mit frischem Stand. Volle iPhone-UI-Suite nicht gefahren.

## 16.12.2026 – Messwerte je Wortwechsel aus dem Gespräch (`017E91CF`, f-33742ffe)

- App (iPhone; Logik in TodoCore) meldet je beantwortetem Wortwechsel Sprechende → erster gespielter Ton und Aussetzer an `POST /v1/voice/conversations/{id}/turns`; nur Zahlen. Keine sichtbare Änderung. Regeln und Grenzen: `docs/entscheidungen.md`.
- Tests zuerst rot (9 Tests, 10 Fehlschläge an Hüllen), dann grün. TodoCore 880/0 (52 übersprungen), Runner grün.
- E2E `scripts/smoke-telefon.sh` (Stand-in mit 0,4 s Denkpause und 0,6 s Loch): `turns.csv` mit `erster_ton_ms` 611–679 (Server selbst 592–634) und `aussetzer_anzahl` 1, zuletzt gegen Server `600b6c23`. Mac 142/0, iPhone-Anruf-UI-Tests 30/0 (9 übersprungen).
- TestFlight 0.1.1 (74) iOS aus `bd8dc75`, PR #100; Details in `docs/TESTFLIGHT.md`. Offen: Gerätetest (Lino).
- Offen (Server, nicht diese Karte): `conversations.csv` füllt `aussetzer_anzahl`/`aussetzer_ms` nicht; die Summe je Gespräch steht in `turns.csv`. Gemessen wird erst im Gerätetest am echten iPhone.

## 16.12.2026 – Angenommener Anruf sagt dem Server, welcher es war (`6B48648C`, f-83ac3706)

- iPhone: „Annehmen“ gibt die `callID` mit an `POST /v1/voice/conversations`; das Brain kennt so den Anrufgrund (Server `77FD6EFF`). Rückruf, Knopf und das Gespräch nach einer Zustimmung ohne `callID`. Keine sichtbare Änderung; Mac unverändert.
- Grenze: Beim allerersten Anruf (Zustimmung wird erst gefragt) kennt das Brain den Grund nicht.
- Tests zuerst rot (`8ff821e`). `scripts/smoke-telefon.sh` prüft den angenommenen Anruf mit; der Stand-in meldet nur, ob der markierte Grund in den Anweisungen steht. Gegen einen Server ohne das Feld: `TODO_E2E_SERVER_WITHOUT_CALL_ID=1`.
- Geprüft: TodoCore 871/0 (52 übersprungen), Runner 190/0, Mac 142/0, E2E gegen Server `1db45679` und gegen `ea292dae` (ohne Feld) grün, `IncomingCallUITests` 23/23 über die Läufe mit und ohne `TODO_UITEST_PHONE=1`; Gegenprobe ohne Weitergabe rot.
- Volle iPhone-UI-Suite in zwei Läufen: Lauf 1 nach 90 min am Zeitlimit beendet (93 grün, 77 übersprungen), Lauf 2 mit den offenen Klassen (62 grün, 23 übersprungen, 3 rot). Rot aus Lauf 1: `ChatForYou` (braucht eigenen Datenstand, hier nicht damit gefahren), `PlanControls` (bekannt rot), 4 `IncomingCall` (leerer Brain-Verlauf fehlt nach anderen Tests; einzeln grün), `Geruest`/`Pipeline*` (in Lauf 2 grün). Rot aus Lauf 2: `testDetailChats…` und `testRecurrenceScreenshotsLightAndDark` einzeln grün.
- Wacklig: `RecurrenceUITests/testWeekdaysBasisAndMonthDayAreSetInTheDetail` (auf diesem Stand 3-mal rot, 2-mal grün; davor 1-mal grün; Lastmittel dabei über 80). `openCard` (Zeile 95) tippt die Zeile nach 3 s ein zweites Mal an, auch wenn die Detailansicht sie schon verdeckt. Kein Code dieser Karte, nicht geändert.
- TestFlight 0.1.1 (73) iOS aus `0b28da8`, PR #99; Details in `docs/TESTFLIGHT.md`. Offen: Gerätetest (Lino) nach dem Server-Deploy.

## 16.12.2026 – Anrufkarte erst, wenn das Gespräch wirklich nicht zustande kommt (`EE26B1A2`, f-d485c92c)

- iPhone: Während das Blatt „Gespräch über OpenAI“ fragt, steht dahinter keine Karte mehr. „Das Gespräch kam nicht zustande“ erscheint bei Ablehnung oder wenn das Gespräch danach nicht startet; nach einem geführten Gespräch gar nicht. Ein neuer Anruf schließt die Karte eines früheren.
- Testhilfen: `TODO_DEBUG_PHONE_CONSENT=ask` (nur Debug), Proxy-Regel `phone-start`.
- Zuerst rot: 5 neue Tests in `IncomingCallUITests` (Ablehnung hell/dunkel/Rückruf, Fehlschlag hell/dunkel), alle mit „no kam nicht zustande while the consent is asked“.
- Unverändert: Der CallKit-Anruf endet während der Frage sofort und gilt als verpasst.
- Geprüft: Anruf-Tests mit Gesprächsdienst (`TODO_UITEST_PHONE=1`) 14/0 und die Fehlschlag-Tests 2/0, TodoCore 869/0 (52 übersprungen), iPhone-UI-Suite in Teilläufen durch, Mac-Suite 142/0. Tests mit eigenem Datenstand (`ChatForYou`, `ReviewFiles`) mit diesem grün, `testDetailChats…` einzeln grün.
- TestFlight 0.1.1 (72) iOS aus `7ed7a25`, PR #98; Details in `docs/TESTFLIGHT.md`. Offen: Gerätetest (Lino), Bildschirmsperre und echter Anruf sind im Simulator nicht prüfbar.
- Rot bleibt `PlanControlsUITests/testLargestTextKeepsListAndCalendarReachable`: auch mit dem App-Code von main, eigene Karte.
- `NewProjectAccessTour` und `ProjectGroupsTour` brauchen eigene Datenstände und wurden nicht mit diesen gefahren (Bildtouren).

## 16.12.2026 – „Neue Nachrichten an dich“ in „Für dich“ (08ACA0F2, L2, f-e74741dc)

- iPhone, iPad, Mac: unter „Braucht dich“ stehen die Gespräche aus `ChatUnread.forYou` mit Grund, letzter Nachricht und „Gespräch öffnen“. Ohne neue Nachrichten gibt es den Abschnitt nicht; mit neuen Nachrichten entfallen „Nichts wartet auf dich“ und „Alles ruhig“.
- „Gespräch öffnen“ und der Tipp auf eine Chat-Mitteilung nutzen denselben Weg (`AppModel.openConversation`, `ChatConversationRequest`); auch Kartengespräche.
- Geprüft, erst rot, dann grün: `ChatForYouMacTests`, `ChatForYouUITests` (iPhone, hell und dunkel, echter Server), `scripts/mac-foryou-e2e.sh` (echtes Mac-Fenster, hell und dunkel), nach dem Einmischen von 14B4D9C5 erneut: `scripts/mac-push-e2e.sh` 14 Zustellungen und 2 Kaltstarts, 0 Fehler; Mac-Suite 141/0.
- Nebenbei behoben: Das Mac-Fenster-Harness lief doppelt an (zweites `RootView` ruft `start()`); `DebugWindowShots.run` läuft jetzt nur einmal.
- TestFlight 0.1.1 (71), iOS und macOS aus `bb83d3c`; Details in `docs/TESTFLIGHT.md`. Test für gescheitertes/abgebrochenes Nachladen: `2f9a846`, Mac-Suite 142/0.
- Nachforderung der Abnahme: `ChatForYouUITests.testProjectGone` belegt „Gespräch öffnen“ auf ein inzwischen gelöschtes Projekt (Hinweis statt leerem Chat); ohne den Hinweis im Code schlägt er fehl. `selection-proxy.py` kennt dafür die Regel `chat-unread`.
- Nicht Teil: Zähler an den Reitern (L3, 135EF4F8), Ereigniszeilen (L4, 35024EC5).

## 16.12.2026 – Chat-Mitteilung am Mac, App beendet (`14B4D9C5`, f-7526ac44)

- `scripts/mac-push-e2e.sh` hat den Fall „App war beendet“ (hell ohne, dunkel mit lokalem Cache); Gespräch „Projekt-Chat“ offen, Nachricht sichtbar. Kein App-Fehler gefunden.
- Der warme Fall war bisher gegen einen veralteten Server grün, obwohl der Chat nicht lud; Prüfung verschärft (`openedConversation`).
- Lauf: Mac-Debug mit `TODO_BUNDLE_ID_PREFIX=de.linolaske.todo.pushe2e` (Kopf des Skripts), `TODO_MAIN_REPO=<Ordner mit aktuellem .build/debug/App>`. Grenze: kein echter Tipp aus der Mitteilungszentrale und kein APNs.
- Geprüft 16.12.: mac-push 14 Zustellungen + 2 Kaltstarts, 0 Fehler (Gegenprobe: App, die den Tipp vor der Anmeldung verwirft, fällt durch); Mac-Suite 136/0, TodoCore 869/0 (52 übersprungen), iPhone `PushDeepLinkUITests` 12/0. Bilder `docs/screenshots/chatpush/mac-5/6`.
- Ladezustand mitgeprüft (iPhone `testChatTapShowsLoadingUntilTheConversationIsThere`, Mac Kaltstart über den Testproxy): Kreisel „Nachrichten werden geladen …“ erscheint und verschwindet. Offen (Bestand, nicht geändert): dort steht Ladetext statt Platzhalter.
- TestFlight 0.1.1 (70) iPhone und Mac archiviert aus `cf79a86`, Nachweise `orchestrator/runtime/nachweise/todolino-apple-70.json` und `todolino-apple-mac-70.json`. Hochgeladen, beide `VALID`, Gruppe „intern“, „Was testen“ de-DE gesetzt (docs/TESTFLIGHT.md).
- Folgepunkt Karte `EE26B1A2`: Beim ersten angenommenen Anruf ohne Zustimmung steht „Gespräch kam nicht zustande“ schon hinter dem Zustimmungsblatt (erledigt, siehe oben).

## 15.12.2026 – Angenommener Anruf öffnet das Gespräch (6135A4BD, f-040788f2)

- iPhone: Annehmen und Rückruf (Anrufliste, Siri) starten dasselbe Gespräch wie der Knopf „Mit dem Brain sprechen“; Auflegen (App oder System) beendet Gespräch und CallKit-Anruf. `answered` erst, wenn der Server redet.
- Fehlt die Zustimmung oder ein Recht, zeigt die App Zustimmungsblatt bzw. Erklärung; der Anruf gilt dann als verpasst. Kartentexte „Telefonieren geht noch nicht“ ersetzt.
- Die `callID` geht noch nicht an den Server (Vertrag hat dafür kein Feld).
- Geprüft: TodoCore 868 Tests; `IncomingCallUITests`, `PhoneCallUITests`, `PhoneEntryUITests`. Gespräch Ende zu Ende mit `TODO_UITEST_PHONE=1 scripts/ui-tests.sh` (echter Server, OpenAI-Ersatz, stumme Audio-Attrappe: die Simulator-Audioeinheit bricht sonst ab).
- Offen (nur am Gerät prüfbar): Ton mit CallKit-Audiositzung, Annehmen vom Sperrbildschirm, Siri-Rückruf.

## 15.12.2026 – Mac-App Paket 4: Einrichten ohne Terminal (1B8250E4, f-c0b1a5cf)

- Mac, „Dieser Mac“: „Mac koppeln“, „Ordner wählen …“ (Projekt, optionaler Prüfbefehl), „Ändern …“, „Freigabe entfernen“ und „Entkoppeln“. Der Runner läuft danach als launchd-Dienst. Braucht „Todolino Wächter“ mit Protokoll 4 (Repo todolino-waechter, gleicher Zweigname) und einen neuen `todo-runner` (`scripts/install-runner.sh`).
- Runner: neue Befehle `revoke <Repository-UUID>` und `unpair`. Server unverändert: `DELETE /v1/agents/bindings/{id}` gibt es seit 1.86.0.
- Geprüft: `scripts/mac-watchdog-e2e.sh` vom ungekoppelten Mac bis zum ersten Auftrag und wieder zurück, alles per Klick (signierte App, Wächter, echter Runner als launchd-Dienst mit eigenem Testlabel, Testserver; nur der Agent ist ein Stellvertreter-Skript). Tests jeweils zuerst rot.
- Gemergt (PR #90, `de2e286`; Wächter PR #9) und als macOS 0.1.1 (67), nach den Nachforderungen als 68 und 69, in TestFlight („intern“), siehe docs/TESTFLIGHT.md. Offen: Test am Gerät durch Lino, davor Wächter und `scripts/install-runner.sh` installieren. Die Rückfrage beim Entkoppeln sagt, dass laufende Agenten weiterarbeiten (Test).
- Nach der Abnahme (Needs changes): „Runner fehlt“, „Menüleiste fehlt/veraltet“ haben „Anleitung öffnen“ (Test zuerst rot), „Nur ansehen“ zeigt ein Schlüssel-Symbol, der en-Text beim Entkoppeln nennt die laufenden Agenten.
- Nachforderung Runde 2 (N1, N2): „Anleitung öffnen“ führt auf die öffentliche Seite `docs/DIESER-MAC-EINRICHTEN.md` (ohne Anmeldung lesbar; sagt offen, dass den Wächter nur das Entwicklerteam bauen kann). Kopfzeile bei gestörter Menüleiste „Braucht dich“ statt „nicht erreichbar“, Runner-Band „Der Runner hat ein Problem“. Die Seite muss mit Paket 5 wieder weg.
- Nicht erfüllt: Wächter und Runner lassen sich nur per Terminal installieren; der E2E-Lauf setzt den Runner-Pfad von außen. Ob das bis Paket 5 warten darf, entscheidet Lino (Frage 11F266C4 an Karte 3DC6164F).

## 14.12.2026 – Mac-App Paket 3: „Dieser Mac“ (1A4018E5, f-ef8a7446)

- Mac: Seite „Dieser Mac“ (Aufträge, Ordner, Verlauf, Einstellungen; Anhalten, Abbrechen) ersetzt „Agenten & Runner“; braucht „Todolino Wächter“ mit Protokoll 3 (Repo todolino-waechter, gleicher Zweigname) und einen neuen `todo-runner` (`scripts/install-runner.sh`). Beides ist noch nicht installiert, kein TestFlight-Upload.
- Geprüft: TodoCore 856, Runner 187, Mac 121 Tests, iOS-Build; Ende zu Ende mit signierter App, Menüleiste, echtem Runner und Testserver (`scripts/mac-watchdog-e2e.sh`), nur der Agent ist ein Stellvertreter-Skript.
- Offen: Koppeln und Ordner freigeben in der Seite (Paket 4).
- Nachforderung nach der Abnahme (Needs changes, Runde 1): Gruppe „Nicht fertig“, Stand veraltet mit „Jetzt prüfen“, Speicher knapp, nicht angekommener Abbruch, nur lesen ohne Änderungsknöpfe, Gestaltung nach Mockup. Koppeln und Ordner freigeben mit einem Klick fehlen weiter (Paket 4).
## 15.12.2026: iPhone-Bilder „PDF geöffnet“ neu (Auftrag f-888b2663, Karte `BE8064D1`)

- `pdf-geoeffnet-hell.png` war mitten in der Öffnen-Animation aufgenommen (Überschrift verschwommen unter der Titelleiste). `ReviewFilesServerE2E` wartet jetzt 2 s vor dem Bild. Hell und dunkel zeigen „Angebot Eiche, Seite 1“ klar unter der Titelleiste. Die Pille „1 von 2“ ist Teil der System-Vorschau und blendet sich nach kurzer Zeit selbst aus; im dunklen Bild steht sie noch, ohne die Überschrift zu verdecken.
- Geprüft: `ReviewFilesServerE2E` 2/2 (Backend-Binary k7-ueberblick-filter, Stand 15.12.), Mac-Suite 115/0 am Stand dieses Commits. Kein Upload, kein Deploy.

## 15.12.2026: Abnahme f-bd4b8bb0 – Mac-Bild, Seitenzahl-Pille, Mac-Nachweis

- Mac-Bild: Im Bildlauf (`scripts/mac-review-files-e2e.sh`) war „Wählen“ grau, weil das nie aktive Offscreen-Fenster alle Knöpfe im Inaktiv-Stil zeichnet. Die App selbst ist nicht betroffen. `TODO_DEBUG_WINDOW_ACTIVE=1` setzt `controlActiveState` auf `.key` (nur Debug-Aufnahme); danach ist „Wählen“ rot (hell) bzw. korall (dunkel) lesbar.
- Pille „1 von 2“ im geöffneten PDF: gehört zur Quick-Look-Vorschau des Systems (`quickLookPreview`), die App zeichnet sie nicht und kann sie nicht verschieben. Entscheidung: nicht änderbar, kein eigener PDF-Betrachter (Eintrag in `docs/entscheidungen.md`, Review-Dateien). Das Test-PDF hat deshalb einen oberen Seitenrand wie echte Dokumente; ein PDF ganz ohne Rand wird an der Kante von der Pille überdeckt.
- Mac-Nachweis Build 65: neue Bilder und `tests/mac-suite.log` (115/0), Distribution-Signierung in `tests/archive-checks-mac.txt`.

## 15.12.2026: Überblick-Filter an den PWA-Stand angeglichen (Karte `5B836055`, f-05d6ac3f; Nachforderung Runde 1 erledigt)

- Soll/Ist gegen PWA (`origin/main` 6746bb65): gleich sind Zuständigkeit (Mir/Niemandem/Person/Agent), Status, Label, Meilenstein, Frist, Freitext, „Alle zurücksetzen“, Leerzustand. Behoben: (1) Handy klappt die Menüs hinter „Filter“ mit Zahl; (2) „Gespeichert“ bleibt am Handy neben der Trefferzahl sichtbar (wie PWA); (3) Hinweis „Label/Meilenstein gibt es nicht mehr“ + „Filter entfernen“; (4) aufgeklappt umbrechen die Menüs statt zu scrollen, alle gesetzten sind sichtbar; (5) Zahl am Knopf in `onBrand` (dunkel lesbar).
- Bewusst nicht gleich: Filter-Links (`?who=…`, nur Browser, in der App ohne Gegenstück); Speichern von Zuständigkeit/Meilenstein/Frist wartet auf Server-Karte 88FBA735 (`discovery.yaml` kennt die Schlüssel noch nicht). Vorschlag zur Entscheidung (Lino/Brain): so lassen, App und PWA ziehen mit 88FBA735 nach.
- Grenze: „Label gibt es nicht mehr“ erkennt die App nur, solange der Account noch irgendein Label kennt.
- Geprüft (rot dann grün): `menuCount`-Test, `testPhoneFiltersFold…` (Rot: kein Knopf), `testDeletedMilestone…`; TodoCore 856/0; `OverviewFilterUITests` 8/8 iPhone (hell/dunkel), `testFilterCombine…` iPad hell/dunkel, Mac `OverviewFilterStatesMacTests` 15/15 (neu `…SetAndEmpty…`). Bilder mit „Hier prüfen“: `docs/screenshots/ueberblick-filter-5b836055/README.md`. Kein CI (Repo hat keine Workflows für App-PRs). Kein TestFlight-Upload.


## 15.12.2026: Von Hand überholte Review-Datei wandert nach „Überholt“ (Abnahme f-0e9a44c1, N1)

- `AttachmentGroups`: eine Datei mit `supersededAt` zählt nie als gültig, auch wenn das Review sie nennt; sie steht unter „Ältere Anhänge“ › „Überholt“, „Wieder gültig“ holt sie zurück. Die graue Beschriftung in der Zeile entfällt.
- Geprüft: `AttachmentGroupsTests` (neu, vorher rot), TodoCore 855/0, `ReviewFilesServerE2E` 2/2 (vorher rot), `AttachmentViewerUITests`.

## 15.12.2026: Anhang von Hand überholt / wieder gültig (Abnahme f-0e9a44c1, Befund 4)

- Jede Zeile unter „Anhänge“ hat ein Menü „…“: „Als überholt markieren“ bzw. „Wieder gültig“ (`POST /v1/attachments/{id}/superseded`, wie PWA und MCP). Dateien eines offenen Reviews bleiben sichtbar und tragen „Überholt“.
- Geprüft: `swift test` TodoCore 854 (52 übersprungen), `ReviewFilesServerE2E` 2/2 (vorher rot), `AttachmentViewerUITests` 12/12, macOS build. Geht mit Build 63 in den Upload, Build 62 entfällt.

## 15.12.2026: PDF-Varianten und ältere Anhänge (Karte `BE8064D1`, f-0e9a44c1)

- PDF-Variante: Kachel mit Name und Seitenzahl, Tipp öffnet Quick Look. Anhänge: offene Review-Dateien offen, Rest „Ältere Anhänge (n)“, darin „Überholt (n)“, gleiche Prüfsumme einmal (`AttachmentGroups`).
- Geprüft: `swift test` TodoCore 852 (51 übersprungen), `ReviewFilesServerE2E` 2/2 (vorher rot), `AttachmentViewerUITests` 12/12, macOS build und build-for-testing. Lauf: `TODO_UITEST_ALL=1 TODO_UITEST_SEED_FILTER=testSeedReviewFiles scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/ReviewFilesServerE2E`.
- Offen: `xcodebuild test` Todo-macOS hängt beim Verbinden des Testläufers; `ReviewVariantsServerE2E` (lokaler Helfer) ist auch ohne diese Änderung rot (Rückgängig-Leiste erscheint nicht).
- TestFlight 0.1.1 (63), Code `ddb6351`, Archiv aus `bd1cc87`: iOS am 15.12. hochgeladen, verarbeitet (VALID), Gruppe „intern“ bereit, extern READY_FOR_BETA_SUBMISSION, Verschlüsselung beantwortet, „Was testen“ de-DE gesetzt. Mac-Archiv 63 liegt fertig unter `/private/tmp/todolino-be8064d1-63/mac/` (flüchtig), Upload wartet auf `brain_gesehen` für `todolino-apple-mac-63`. Build 62 entfällt, die Nummer 64 ist verbrannt.
- TestFlight 0.1.1 (65), Code `2e4590d`, Archiv aus `e17c46b` (iOS und Mac, wegen Abnahme N1): archiviert, **nicht hochgeladen**; `todolino-apple-65.json` und `-mac-65.json` im Orchestrator warten auf `brain_gesehen`. Archive unter `/private/tmp/todolino-be8064d1-65/` (flüchtig, sonst neu bauen mit `TODO_BUILD_NUMBER=65`). Mac 63 entfällt.

## 15.12.2026 – Beleg `--safe-mode` für fremde Konten (3319A097, f-04cf728d)

- Kein neuer App- oder Runner-Code: das Flag ist seit `9644f92` im Assistenten-Aufruf.
- Neu: `AssistantSafeModeTests` (echte CLI, Schein-API): mit Flag weder globale noch übergeordnete `CLAUDE.md`, keine Hooks, Arbeitsordner leer und danach weg; Gegenprobe ohne Flag greift. `runner.yml` installiert die CLI dafür.
- Offen: der installierte `~/.local/bin/todo-runner` wurde nicht angefasst.

## 14.12.2026 – Eine Datums-Regel für App und Runner (EDAE9C55, f-b1ca7093)

- Neu: `TodoCore/Sources/TodoDates/ISODate.swift`; `APIClient`, `RunnerServer`, `BrainChannel`, `Schedule` und das Runner-Log nutzen sie. Verhalten unverändert. Entscheidungen (auch `Question`, Runner ohne `TodoCore`): `docs/entscheidungen.md`.
- Geprüft: TodoCore 847 (51 übersprungen), TodoRunner 180 und 6 XCTest (Live-Test ohne Backend übersprungen), je 0 Fehler; gegen ein lokales Backend aus `origin/main` `LiveDateRuleTests`, 6 Kalender-Tests, `LiveBrainTests` grün; `Todo-macOS` Tests und `Todo-iOS` Build.

## 13.12.2026 – Aufräumen Pflege-Befunde 4 bis 7 (8E7D9C7C, f-c2fd22dd)

- Zeit-Helfer laufen mit eigenem Seed: `ZeitanzeigeServerE2E` 2/2 (vorher mit Demo-Seed 2/2 rot), `AuditTimesServerE2E` 1/1 (vorher rot: erwartete „erstellt“). Aufruf je Helfer im Kopf von `scripts/ui-tests.sh`.
- Gelöscht: `BERICHT-FIXES.md`, Zeit-Bildcode in `DebugWindowShots` (mit `E2E_SEED=zeit`). Verlauf bis 10.12. nach `docs/archiv/STATUS-bis-2026-12-10.md`.
- Alte rote Tests behoben (nur Tests/Skript): Anruf-Leertext, 8 statt 7 Mitteilungs-Kategorien, festes Datum in `QuickAddPreviewUITests`; `ChatTabUITests` und `SidebarAttentionUITests` ohne eigenen Seed übersprungen (mit Seed 6/6 grün).
- UI-Suite ohne `TODO_UITEST_ALL` klassenweise in Blöcken (nicht in einem Lauf), alle grün; TodoCore 847 (50 übersprungen), Mac 115, je 0 Fehler. Die Blöcke liefen teils vor den späteren Test-Korrekturen, betroffene Klassen danach neu.
- Offen (nicht geändert): iOS zeigt auf der Anruf-Karte „Telefonieren … geht noch nicht“, der leere Verlauf darunter lädt zum „Gespräch“ ein.

## 13.12.2026 – Wächter „Antworten“ öffnet die Frage (DA5A63AE, f-dde0ae89)

- Kein neuer App-Code: Link und Wächter-Knopf sind seit 5B57CF02 gebaut (PR #77 `32833b4`, todolino-waechter PR #7 `9b14231`). DA5A63AE ist dieselbe Aufgabe.
- Ergänzt: `QuestionLinkUITests/testBackgroundedAppOpensTheOpenQuestion` (App im Hintergrund). Gegenprobe ohne `.onOpenURL` rot (2/2), mit grün; Klasse 6/6 (echtes Backend `51e9cc95`).
- TodoCore 847 Tests (51 übersprungen), Mac-Suite 115, je 0 Fehler. Ganze iOS-UI-Suite nicht gelaufen. Weiter nicht belegt: echter Klick im Wächter bei sichtbarer App.
- TestFlight 0.1.1 (61), Commit `2d6fc66`: iOS- und Mac-Archiv signiert und geprüft (`/private/tmp/todolino-da5a63ae/{ios,mac}`), **noch nicht hochgeladen**. Nachweise `orchestrator/runtime/nachweise/todolino-apple-61.json` und `todolino-apple-mac-61.json`, Ordner `todolino-link-61/`; es fehlt nur die Bildsichtung des Brain (`brain_gesehen`).
- Danach je Plattform: `upload-tor.py pruefen`, `testflight-upload.sh <projekt> 61 <Archiv> -- xcodebuild -exportArchive -archivePath <Archiv> -exportOptionsPlist <Ordner todolino-link-61>/ExportOptions-upload.plist -exportPath /private/tmp/todolino-da5a63ae/export-<ios|mac> -allowProvisioningUpdates`; per `asc` Gruppe „intern“, extern zuweisbar, „Was testen“ de-DE (`was-testen-<ios|mac>.txt`) setzen und zurücklesen.

## 12.12.2026 – Link `todolino://frage/<id>` (5B57CF02, App-Teil, PR #77)

- URL-Schema `todolino` in beiden Info.plist; `.onOpenURL` → `AppModel.openExternal` → `PushLink.question` → Frage in `/v1/questions?state=all` suchen → Karte wie bei Push (`QuestionLink` in TodoCore). Wächter: Knopf „In Todolino antworten“ nutzt den Link (eigener PR #7 in todolino-waechter).
- Eine beantwortete Frage wird selbst umrandet, mit Hinweis; die umrandete Frage nennt ihre Aufgabe. Unbekannt oder Ladefehler: Meldung.
- Mac: bei laufender App öffnete der Link ein zweites Fenster (`handlesExternalEvents(matching:)` an der Scene). Jetzt `handlesExternalEvents(preferring:allowing:)` an der RootView.
- Lokal am 12.12.: Mac-Suite 115 Tests, 0 Fehler; `QuestionLinkUITests` 5/5 (iPhone, echtes Backend); TodoCore 820 Tests, 51 übersprungen, 0 Fehler. todo-apple hat für diesen PR keinen CI-Workflow.
- Mac-Bilder: `scripts/mac-link-shots.sh` (Link über `openExternal`, nicht über macOS). Übergabe durch macOS: `scripts/mac-link-handover.sh`, Messwerte in `docs/screenshots/frage-link-5b57cf02/uebergabe-macos.txt`.
- **Grenzen des Übergabe-Laufs:** Test-App versteckt gestartet. Nach dem Fix waren drei Läufe rot (10:31, 10:35, 10:36 UTC): in einzelnen Schritten kam Link B nicht an, der Wechsel zurück zu A blieb aus oder das Fenster blieb ohne Aufgabe (einmal erschien sie 12 s später). Grün wurde es erst mit abgeschaltetem App Nap (`NSAppSleepDisabled`) und bis zu 45 s Wartezeit je Schritt. Dass App Nap die Ursache war, ist eine Vermutung und nicht belegt. In keinem Lauf nach dem Fix gab es ein zweites Fenster.
- **Nicht belegt:** der echte Klick auf den Wächter-Knopf bei sichtbarer App (Knopf → `antworten()` → `NSWorkspace.open`), ein minimiertes Fenster.
- Ein Debug-Build mit der Bundle-ID `de.linolaske.todo` nutzt die Sandbox der installierten App und überschrieb deren Server-Adresse (wiederhergestellt). Testläufe brauchen eine eigene Bundle-ID; `scripts/mac-window-e2e.sh` hat diese Sperre noch nicht.
- Offen: PR #77 und Wächter-PR #7 mergen, danach TestFlight.

## Nachtrag 13.12.2026 Telefon: Barge-in mit echter Sprache (Abnahme f-d3f79340, Nachprüfung 1)
- Befund 1: `PhoneBargeIn` zählte 15 Fenster am Stück, ein leises Fenster setzte zurück; echte Sprache hat Lücken. Jetzt zählen 300 ms Sprache innerhalb einer Äußerung, Lücken bis 120 ms werden überbrückt (`gapMs`).
- Befund 2: Lauf mit echten Tondaten: 23 Sprachproben (macOS-Stimmen Anna, Eddy, Reed per `say`, PCM16 24 kHz, `TodoCore/Tests/TodoCoreTests/Fixtures/Sprache/`) laufen als `PhoneBargeInRecordedSpeechTests` und `PhoneBargeInRecordedCallTests` durch den Detektor. Vorher rot (3 Fehler), jetzt grün. Es sind synthetische Stimmen, keine Menschen.
- Ergebnis: „Nein“, „Moment“, „Abbrechen“, „Vergiss das“, „Stopp, warte mal“ stoppen (bis ca. 0,8 s ab Dateianfang, die Datei beginnt mit 100 ms Stille; „Stopp, warte mal“ bis 1 s wegen der Kommapause der Stimme); „mhm“ und „Hm“ stoppen nicht; 5 s Rauschen stoppt nicht.
- Nachtrag Abnahme-Runde 2: „Warte“ stoppt nur bei Anna (340 ms), bei Eddy und Reed (260 ms) nicht (`testWarteStopsOnlyWhenTheVoiceHoldsItLongEnough`); kurzes „Ja“ (240 bis 280 ms) stoppt bei allen drei Stimmen nicht; Rauschen knapp unter der Schwelle (-34 dBFS) stoppt nicht, Rauschen über der Schwelle schon (festgehalten, nicht gewollt: der Detektor hört nur auf den Pegel). Die Aufnahmen sind jetzt 26 (mit 3 mal „Ja").
- Entschieden und benannt: „Stopp“ (160 ms), „Warte“ (bei 2 von 3 Stimmen) und „Halt“ (bis 280 ms) sind so kurz wie ein „mhm“ (Anna 220 ms); ohne Spracherkennung nicht zu trennen. Sie stoppt der Server-`stop`, auch in Z2 (PR todo#160, Squash-Merge 66f8ece auf main; wirkt nach dem Server-Deploy, der bei Lino liegt). Linos Antwort auf Frage 55B7E59D (Karte 484EFAA9, 13.12.): „Wie gebaut“, Sprache ab 300 ms stoppt in der App, kurze Stoppwörter stoppt der Server-`stop`. Die Gerätepunkte stehen an Karte 5666E51E.

## Nachtrag 12.12.2026 Telefon: Barge-in Nachforderung (Abnahme f-d3f79340 „Needs changes“, Karte 484EFAA9)
- B1 (Z2): Dazwischenreden stoppt die Stimme, solange noch Ton im Puffer liegt (`PhoneCall.voiceAudible`, Abspielzeit aus der Datenmenge); Server schickt in Z2 `stop` (Branch `k5/telefon-barge-in-z2` im Hauptrepo).
- B2 (Fehlalarm): Nach 1,5 s ohne `stop` spielt die Antwort weiter, Anzeige wieder „spricht“, zweites Dazwischenreden stoppt erneut.
- B3: Auslösung ab 300 ms Sprache (vorher 100 ms), wie Konzept 1.4 / A3.
- Tests zuerst rot am Verhalten (11 von 18 rot), dann grün; `swift test --package-path TodoCore` 838 Tests, 50 übersprungen, 0 Fehler; `xcodebuild build` Todo-iOS (Simulator) BUILD SUCCEEDED.
- Nicht geprüft: echtes Gerät und echter Ton (Schwelle, Lautsprecher-Echo, wie viel Ton nach Z2 gepuffert liegt); Lauf gegen den echten Server mit Tondaten. Beides bleibt bei Karte 5666E51E.

## Nachtrag 12.12.2026 Telefon: Barge-in lokal (Auftrag f-d3f79340, Karte 484EFAA9)
- Neu: `PhoneBargeIn` (TodoCore) erkennt Sprache im Mikrofonstrom; `PhoneCall` stoppt die Stimme sofort (Z6), verwirft den alten Ton bis `stop`/Z3/Z5/1,5 s. Server und Vertrag unverändert, das Mikrofon geht weiter an den Server.
- Tests: `PhoneBargeInDetectorTests` (7) und `PhoneBargeInCallTests` (6) zuerst rot (Typ und Parameter fehlten, Build brach ab), dann grün; `swift test --package-path TodoCore` 826 Tests, 50 übersprungen, 0 Fehler.
- Entwurf des Gesprächsablaufs und Soll/Ist als Kommentar an der Karte 484EFAA9.
- Nicht geprüft: echtes Gerät (Schwelle 0,03 und 100 ms sind Annahmen, Echo des Lautsprechers könnte auslösen), Lauf gegen den echten Server mit Ton (`PhoneE2ETests` liefert keinen Ton), iOS-Build der App (Änderung nur in TodoCore, Aufrufe unverändert).
- Offen: lokaler Mac-Weg (Entscheidung Lino), CallKit-Anschluss (`CallCoordinator.conversation` nie gesetzt), `conversation.item.truncate` am Server, Messung „erster Ton“.

## 12.12.2026 – Eine Regel für sichtbare Fragen im Agentenbereich (1F92A5BD, Befund 3 der Pflege-Runde)

- `AgentContextCard.hasContent` und `TaskContext.namesTaskTimes` stützen sich auf `TaskContext.visibleQuestions` (offene, dann beantwortete Fragen), dieselbe Menge wie die Anzeige. Zurückgezogene Fragen zählen nicht mehr: kein leerer Agentenbereich, keine Zeiten „Aufgabe erstellt“ ohne sichtbaren Grund.
- Abgleich mit der PWA: `web/src/lib/components/card/CardDetailBody.svelte:161-162` filtert genauso (nur `open` und `answered`).
- Test vorher rot (`AuditTimeTests.testAWithdrawnQuestionShowsNothingSoNoAgentAreaAndNoTaskTimes`, zwei Assertions), danach `swift test --package-path TodoCore` 813 Tests, 51 übersprungen, 0 Fehler. Kein xcodebuild-Lauf: Änderung am App-Ziel ist eine Zeile (`hasContent`).

## 12.12.2026 – Pflege-Runde (f-09dae84e, nur gelesen, kein App-Code)

- Bericht `docs/pflege/2026-12-12.md`: 11 Befunde, 3 Aufräumkarten auf dem Board (Datums-Regel, tote Pfade und roter Zeit-Test, Regel für sichtbare Fragen). `docs/entscheidungen.md` gelesen, kein Widerspruch.
- Kein Build und kein TestFlight: App-Code unverändert, letzter Stand in TestFlight bleibt Build 60.

## 11.12.2026 – Markdown im Assistenz-Chat, Nachforderung der Abnahme (F5347950)

- Mac-Bilder jetzt aus der laufenden App (Fenster-Server, echter Server und Runner): `E2E_ASSISTANT_RUNNER=<todo-runner> E2E_SEED_CHAT=1 TODO_MAIN_REPO=<Ordner mit .build/debug/App> TODO_DEBUG_WINDOW_ONLY=assistant-markdown VERIFY_SCREENS=assistant-markdown scripts/mac-window-e2e.sh <App>`. Die Bilder aus `AssistantMarkdownMacTests` sind nur ein Zeichentest, kein Beleg.
- Wortabstand in Zeilen mit Karten-Chip war am Mac 1,25 pt je Wort zu breit; jetzt Leerzeichenbreite (`ChatRefText`), Test vorher rot. Nicht in TestFlight 60.
- Echte Antworten nennen Karten als Titel in Anführungszeichen plus Chip unter „Quellen“ (der Server ersetzt `#<Kurz-ID>`); so prüft es jetzt `AssistantUITests/testMarkdownLight`/`Dark`. Neu `testMarkdownLargeText` (große Schrift, Tabelle seitlich).

## 11.12.2026 – Board-Abgleich (f-f8858c18, nur gelesen, kein App-Code)

- C54E83FB (ITMS-90626) zu: `asc builds uploads list` zeigt die Warnung 90626 bei iOS 39, 41, 44; keine Warnung bei 52, 54–57, 60.
- 9D7426AB (Chat 10a) zu: auf main (`bc30de2`), Abnahme f-f5d4c9d7 „ja“, TestFlight 44 (iOS), Mac ab 52.
- F23E453D (Chat 10b) zu: auf main (`ad9e9e2`), TestFlight 52 iOS und Mac; offener Abnahmepunkt war nur der Upload.
- AB95EE20 („Verbindung nicht möglich“) bleibt offen: Gespräch am echten iPhone nicht belegt (Lino, Build 60); Ursache in Build 39 nie bewiesen.
- Geprüft auf `bd0f3b8`: TodoCore 812 Tests, 51 übersprungen, 0 Fehler. Keine UI-Läufe.

## 11.12.2026 – Markdown im Assistenz-Chat (F5347950, nur App-Teil)

- Antworten des Assistenten werden auf iPhone und Mac als Markdown dargestellt: Überschriften, fett/kursiv, Listen (auch geschachtelt), Links, Code, Codeblöcke, Tabellen, Zitate. Eigene Fragen bleiben wie getippt, Karten-Verweise bleiben Kapseln.
- Keine zweite Darstellung: `PlanMarkdown` (TodoCore) erweitert, Ansichten in `App/Shared/MarkdownViews.swift`, auch für Pipeline-Plan und Agenten-Kontext. Links nur http, https und mailto; HTML bleibt Text; Bilder werden nie geladen.
- Rot zuerst: `4b8d4d8` (21 Tests, 19 Fehler gegen Platzhalter); E2E gegen die alte Sprechblase rot („heading without #“).
- Grün: TodoCore 812 (51 übersprungen), Mac-Suite 114, iPhone `AssistantUITests` Markdown hell/dunkel und Zustände, `ChatTabUITests/testLight`, `PipelineUITests` 5, jeweils 0 Fehler. Echtes Backend und echter `todo-runner`, nur das Modell ist ersetzt.
- PR #76 auf main (`b7769c4`). TestFlight 0.1.1 (60) iOS und macOS aus `843fe4b`: `VALID`, Gruppe „intern“, extern zuweisbar, „Was testen“ gesetzt.
- Offen auf der Karte: PWA, Server-Prompt und Vertraulichkeitstest (Repo `todo`, getrennt vergeben).

