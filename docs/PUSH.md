# Push-Benachrichtigungen (APNs) in der Apple-App

Server-Seite: Hauptrepo `docs/adr/0021-apns-push.md`, `contracts/push.yaml`, `docs/PUSH-EINRICHTUNG.md`. Hier steht nur, wie die App damit umgeht.

## Ablauf

1. **Berechtigung nie beim ersten Start.** Der System-Dialog erscheint nur nach einer bewussten Handlung: Einstellungen (Konto, auf dem Mac auch Cmd+,) > Benachrichtigungen > "Benachrichtigungen aktivieren", oder über die Erklärkarte oben in der Steuerzentrale (erscheint nur, wenn offene Rückfragen/Reviews existieren und noch nicht gefragt wurde; "Nicht jetzt" blendet sie dauerhaft aus).
2. **Token.** Ist die Berechtigung vorhanden, ruft die App bei jedem Start/Vordergrund `registerForRemoteNotifications()` auf. Das Token (Hex, klein) landet in `PushCoordinator.didRegister`.
3. **Registrierung.** `POST /v1/push/devices` (idempotent je Token) mit Plattform (`ios`/`macos`), Umgebung, Bundle-ID (`de.linolaske.todo`), App-Version, Locale. Bei Start, neuem Token, Konto-Wechsel und Rückkehr in den Vordergrund (pro Sitzung und Token nur einmal gesendet). Die Geräte-ID wird je Konto lokal gemerkt. Meldet der Server für ein neues Token eine andere ID (Backup eingespielt, Token gewechselt), widerruft die App das alte Gerät dieser Installation sofort, statt auf APNs-Antwort 410 zu warten (`PushRegistrationState.registered`, Karte 9B691C3A).
4. **Abmeldung.** `AppModel.logout()` widerruft das Gerät (`DELETE /v1/push/devices/{id}`) vor dem Beenden der Sitzung und setzt den Zähler zurück.
5. **Ältere Server.** Antwortet `GET /v1/me/push-prefs` oder die Registrierung mit 404, blendet die App alle Push-Bedienelemente aus und fragt nicht weiter (`serverSupport == .unavailable`). `/health/ready` meldet `push.enabled`; steht es auf `false`, zeigt die Einstellung einen Hinweis (Registrierung ist trotzdem möglich).

## Sandbox oder Production

| Build | `aps-environment` | Registrierung `environment` |
|---|---|---|
| Debug (aus Xcode auf Gerät) | `development` | `sandbox` |
| Release (Archiv, TestFlight, App Store) | `production` | `production` |

Umgesetzt über `APS_ENVIRONMENT` in `App/Config/Base.xcconfig` (Debug `development`, Release `production`) und die Entitlements `Todo.entitlements` (iOS, Schlüssel `aps-environment`) sowie `Todo-macOS.entitlements` (Schlüssel `com.apple.developer.aps-environment`). Im Code entscheidet `#if DEBUG` (sandbox sonst production). Der Server sendet je Gerät an `api.sandbox.push.apple.com` bzw. `api.push.apple.com`; der APNs-Schlüssel (.p8) gilt für beide.

## Eingehende Benachrichtigungen

- Vordergrund: Banner, Ton, Zähler; zusätzlich Sync und Aktualisierung der Steuerzentrale-Zahlen.
- Tap: `kind` (`reminder|question|review|comment|assignment|action_request|daily_brief|test`), `taskID`, `projectID`, `subjectID` aus dem Top-Level-userInfo (`TodoCore/Push.swift`, `PushPayload`). Erinnerung/Kommentar/Zuweisung (`assignment`): Aufgabe; Rückfrage/Review (Karte E9300901): die Karte selbst (`PushLink.card`), die Frage bzw. das Review (`subjectID`) mit Markenfarbe umrandet (`card.focus.question|review`) und in den sichtbaren Bereich gescrollt, darunter die Projektseite; ist sie inzwischen beantwortet oder entschieden, steht ein Hinweis auf der Karte (`card.closed`); der Fokus liegt im App-Modell (`AppModel.cardFocus`), bis die Karte geschlossen wird; ohne `taskID` bleibt es bei der Steuerzentrale; `action_request` (Bestätigungsanfrage, `subjectID` = Anfrage) öffnet "Für dich" (`PushLink.forYou(requestID:)`): die Karte der Anfrage wird in den sichtbaren Bereich gescrollt und mit Markenfarbe umrandet (`confirm.card.highlighted`); fehlt `subjectID`, ist es keine gültige UUID oder listet der Feed die Anfrage nach dem Aktualisieren nicht mehr (entschieden, abgelaufen), bleibt es bei "Für dich", ohne Fehler und ohne Rückfall auf die Steuerzentrale; `daily_brief` (ohne IDs) öffnet die Steuerzentrale ohne Aufgabe; `test` und unbekannte Kinds öffnen nichts. Fällt der Link beim Kaltstart an, wird er gemerkt und nach der Anmeldung geöffnet.
- Kategorien/Aktionen: `TODO_REMINDER` (Erledigen, Später), `TODO_QUESTION` (Antworten = App öffnen), `TODO_REVIEW` (Öffnen), `TODO_ASSIGNMENT` (Öffnen), `TODO_COMMENT`, `TODO_CONFIRMATION` und `TODO_DAILY_BRIEF` (alle ohne Aktion, Standard-Tap). "Erledigen" läuft über die Sync-Queue, bei nicht gestarteter App per REST mit der gespeicherten Sitzung (Fallback: öffnet die Aufgabe). "Später" plant lokal dieselbe Erinnerung in einer Stunde (nichts geht an den Server).
- Zähler: `aps.badge` vom Server (offene Fragen plus ausstehende Reviews); in der laufenden App hält `refreshCommandSummary` ihn aktuell, wenn "Zähler" aktiv ist.
- Keine Notification Service Extension (`mutable-content` ist gesetzt, die Nachricht ist aber ohne Nachladen vollständig).

**Sofort lesbar (Karte C7C51871).** Die Karte zeigt die Agentenarbeit, sobald `GET /v1/tasks/{id}/context` (oder der Geräte-Zwischenspeicher mit der gefragten Frage) da ist; Planung, Verknüpfungen und Pipeline folgen darunter, Anhänge, Chat und Aktivität einzeln. Die gefragte Frage bzw. das Review steht vor den anderen Blöcken. Kommt der Push bei offener App an (`willPresent`), holt die App die Karte vorab (`fetchAhead`). Messung im Debug-Build: `PushTiming` (`TODO_DEBUG_TIMING_FILE`), Test `App/UITests/PushSpeedUITests` und `App/Tests/CardOpenSpeedTests` (2 s künstliche Verzögerung). Grenze: ist die App im Hintergrund oder beendet, läuft beim Eintreffen nichts (der Server sendet kein `content-available`); eine neue Frage kostet dann eine Anfrage beim Antippen.

## Bündelung (Karte DF163B26)

Benachrichtigungen eines Projekts stapeln sich als eine Gruppe, statt einzeln zu stehen.

- **Gruppe:** Der Server setzt `aps.thread-id` = Projekt-ID (Backend `PushDelivery.swift`, Erinnerung, Rückfrage, Review, Kommentar); iOS stapelt danach selbst. Ohne Projekt (`action_request`, `daily_brief`, `test`) sendet der Server keine Thread-ID, diese Pushes landen im App-Standardstapel (ohne Notification Service Extension nicht änderbar).
- **Lokale Kopie ("Später"):** `PushGrouping.threadIdentifier(for:)` (TodoCore): Thread-ID des Servers, sonst Projekt-ID (Großbuchstaben, wie der Server), sonst `todolino.<kind>`, sonst keine. `NotificationDelegate.snoozeRequest` setzt sie, wenn die Kopie keine hat; die Erinnerung bleibt so im Stapel ihres Projekts.
- **Zusammenfassung:** Jede der sieben Kategorien trägt ein `categorySummaryFormat` ("%u weitere Erinnerungen", "... Rückfragen", "... Reviews", "... Zuweisungen", "... Kommentare", "... Bestätigungen", "... Tagesberichte"), Schlüssel `push.summary.*` in `Localizable.xcstrings`, Zuordnung `PushGrouping.summaryFormatKey(category:)`.
- **Nicht umgesetzt:** `summary-arg` (Projektname in der Zusammenfassung) braucht Server oder Notification Service Extension; nicht Teil dieser Karte.
- **Tests:** `PushGroupingTests` (TodoCore, 8 Tests); `PushGroupingUITests` (Simulator, echter `NotificationDelegate` über `TODO_DEBUG_DELIVER_RESPONSE` mit `TODO_DEBUG_DELIVER_ACTION=TODO_SNOOZE`): Thread der "Später"-Kopie mit und ohne Server-Thread, und `summaries=7/7` aus `getNotificationCategories`. Grenze: Der Simulator kann die Benachrichtigungserlaubnis nicht erteilen, die Probe meldet deshalb die gebaute Anfrage, nicht den Systemspeicher; das tatsächliche Stapeln auf dem Sperrbildschirm macht iOS und ist nicht automatisiert geprüft.

## Anrufe: PushKit und CallKit (Telefon T3, Karte 20B90D05)

Server-Teil: Karte 385ECBD5, Vertrag `contracts/calls.yaml` im Hauptrepo. Nur iPhone.

- **Token:** `PKPushRegistry` (Typ `.voIP`) entsteht bei jedem Start in `AppDelegate` (`CallCoordinator.start()`), sonst stellt iOS einen wartenden VoIP-Push nicht zu. Das Token geht über denselben `PushRegistrationState` wie das Alert-Token an `POST /v1/push/voip-devices` (eigene Tabelle auf dem Server), bei jeder `pushSync` und bei neuem Token, ohne Mitteilungs-Erlaubnis. Geräte-ID je Konto unter `voip.deviceID.<user>`; Abmelden widerruft sie (`PushCoordinator.accountWillSignOut`).
- **Klingeln:** Der Push trägt nur `callID` und `callerName`. `CallKitLedger` (TodoCore) meldet jeden Push an CallKit, ein unbrauchbarer oder ein zweiter während eines Anrufs endet sofort. Nach 45 s ohne Antwort endet der Anruf als `unanswered` und meldet `missed`.
- **Ausgang:** Ablehnen → `declined` an `POST /v1/calls/{id}/outcome`. `answered` erst, wenn das Gespräch wirklich läuft. Annehmen ohne Gespräch (oder Gespräch startet nicht, oder Auflegen vorher) → `missed`, damit das Brain sein Anliegen als Text schreibt (Abnahme f-e98633bf, B1). Ein 409 `call_not_ringing` (Server war schneller) bleibt folgenlos.
- **Anzeige des Anrufs:** Nach Annehmen ohne Gespräch endet der CallKit-Anruf (`remoteEnded`), die App öffnet den Brain-Verlauf und zeigt oben eine Karte „Anruf vom Brain“ mit dem Grund (`GET /v1/calls`, sonst `GET /v1/calls/{id}`; der Grund kommt nie über APNs) und dem Hinweis, dass Telefonieren noch nicht geht und man per Nachricht oder Sprachnachricht antwortet (ohne Versprechen, dass das Brain schreibt). Knopf „Anrufe“ im Brain-Verlauf (und „Alle Anrufe“ auf der Karte): Liste mit Zustand (Klingelt, Angenommen, Abgelehnt, Kein Gespräch (Server `missed`: nicht angenommen oder ohne Gespräch beendet), Nicht erreicht = kein Gerät hat geklingelt), Zeit und Grund; Zustände Laden, Fehler mit „Erneut versuchen“, leer, Server ohne Anrufe (404). Modell `CallLog` (`App/Shared/CallLogViews.swift`), nur iPhone.
- **Anrufliste und Rückruf:** `includesCallsInRecents`, Handle `todolino` (generic). Ein Eintrag in der Telefon-App kommt als `INStartCallIntent` (`NSUserActivityTypes` in `App/Config/Todo-iOS-Info.plist`, dort auch `UIBackgroundModes` `voip`). Mit Gespräch startet er einen ausgehenden CallKit-Anruf ohne `callID`; ohne Gespräch startet er keinen Anruf, sondern zeigt die Karte „Rückruf ans Brain“ mit dem letzten Anruf und dem Hinweis, dem Brain zu schreiben.
- **Siri:** „Brain mit Todolino anrufen“ (Wortlaut Lino). Berechtigung `com.apple.developer.siri` (`App/Config/Todo.entitlements`), `INIntentsSupported` `INStartCallIntent` und `NSSiriUsageDescription` in `Todo-iOS-Info.plist`. Kein Intents-Extension: `AppDelegate.application(_:handlerFor:)` gibt `BrainCallIntentHandler` (in `CallCoordinator.swift`) zurück; er löst nur das Brain auf (`BrainCallContact.matches`: „Brain“, „das Brain“, „Todolino“, Groß/klein egal; „Mama“ oder „Brainstorm“ nicht) und antwortet `.continueInApp`, danach läuft es wie der Rückruf aus der Anrufliste. Die Liste „Anrufe“ zeigt den Satz und „Siri erlauben“ bzw. „Einstellungen öffnen“. Signieren: automatisch (`-allowProvisioningUpdates`), das App-ID-Merkmal Siri legt Xcode beim nächsten Archiv an.
- **Gespräch:** Naht `CallConversationStarting` in `App/Shared/CallCoordinator.swift`. Solange das T2-U-Gespräch (48BD0E19) nicht auf main ist, gilt der Weg ohne Gespräch oben (`missed`, Karte mit Grund). Anschluss: `CallCoordinator.shared.conversation` setzen, Audio erst in `audioSessionDidActivate()` starten, Ende mit `conversationEnded(call:failed:)` melden.
- **Nicht gebaut (offen für später):** Schwelle, Nachtruhe, eigene CallKit-Texte, Verhalten bei verpasstem Anruf.
- **Tests:** `TodoCore/Tests/TodoCoreTests/CallTests.swift` (Registrierung, Zustände, Rückruf), live `LiveCallTests.swift` (`testLiveVoIPRegistrationAndCallOutcome`), UI `App/UITests/IncomingCallUITests.swift` (Simulator: `TODO_DEBUG_VOIP_PUSH` statt echtem Push). CallKit zeigt im Simulator keinen eingehenden Anruf und beendet ihn sofort; `TODO_DEBUG_VOIP_ACTION=answer|decline` umgeht dort CallKit und fährt dieselben Übergänge wie die Knöpfe des Systems; `siri` (mit `TODO_DEBUG_SIRI_NAME`) fährt Siris Weg durch `BrainCallIntentHandler`. Die UI-Tests holen Anrufe über `scripts/selection-proxy.py` (Regeln `calls-list`, `calls-get` mit `body`) und prüfen den gemeldeten Ausgang im Proxy-Protokoll (`calls-outcome`); `testRealCallShowsTheServersReason` nutzt einen echten Anruf des Backends (in der Nachtruhe 22 bis 7 Uhr übersprungen). Klingelbildschirm, Anrufliste der Telefon-App, Siris Sprache und Rückruf brauchen ein Gerät und den APNs-Schlüssel des Servers.

## Security alarms (time-sensitive, card 6B3F41C9)

The server marks the push of a security alarm with `interruption-level: time-sensitive` (same as the Showers app); iOS shows it despite a Focus, a muted phone stays silent. The app only needs `com.apple.developer.usernotifications.time-sensitive` in `App/Config/Todo.entitlements` (iOS; no approval by Apple, no switch in the app). Critical alerts are not used. UI test with pictures: `App/UITests/SecurityAlarmUITests.swift` (needs a server that knows `alarm`).

## Einstellungen

Kategorien Erinnerungen, Rückfragen, Reviews, Zuweisungen (Standard aus, wie in der PWA; ausgelöst wird sie erst von einem Server mit Zuständigkeit, push.yaml 1.4.0), Kommentare, Bestätigungen, Tagesbericht, "Inhalt anzeigen" (Standard aus: generische Texte ohne Aufgabentitel), "Zähler am App-Symbol". Werte gelten pro Konto, nicht pro Gerät. Systemstatus mit Link in die Systemeinstellungen bei "Nicht erlaubt".

**Fehlerzustände (Karte 9B691C3A).** Schlägt das erste Laden der Einstellungen fehl (offline, Serverfehler), steht unter dem Status "Die Einstellungen für Benachrichtigungen konnten nicht geladen werden." mit "Erneut versuchen" (`push.prefs.loadError`, `push.prefs.retry`); bereits geladene Werte bleiben bei späteren Fehlern stehen, ein älterer Server (404) blendet weiter alles aus (`PushPrefsLoadState`). Der Hinweis "Das Gerät konnte sich nicht für Push registrieren" verschwindet, sobald das System wieder ein Token liefert, auch dasselbe (vorher blieb er bis zum Neustart stehen); Server-Hinweise verschwinden erst, wenn der Server die Registrierung annimmt (`PushRegistrationState`, TodoCore).

**Bestätigungen und Tagesbericht (Vorschau, Brief freigegeben, noch nicht final).** In derselben Gruppe wie die anderen Kategorien (`NotificationSettingsSections`): "Bestätigungen" (Standard an) und "Tagesbericht" (Standard aus). Nur bei aktivem Tagesbericht erscheint darunter die Auswahl "Uhrzeit" (24 Einträge, nach Ortszeit sortiert, Bezeichnung als Ortszeit im Format des Geräts). Der Server speichert eine UTC-Stunde (`dailyBriefHour`); die Auswahl rechnet mit dem heutigen Offset (`DailyBriefHour.options`), speichert also immer eine ganze UTC-Stunde. Folgen: In Zeitzonen mit halben Stunden erscheinen Einträge wie 13:30; bei Zeitumstellung verschiebt sich die Ortszeit um eine Stunde (die Fußzeile sagt das). Ohne gespeicherten Wert gilt 8 Uhr UTC. Aktualisierung optimistisch wie bei den übrigen Schaltern, bei Fehler Rückfall und derselbe Fehlertext. Ältere Server (Antwort ohne `confirmations`, `daily_brief` und `dailyBriefHour`, `PushPrefs.supportsBriefSettings == false`) blenden beide Schalter und die Uhrzeit aus. Bezeichner für UI-Tests: `push.cat.confirmations`, `push.cat.dailyBrief`, `push.dailyBrief.time`. Bilder: `docs/screenshots/push-einstellungen-apple/`, Aufnahme über `App/UITests/PushSettingsTour.swift`.

## Bestätigungen und Tagesbericht (Vertrag push.yaml 1.1.0)

Stand: nur unsichtbare Grundlage in TodoCore und Kategorie-Registrierung; **keine Oberfläche und keine Einstellungs-Schalter**, die warten auf eine Brief-Freigabe.

- Deploy (push.yaml 1.7.0, Karte 5BD05C0D): `kind` comment ohne `taskID`, `aps.category` `TODO_DEPLOY`, `subjectID` = Plan. `PushPayload` macht daraus `.deployPlan`; `ProjectPage` öffnet das vorhandene Deploy-Blatt direkt auf `DeployPlanView`. Ein inzwischen ersetzter Plan sagt „überholt“ ohne Ausführen-Knopf, ein gelöschter oder nicht mehr sichtbarer eine Meldung im Blatt. `url` (PWA-Pfad) braucht die App nicht.
- Neue Kinds: `action_request` (Kategorie `TODO_CONFIRMATION`, `subjectID` = Bestätigungsanfrage) und `daily_brief` (Kategorie `TODO_DAILY_BRIEF`, keine IDs). Beide werden von `PushPayload` erkannt und über das vorhandene Link-Mapping zu `.commandCenter(taskID: nil, projectID: nil)`; der Tap-Pfad in `NotificationDelegate` bleibt unverändert. Der Tap auf `action_request` öffnet "Für dich" und die Karte der Anfrage (`AppModel.confirmationFocus`, `FeedView.resolveConfirmationFocus`; Kaltstart über den gemerkten `pendingLink`, Vordergrund über `AppModel.open`). Die Umrandung bleibt, bis entschieden wird oder die Ansicht verlassen wird. Ist die Karte nur über viele Einträge erreichbar, scrollt die Liste nach dem Laden dorthin (die Karten stehen in "Für dich" ganz oben).
- Prefs: `categories.confirmations` (Standard an), `categories.daily_brief` (Standard aus) und `dailyBriefHour` (UTC-Stunde 0 bis 23; `PushPrefs.dailyBriefHour` ist `nil`, wenn der Server nichts meldet). `PushCategory.confirmations` und `.dailyBrief` (JSON-Schlüssel `daily_brief`), `PushPrefsUpdate(dailyBriefHour:)` sendet die Stunde nur, wenn sie gesetzt ist (Teilupdate). Ältere Server ohne die Schlüssel brechen nichts: fehlende Kategorien bekommen die Standardwerte, unbekannte Schlüssel werden ignoriert.
- Grenzen: Die Stunde ist UTC und lässt sich über die API nicht auf "Standard" zurücksetzen (nur auf einen Wert 0 bis 23 setzen). Der Server prüft 0 bis 23 (`invalid_daily_brief_hour`), der Client nicht. Eine Oberfläche müsste die Stunde in Ortszeit umrechnen. Der Tagesbericht enthält nur Zähler, nie Titel, unabhängig von "Inhalt anzeigen".

## Belege je Punkt (Karte D97C4918, 27.11.2026)

Kurzzeichen: **DL** = `App/UITests/PushDeepLinkUITests`, **AC** = `App/UITests/PushAccountUITests` (echte App im Simulator, natives Backend, echter `NotificationDelegate`; nur Apples Teil ist ersetzt: Push-Antwort per `TODO_DEBUG_DELIVER_RESPONSE`, Token per `TODO_DEBUG_APNS_TOKEN` über den echten `AppDelegate`-Callback). **MAC** = `scripts/mac-push-e2e.sh` (echtes Mac-Hauptfenster, unsichtbar). **UT** = `PushTests` in TodoCore. Commits: Fix `952f102`, E2E `9d97628`, große Schrift und "Erledigen" `c9d2c31`; Stand davor schon in `9c615ce`, `ea11306`.

Aufruf: `TODO_UITEST_CONFIRMATIONS=1 scripts/ui-tests.sh -collect-test-diagnostics never -only-testing:Todo-iOS-UITests/PushDeepLinkUITests -only-testing:Todo-iOS-UITests/PushAccountUITests` (Simulator immer über `sim-sperre.py`; iPad: `TODO_UITEST_DEVICE=<UDID>`; Ablehnen: `TEST_RUNNER_TODO_UITEST_PERMISSION=deny` auf frischem Simulator).

### Deep-Links je Push-Art

Jede Art: Kaltstart (Antwort während des Starts, hell) und warm (App steht auf "Suche", dunkel), iPhone und iPad, dazu Mac hell und dunkel.

| Push-Art | Ziel | iPhone / iPad (DL) | Mac (MAC) | Zuordnung (UT) |
|---|---|---|---|---|
| `reminder` | Projektseite, Aufgabe darüber | `testReminderOpensTheTaskInItsProject` | `reminder` | `testResponseActions`, `testBackendPayloadBytesResolveToTaskLink` |
| `comment` | Projektseite, Aufgabe darüber | `testCommentOpensTheTaskInItsProject` | `comment` | `testPayloadParsingAndLinks` |
| `question` | Karte mit markierter Frage, darunter die Projektseite | `testQuestionOpensTheCardInItsProject`; Markierung: `AssignmentUITests/test6…` | `question` | `testOtherKindsKeepTheirDestinations` |
| `review` | Karte mit markiertem Review, darunter die Projektseite | `testReviewOpensTheCardInItsProject`; Markierung: `AssignmentUITests/test6…` | `review` | `testOtherKindsKeepTheirDestinations` |
| `assignment` | Projektseite, Aufgabe darüber | `AssignmentUITests/test6…` (nur iPhone) | nicht geprüft | `AssignmentTests` |
| `action_request` | "Für dich", Karte der Anfrage umrandet | `testActionRequestOpensForYouWithTheRequestCard`, `PushNavigationUITests` | `action_request` | `testBackendActionRequestPayloadOpensConfirmationInForYou` |
| Deploy wartet und Erinnerung nach 4 h (`kind` comment, `TODO_DEPLOY`) | der wartende Plan im Deploy-Blatt des Projekts; zurück die Ziele | `DeployCompareUITests/testPushTapOpensTheWaitingPlanWide*` (`scripts/deploy-ui-e2e.sh`) | - | `testDeployPayloadAndItsReminderOpenTheWaitingPlan` |
| `daily_brief` | Steuerzentrale (alle Projekte), keine Aufgabe | `testDailyBriefOpensTheCommandCenterWithoutATask` | `daily_brief` | `testBackendDailyBriefPayloadOpensCommandCenter` |
| `test`, unbekannt | öffnet nichts | nicht im Simulator (nur Zuordnung) | nicht geprüft | `testNewKindsNeverNeedIDsAndUnknownKindsStayNil` |

Stand Rückfrage/Review seit Karte E9300901: Ziel ist die Karte statt der Steuerzentrale (die Commits oben beschreiben den früheren Stand); die iPad- und Mac-Läufe für das neue Ziel stehen noch aus.

Weitere Fälle: große Schrift (`testLargeTextReachesTheSameDestinations`, Erinnerung und Rückfrage; iPad zeigt dann ein Sheet), Push zu einem noch nicht synchronisierten Projekt (`testPushForAProjectNotSyncedYetStillOpensIt`), Aktion "Erledigen" bei laufender App (`testDoneActionOfAReminderCompletesTheTaskOnTheServer`), "Später" (`PushGroupingUITests`), "Antworten"/"Öffnen" (`PushResponseUITests.testActionButtonsThatOpenTheApp`).

**Behobene Lücke (`952f102`):** Beim Tap aus der geschlossenen App öffnete sich zwar die Aufgabe, darunter lag aber die falsche Seite (Erinnerung, Kommentar: nicht das Projekt; Rückfrage, Review: nicht die Projekt-Steuerzentrale). Der Link wurde verbraucht, bevor die Projektliste geladen war; dasselbe bei einem gerade erst angelegten Projekt. Jetzt entscheidet `PushLink.readiness`: sofort, warten auf die ersten Daten, oder einmal nachladen (höchstens vier Versuche, danach das allgemeine Ziel). Rot vorher: `PushTests` 6 Fehler (`dc5aca7`), DL auf dem iPhone 6 von 8 rot (Erinnerung, Kommentar, Rückfrage, Review, große Schrift; der Nachlade-Test scheiterte erst am Testdaten-Aufruf und war nach dessen Korrektur ohne Fix rot).

**Behobene Lücke große Schrift (`c9d2c31`):** In der geöffneten Aufgabe standen "erstellt" und "zuletzt geändert" in vier schmalen Spalten und wurden abgeschnitten; bei Bedienungshilfen-Größen stehen sie jetzt untereinander (Prüfung in `testLargeTextReachesTheSameDestinations`). Nachtrag `af7d42b` (rot `bca52be`): "zuletzt geändert vor N Min." war dabei noch gekürzt und bricht jetzt um. Bilder Standard/groß, hell/dunkel, Aufgabe und Konto: `docs/screenshots/push-grosse-schrift-af7d42b/`.

### Registrierung, Berechtigung, Einstellungen

| Punkt | Beleg (AC) | Lücke |
|---|---|---|
| Kein System-Dialog von selbst; Erklärkarte nur auf Wunsch, "Nicht jetzt" bleibt | `test1PrimerCardAsksOnlyOnRequestAndStaysDismissed` | - |
| Älterer Server (404): keine Push-Bedienelemente, keine Registrierung | `test2OlderServerHidesPushControls`, UT `testOlderServerAnswers404` | - |
| Erlauben: Dialog erst nach Tap, Status "Erlaubt", Gerät beim Server (`ios`, `sandbox`, `de.linolaske.todo`) | `test3PermissionRegistrationAndSignOut` | Token von Apple nur auf dem Gerät |
| Ablehnen: "Nicht erlaubt", Knopf in die Systemeinstellungen, keine Registrierung | `test3…` mit `TODO_UITEST_PERMISSION=deny` | Sprung in die Systemeinstellungen nicht ausgelöst |
| Einmal je Sitzung und Token, erneut beim nächsten Start, ein Gerät je Token | `test3…` | Konto-Wechsel nicht in der Oberfläche |
| Abmelden widerruft das Gerät (204, nicht mehr gelistet) | `test3…` | - |
| Alle Schalter (7 Anlässe, "Inhalt anzeigen", "Zähler") speichern und zurück; Fehler: Schalter springt zurück mit Hinweis | `test4SettingsSwitchesReachTheServer` | Zähler am App-Symbol selbst nur auf dem Gerät |
| Tagesbericht-Uhrzeit bleibt nach Neustart | `PushBriefPersistenceUITests` | - |
| Einstellungen nicht ladbar (500): Hinweis und "Erneut versuchen", danach die Schalter (hell, dunkel) | `test6SettingsThatCouldNotBeLoadedOfferARetry`, UT `PushRegistrationStateTests`; Bilder `docs/screenshots/push-fehlerzustaende-9B691C3A/` | - |
| Neues Token: neues Gerät, altes Gerät dieser Installation sofort widerrufen (204, nicht mehr gelistet) | `test7NewTokenReplacesTheOldDevice`, UT `testANewDeviceReplacesTheOldOneOfThisInstallation` | echtes Token-Wechseln nur auf dem Gerät |
| Systemfehler bei der Registrierung verschwindet, sobald wieder ein Token kommt | UT `testSystemProblemGoesAwayWhenTheSameTokenArrivesAgain` | `didFailToRegister…` im Simulator nicht auslösbar |

### Offene Grenzen

- Echte Zustellung über APNs, echtes Token, echtes Antippen eines Banners, Stapeln auf dem Sperrbildschirm: nur Gerät (Anleitung unten). `PushOpenUITests` überspringt ohne Banner.
- `environment` = `production` entsteht nur im Release-Build (`#if DEBUG`), nicht automatisch geprüft.
- Mac: nur die Navigation im unsichtbaren Fenster. Die Aufnahme zeigt die rechte Aufgaben-Spalte nicht (dort zählt `model.path` aus `report.json`) und in dunkel eine helle Seitenleiste (bekannt aus `mac-window-e2e.sh`). Berechtigung und Registrierung am Mac, Kaltstart aus einer Mac-Mitteilung: nicht geprüft.
- "Erledigen" aus der geschlossenen App (REST mit gespeicherter Sitzung): nicht automatisiert (die Debug-Sitzung liegt nicht im Schlüsselbund).

## Gerätetest (nur Lino, nach dem nächsten TestFlight-Build mit `952f102`)

1. iPhone: neuen Build installieren, anmelden. Es darf **kein** Mitteilungs-Dialog von selbst kommen.
2. Einstellungen > Benachrichtigungen > "Benachrichtigungen aktivieren" > "Erlauben": Status "Erlaubt", kein Warnhinweis darunter.
3. Todolino im App-Umschalter ganz schließen, dann einen Agenten auf einer Karte eine Rückfrage stellen lassen.
4. Die Mitteilung antippen: Die Karte ist offen, die Rückfrage ist umrandet und ohne Suchen zu sehen; zurück steht die Seite **dieses** Projekts (der Server braucht dafür keinen neuen Stand).
5. "ok" oder Bildschirmfoto plus den Schritt, der abweicht, als Kommentar auf Karte D97C4918.

## Fehlersuche

- **Keine Zustellung, Einstellungen zeigen "Erlaubt":** Server-Hinweis "Push noch nicht aktiviert" sichtbar? Dann `APNS_ENABLED=true` und Schlüssel fehlen (PUSH-EINRICHTUNG im Hauptrepo). Sonst auf dem Server `App push-test <konto-id> --yes` und das Ergebnis je Gerät lesen.
- **`BadDeviceToken` / `DeviceTokenNotForTopic` im Serverlog:** Sandbox-Token an Production-Endpunkt (oder umgekehrt) bzw. falsche Bundle-ID. Debug-Builds registrieren `sandbox`, TestFlight `production`.
- **"Das Gerät konnte sich nicht für Push registrieren":** `didFailToRegisterForRemoteNotificationsWithError`. Häufig: App-ID `de.linolaske.todo` hat die Push-Capability im Developer Portal noch nicht, das Provisioning-Profil enthält kein `aps-environment` (Xcode: Signing & Capabilities neu laden / automatisches Signieren aktualisiert das Profil), oder der Simulator hat kein Token.
- **Nach Neuinstallation doppelte Geräte:** harmlos, der Server hält höchstens 20 aktive je Konto und widerruft ungültige Tokens bei APNs-Antwort 410.
- **Tap öffnet nichts:** Payload ohne `taskID`/`projectID` (Test-Nachricht) ist erwartet.

## Tests

`App/UITests/PushDeepLinkUITests`, `App/UITests/PushAccountUITests` (dazu `test6SettingsThatCouldNotBeLoadedOfferARetry`, `test7NewTokenReplacesTheOldDevice`), `scripts/mac-push-e2e.sh` (siehe "Belege je Punkt"), `TodoCore/Tests/TodoCoreTests/PushRegistrationStateTests.swift` (Token, Registrierung, Fehlerzustände, Laden der Einstellungen) und `TodoCore/Tests/TodoCoreTests/PushTests.swift` (Mock: Request-Formen, Decoding, 404 bei älteren Servern, Deep-Link- und Aktions-Mapping, Tolerance gegen fremde Payloads, neue Prefs-Schlüssel mit/ohne Server-Unterstützung, Backend-Payloads von `action_request` und `daily_brief`), Live: `LiveEtappe2Tests.testLivePushDevicesAndPrefs` (nur mit `TEST_RUNNER_TODO_LIVE_BASE_URL`). Echte Zustellung über APNs ist nicht automatisiert prüfbar (braucht Schlüssel und Gerät).
