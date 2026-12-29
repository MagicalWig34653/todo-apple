# Apple – lokaler Arbeitsplan

Globale Planung bleibt ausschließlich im Hauptrepository. Dieser Checkpoint beschreibt nur den beauftragten Runner-Arbeitsstrom im Worktree `/private/tmp/claude-501/runner-wt`, Branch `feature/runner`.

- [x] Hauptrepo-Vorgaben nur lesend prüfen, lokale Entscheidungen festhalten.
- [x] Eigenständiges Package und abstrakte Agent-/Servergrenzen anlegen.
- [x] Lokalen Zustand, Freigaben, Prozessstart und Zustandsübergänge implementieren (Validierung offen).
- [ ] Fake-Tests: Wiederanlauf, doppelte Starts, Lease-Verlust, Stop, Rückfragen und Persistenz.
- [ ] `swift build`, `swift test`, echter CLI-Read/Resume-Test mit `RUNNER_LIVE=1`.
- [ ] Grenzen und nächsten Integrationsschritt dokumentieren, Commit versuchen; kein Push.

Entscheidung aus dem Auftrag: keine echte HTTP-Anbindung vor Festlegung des parallel entwickelten Serververtrags. Lokale Pfade werden nicht an `RunnerServer` übergeben. Bei unklarer Prozessidentität nach Neustart keine PID-Signale und kein automatischer Neustart; expliziter Abgleich bleibt erforderlich.

## 26.12.2026 Karte 90421CDE: iPhone „Aufgaben“, „Suche“, „Neue Aufgabe“ wie die Web-App

- [x] Umsetzung und Bildvergleich (f-890d85e3, f-245da5d8)
- [ ] „+“ unter „Heute“: neue Aufgabe fehlt in „Heute“ (`testSegmentsCreateAndSearch` rot)
- [ ] Tempo messen, CI grün, PR mergen, interner TestFlight-Build

## B381F508 – grüne Schrift hell (24.12.2026)

- [x] App und Toddler-Katalog
- [x] iOS-Build 101 hochgeladen, „Was testen“ gesetzt, Gruppe „intern“

## 23.12.2026 Karte B381F508: Toddler-Farben mit Display P3

- [x] Farbwerte, Code, Test, Toddler-Katalog
- [x] Mac-Test (6/6) und iPhone-Durchlauf mit Bildern (hell, dunkel, Aufnahme), Push
- [x] TestFlight Build 99 (nur iOS): verarbeitet, interne Gruppe, extern zuweisbar
- [ ] Linos Entscheidung zum hellen Grün (Kontrast 3,9 / 3,6 statt 4,5)

## 23.12.2026 Karte 7BBD6482: Agenten-Büro in der Mac-App
- [x] Ansicht, Tests, Bilder, PR #162 (noch nicht gemergt).
- [x] TestFlight (Mac): Build 99 hochgeladen (nach der zweiten Abnahmerunde).

## 05.12.2026 Karte 1B8D2CE0: App im Aufbau wie die PWA
- [x] Konzept und PDF `design/app-wie-pwa/`.
- [ ] Linos Rückmeldung; vorher 65124E26 mergen.
- [ ] Schritte 1 Gerüst, 2 Für dich, 3 Karte und Chat, 4 Projekte und Board, 5 Plätze, 6 Einstellungen (je ein TestFlight-Build).

## 04.12.2026 Karte 046BF783: Telefon T2 Konzept (Echtzeit-Gespräch)
- [x] Konzept `docs/telefon-t2/KONZEPT.md` und PDF, Skizzen iPhone/Mac hell/dunkel, Messprotokoll (STATUS).
- [x] Lino: vier Fragen auf Karte 046BF783 beantwortet (4.12. 07:13), ins Konzept eingearbeitet; Nachforderung der Abnahme f-d3034000 (Kontrast, Knopf, Farbe, PDF, Anhänge) erledigt (STATUS).
- [x] Lino: Frage 7C8589C6 beantwortet (4.12. 07:18): Server ruft OpenAI selbst auf und zählt pro Nutzer, der Mac zählt nichts; im Konzept 4.4 (STATUS Nachtrag 5).
- [ ] Lino: Review mit Variantenwahl der Anzeige (A/B/C).
- [x] T1-5 (E0D21E27, Folge aus 7C8589C6 zu T1-4 044F3620): OpenAI-Stimme vom Server, Zähler pro Nutzer; Zähler je Mac und `--cloud-tts` im Runner entfallen (STATUS Nachtrag 8). Offen bei Lino: Server-Deploy mit OpenAI-Secret.
- [x] T1-4 R4 (f-034eb903): falscher Schlüssel der externen Stimme ehrlich gemeldet (PR #18).
- [ ] Umsetzung als eigener Auftrag nach dem Review.

## 30.11.2026 Karte 54B1B960: Bild-Anhaenge zoomen und in Fotos sichern (iOS)
- [x] Tests rot `784113d`, Umsetzung `f8f72f3`, Korrekturen bei grosser Schrift `15145b1`; AttachmentViewerUITests 12/12 gegen echtes Backend, hell/dunkel angesehen (STATUS).
- [x] TestFlight 0.1.1 (34) iOS ueber das Upload-Tor, VALID, Gruppe intern, "Was testen" gelesen (docs/TESTFLIGHT.md).
- [x] `testRecurrenceScreenshotsLightAndDark` (Wackler seit Build 31, hier 3/3 rot): Ursache im Test (blindes Wischen am LazyVGrid nach dem Schriftwechsel), Test robust gemacht, 3x3 gruen (STATUS).
- [ ] Lino: Geraetetest ("Was testen" 1-8).

## 29.11.2026 Karte 8D1C2B07: Abstand um "Weitergeben", Wortumbruch bei grosser Schrift
- [x] Tests rot `3985f38`, Fix `72f7a38`; Folgefehler im `FlowLayout` rot `f3f1454`, Fix `03096c7`; macOS 65/65, AssignmentUITests hell/dunkel 12/12; Bilder angesehen (STATUS).
- [x] TestFlight 0.1.1 (32) iOS und macOS ueber das Upload-Tor, VALID, Gruppe intern, "Was testen" gelesen (docs/TESTFLIGHT.md).
- [x] Volle iPhone-UI-Suite auf `03096c7`: 129, 81 gruen, 47 uebersprungen, 1 rot, im Nachlauf gruen (STATUS).
- [x] Offen (schon bei Build 31): `testRecurrenceScreenshotsLightAndDark` findet gelegentlich den Wochentag bei grosser Schrift nicht. Erledigt 30.11. (Karte 54B1B960, oben).
- [ ] Lino: Geraetetest ("Was testen" 1-4), sobald der Server die Zustaendigkeit hat.
- [ ] Offene Grenze (spaeter, eigener Auftrag): groesste Schriftstufe trennt Titel, Text und Knoepfe mit Trennstrich.

## 29.11.2026 Karte 5541A382: "Weitergeben" ueber den Antwortknoepfen
- [x] Tests rot `c3d4e3c` (macOS und iPhone), Umbau, gruen; Bilder hell/dunkel, Standard/gross angesehen (STATUS).
- [x] TestFlight 0.1.1 (31) iOS und macOS ueber das Upload-Tor, VALID, Gruppe intern, "Was testen" gelesen (docs/TESTFLIGHT.md).
- [x] Naechster Build (Brain, nicht blockierend): grosse Schrift in "Fuer mich" bricht "gestellt"/"blockiert" mitten im Wort um (schon vorher). Erledigt: Karte 8D1C2B07 (oben).
- [x] Naechster Build (Brain, nicht blockierend): Abstand unter "Weitergeben" (zu "Ja/Nein" bzw. "Annehmen") sichtbar groesser als darueber. Erledigt: Karte 8D1C2B07 (oben).
- [ ] Lino: Geraetetest ("Was testen" 1-5), sobald der Server die Zustaendigkeit hat.

## 01.12.2026 Karte 9B691C3A: Push-App-Teile ohne APNs-Schluessel
- [x] Ist-Stand gegen git log/PUSH.md belegt; Gerätetoken (altes Gerät widerrufen), Fehlerzustände (Laden mit "Erneut versuchen", Systemfehler verschwindet); Tests rot `08de765`, grün (STATUS 01.12.).
- [ ] Lino: Gerätetest mit echtem APNs (Karte 28832496, docs/PUSH.md "Gerätetest"); kommt mit dem nächsten TestFlight-Build.

## 29.11.2026 Karte E9300901: Zustaendigkeit (iOS)
- [x] "Fuer mich", "Zustaendig", "Weitergeben", Push oeffnet Karte, Schalter "Zuweisungen"; Tests rot/gruen; auf origin/main (`67ec6a5`).
- [x] TestFlight 0.1.1 (30) iOS und macOS ueber das Upload-Tor, VALID, Gruppe intern, "Was testen" gelesen (docs/TESTFLIGHT.md).
- [x] Zeile "Weitergeben" in "Fuer mich"/Karte wie PWA ueber die Antwortknoepfe (Karte 5541A382, unten).
- [ ] Lino: Server mit Zustaendigkeit einspielen, dann Geraetetest ("Was testen" c-f).
- [ ] iPad- und Mac-UI-Lauf fuer die neuen Push-Ziele.

## 28.11.2026 Karte A8BCD1F3: Fehlalarm beim Tab-Wechsel
- [x] Ursache belegt, Tests rot, Fix `8174ed8`, TodoCore/macOS/iPhone-UI gruen, auf origin/main (`080680f`).
- [x] TestFlight 0.1.1 (29) iOS und macOS ueber das Upload-Tor, VALID, Gruppe intern, "Was testen" gelesen (docs/TESTFLIGHT.md).
- [ ] Lino: Geraetetest ueber Mobilfunk (Schritte im "Was testen"-Text).

## TestFlight 0.1.1 (28) 28.11.2026 (Karte 28832496)
- [x] Offene Punkte aus 346B7A6F: Auswahl-Suite hell/dunkel 8/8, Mac-Fenster- und Push-Lauf, iPad-Lauf (Ergebnis: STATUS, Nachtrag 28.11. "TestFlight 0.1.1 (28)"); dabei Chatfeld-Fehler am Mac rot/gruen behoben (`f2b8bc8`, `758780d`).
- [x] Nummer 28 reserviert (`ced0bc0`), Archive iOS und macOS aus `758780d`, Nachweise `runtime/nachweise/todolino-apple-28.json` und `-mac-28.json`.
- [x] Upload ueber das Tor: iOS und macOS 28 VALID, Gruppe intern, "Was testen" de-DE (docs/TESTFLIGHT.md).
- [ ] Geraetetest durch Lino (docs/PUSH.md, 5 Schritte), echtes APNs.

## Konto- und Serverwechsel 28.11.2026 (Karte 346B7A6F)
- [x] Geprueft, Fehler rot/gruen behoben, E2E mit zwei Konten und zwei lokalen Backends (`scripts/ui-tests-accounts.sh`); Pruefliste: STATUS, Nachtrag 28.11.
- [ ] TestFlight: siehe Abschnitt Karte 28832496; Geraetetest mit echtem APNs offen.
- Keine API-/Servermigration, Hauptrepo unveraendert.

## "Für dich": entschiedene Bestaetigung bleibt stehen 26.11.2026 (Karte B6D004D4)
- [x] Rot (abbff6a, 63d22ca), Fix (b9b8af6, 7d42e53), E2E und Bildfolge iPhone/iPad hell/dunkel; Details: STATUS, Nachtrag.
- [ ] TestFlight erst nach Entscheidung des Brain (Upload-Tor).

## iPad hochkant und Push-Kaltstart 26.11.2026 (Karte 1A952C26)
- [x] Liste liegt nie unter dem Detail (eigene Spalte), Push-Kaltstart-Wettlauf behoben; volle iPad- und iPhone-UI-Suite 0 rot, TodoCore 487/0, macOS-Build; auf main. Details: STATUS, Nachtraege 25./26.11.
- [x] Karte ACCA073C: fortlaufender Zaehler, Version 0.1.1; iOS und macOS 0.1.1 (24) in TestFlight (VALID), Mac nutzt denselben Zaehler.
- Keine API-/Servermigration, Hauptrepo unveraendert.

## iPad-Detail-Audit 25.11.2026 (Karte ADD2CA8B)
- [x] Rot reproduziert, Ursache belegt, Fix und Test (f3ff1ed, e18de52), 12 Laeufe in Folge gruen; Details: STATUS, Nachtrag 25.11.
- [x] Karte CDDE2F5C: `BrainUITests/test1_ConsentRecordSendAndAnswer` wackelte (Testfehler: Aufnahme-Audio wird serverseitig geloescht, feste Antworttexte aus frueheren Laeufen); behoben, 10 von 10 Laeufe gruen.
- Keine API-/Servermigration, kein TestFlight, Hauptrepo unveraendert.

## Review-Fixes 17.11.2026 – Befund 1
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: unveränderlicher Client, Origin-getrennte Keychain-Einträge und Generation vor Login-Veröffentlichung; Recovery ebenfalls gebunden. Alte ungebundene Tokens werden bewusst nicht migriert (erneute Anmeldung nötig). macOS-XCTest-Target ergänzt.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 2
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: SyncEngine dauerhaft invalidiert, verspätete Feed-/Mutationsantworten vor Persistierung abgewiesen; App-Veröffentlichung durch Sitzungsgeneration und Engine-Identität geschützt. REST-Leser und Outbox ebenfalls abgegrenzt.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 3
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: 401 beendet und invalidiert die Sitzung ohne lokale Queue-/Metadatenlöschung. Erneute Anmeldung öffnet denselben server-/kontogebundenen Store; explizites Abmelden verwirft wie bisher. Regression prüft Wiederöffnung samt Outbox.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 4
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: Textentwurf behält Basisversion; nur geänderte Felder werden gesendet. Engine weist veraltete Entwurfsversion vor dem Enqueue als Versionskonflikt ab; späterer Serverkonflikt bleibt über bestehende Konflikt-Queue sichtbar. Entwurf bleibt bei Fehler erhalten.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 5
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: Outbox-Schreibvorgänge werfen Speicherfehler und nehmen fehlgeschlagene Enqueues im Speicher zurück. App bestätigt erst nach Speicherung, meldet lokalisierten Speicherfehler und behält Planung. Übergabe aus Sync-Queue löscht erst nach dauerhafter Outbox-Adoption. Bestehende Testaufrufe an throws angepasst; Auth-Mock vervollständigt.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 6
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: initiales Detail-Laden übernimmt Serverwerte nur für währenddessen unveränderte Felder. Bearbeitete Felder samt Basisversion bleiben bestehen; XCTest deckt Teilbearbeitung und unveränderten Entwurf ab.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 7
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: Chat sendet einen unveränderlichen Textstand und leert nur den noch identischen Entwurf. Regression verzögert die Antwort und schreibt währenddessen die nächste Nachricht.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 8
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: fehlgeschlagene Chat-Aufträge behalten unveränderlichen Text und Idempotenzschlüssel getrennt vom Composer. Gleicher Inhalt wiederholt denselben Auftrag; bearbeiteter Inhalt erhält einen neuen Schlüssel. Regression prüft verlorene Antwort, unveränderten Retry, Bearbeitung und Rückkehr zum Original.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Review-Fixes 17.11.2026 – Befund 9
- Branch `codex/review-fixes`; Ziel: Review 1–9, hoch zuerst. Bestätigt: Brain-Aufträge vor Versand atomar als konto-/servergetrenntes Manifest speichern; Aufnahmen in Application Support übernehmen. Wiederöffnung stellt fehlgeschlagene Aufträge mit UUID/Dateireferenz wieder her. Bestätigung oder Verwerfen entfernt Manifest-Eintrag und Audio; Start räumt unterbrochene Dateilöschung nach. Keine Backend-/Vertragsänderung. Regression: Offline-Text, Audio, Wiederöffnung, Konto-/Serverisolation, Verwerfen.
- Regressionstest zuerst geschrieben, danach minimaler Fix; ausschließlich statisch gelesen. Auf Nutzeranweisung keine Builds, Tests, Netzaufrufe oder Pushes. Keine eigenen Jobs gestartet. Prozessinventar wegen Sandbox nicht lesbar.
- Keine API-/Servermigration; nur Apple-Repository geändert. Nächster Schritt: nächster Befund, abschließend Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git) und Prüfung durch Aufrufer.

## Übergabe 17.11.2026 – Review-Fixes 1–9
- Alle neun Befunde am Code bestätigt und bearbeitet; zwölf Regressionstests zuerst geschrieben, keine ausgeführt. Ein deutscher Commit je Befund auf `codex/review-fixes`; genaue Hashes und Testbefehle: Abschlussbericht (`BERICHT-FIXES.md`, am 13.12. gelöscht, in Git).
- Statische Quell-/Git-Durchsicht und `git diff --check` ohne Befund. Keine Builds, Tests, Netzaufrufe, Pushes oder eigenen Jobs. Prozessinventar sandboxbedingt unbekannt. Keine Vertrags-/Servermigration, Hauptrepo nur gelesen.
- Neues macOS-XCTest-Target muss vom Aufrufer mit XcodeGen erzeugt werden. Ungebundene alte Tokens nicht migriert: erneute Anmeldung nötig. Brain-Manifest zusätzlich, bestehende Sync-/Outbox-Pfade unverändert.
- `.workspace.local.json` fehlt hier; Originaldatei verweist auf veraltete Documents-Pfade. Hauptrepo unter `~/Development/PhpstormProjects/todo` gelesen.
- Keine bekannten verbleibenden Implementierungsbefunde aus 1–9; Kompilierung, Testausführung, Gerät/Keychain/Sandbox bleiben ausdrücklich offen. Alle beauftragten Änderungen einschließlich Bericht werden lokal committet. Nächster Schritt: Aufrufer führt Befehle im Bericht und betroffene Apple-Builds aus.

## „Neue Nachrichten an dich“ in „Für dich“ (08ACA0F2, 16.12.2026)

- [x] Abschnitt und „Gespräch öffnen“ (iPhone, iPad, Mac), Tests erst rot, dann grün.
- [x] TestFlight-Build 71 mit „Was testen“ (16.12.2026).
