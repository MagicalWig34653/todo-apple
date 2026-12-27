# TestFlight-Vorbereitung (iOS)

Stand 27.10.2026. Dieses Repository bereitet den Build vor; Upload nur mit `TODO_UPLOAD=1`.

## Build 110 iOS – Knöpfe wirken sofort (`4C2C3685`, f-0ac6e07f), archiviert, noch nicht hochgeladen

- Stand `55e1b8a0` (Zweig `brain/tf-4c2c3685` = PR #214 plus Stand von Build 109), 27.12.2026. Archiv `/Volumes/S970evo/orchestrator-auslagerung/tmp/todolino-tf-110/`, `codesign` ok, `ITSAppUsesNonExemptEncryption=false`. Ersetzt Build 109.
- Wartet auf das Upload-Tor: `orchestrator/runtime/nachweise/todolino-apple-110.json`, danach `4C2C3685/upload-befehl.sh`.

## Build 109 iOS – „Für dich“ wie die Web-App (`59C7CAC4`, f-b05db2ca), archiviert, noch nicht hochgeladen

- Stand `df04560` (PR #201), ersetzt den nie hochgeladenen Build 106. Archiv `/Volumes/S970evo/orchestrator-auslagerung/tmp/todolino-tf-109/`, `codesign` ok, `ITSAppUsesNonExemptEncryption=false`.
- Wartet auf das Upload-Tor: `orchestrator/runtime/nachweise/todolino-apple-109.json`, danach `f-b05db2ca/upload-befehl.sh`.

## Build 105 iOS – Neustart-Rest (`C5E985D4`, f-2db08930), nicht hochgeladen

- Nummer 105 reserviert, **kein gültiges Archiv und kein Upload**: der E2E-Test des Neustarts ist in CI rot („erstes Öffnen in 4,5 s“), die Abzeichen sind nach dem Start noch kurz rot, PR #185 ist noch nicht in `main`.
- Entwurf „Was testen“ und Belege: `orchestrator/runtime/nachweise/f-2db08930/`.

## Build 102 iOS und macOS – gespeicherte Filter wie in der Web-App (`5B836055`, f-c8d4efab), hochgeladen 24.12.

- 0.1.1 (102) aus `62afe75` (PR #174) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Enthält auch den Stand von Build 101.
- Upload nach grünem Upload-Tor. Beide `VALID`, Gruppe „intern“, Exportkonformität ohne eigene Verschlüsselung, „Was testen“ (de-DE) zurückgelesen, extern `READY_FOR_BETA_SUBMISSION`. iOS-Build `842d4e6f-b16d-4455-930f-da576c9f9155`, Mac-Build `3e4c323b-a538-4ccd-9e3a-f61081cc91b1`. Protokolle `orchestrator/runtime/nachweise/f-c8d4efab/asc-ios-102.log` und `asc-mac-102.log`.

## Build 101 iOS – grüne Schrift dunkelgrün (`B381F508`, f-17fd8d3d), hochgeladen

- Stand `c693808` (in `main` mit PR #171), 24.12.2026 nach dem Upload-Tor hochgeladen: Build-ID `fc2f3f18-1038-4d52-a469-620b81b51376`, `VALID`, interne Gruppe „intern“ (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION` (nichts eingereicht), „Was testen“ de-DE gesetzt und gelesen. Ersetzt das nie hochgeladene Archiv von Build 100.
- Ungeprüft: Installation auf einem echten iPhone.

## Build 103 iOS – ohne Laden und Springen (`C5E985D4`, f-486944e5), archiviert, noch nicht hochgeladen

- Stand `91452ed` (iOS 0.1.1 (103), Signatur geprüft), mit dem Stand von Build 102 (gespeicherte Filter). Archiv `/Volumes/S970evo/orchestrator-auslagerung/tmp/todolino-tf-103/`.
- Wartet auf das Upload-Tor (Bildsichtung Brain): `orchestrator/runtime/nachweise/todolino-apple-103.json`, danach `f-486944e5/upload-befehl.sh`.
- Build 100 ist überholt und wird nicht hochgeladen.

## Build 98 – „Erledigt“ klappt immer zu und auf (`CB3212DB`, f-3bf5312b)

- macOS 0.1.1 (98) ist auf TestFlight (aus `10b2e23`, hochgeladen vom Auftrag Agenten-Büro) und enthält die Korrektur: `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“, extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ wurde am 23.12. um den Absatz zu „Erledigt“ ergänzt und zurückgelesen.
- iOS 0.1.1 (98) ist **noch nicht archiviert und nicht hochgeladen**: Stand `21a41f7` (Branch `release/ios-done-toggle-cb3212db`) = Build 96 plus Korrektur, ohne Geräte-Look. Nach der Bildsichtung: `orchestrator/runtime/nachweise/todolino-apple-cb3212db/upload-befehl.sh`.

## Build 95 iOS – Löschen nur nach Rückfrage (`0149A439`), durch Build 96 ersetzt, nie hochgeladen

- Die Rückfrage (PR #149) steckt in Build 96 (`02701c2`), siehe dort. „Was testen“ von Build 96 wurde am 23.12. um die Löschschritte ergänzt und zurückgelesen.

## Build 99 macOS – Agenten-Büro, zweite Abnahmerunde (7BBD6482, f-b0930e90), hochgeladen

- Ersetzt Build 98. Mac 0.1.1 (99) aus `fdd5353` (PR #162), 23.12.2026 19:02 nach grünem Upload-Tor hochgeladen: Build-ID `cbf4638a-a8ee-47d1-a2d7-4b5c327a17bd`, `VALID`, `usesNonExemptEncryption=false`, interne Gruppe "intern" (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION` (keine externe Gruppe, nichts eingereicht), "Was testen" (`de-DE`) gesetzt. Nachweise `orchestrator/runtime/nachweise/todolino-apple-mac-99.json` und `f-b0930e90/`. Nicht geprüft: Installation auf einem Mac.

## Build 98 macOS – Agenten-Büro nach der Abnahme (7BBD6482, f-b0930e90), hochgeladen

- Ersetzt Build 97. Mac 0.1.1 (98) aus `10b2e23` (PR #162), 23.12.2026 15:57 nach grünem Upload-Tor hochgeladen: Build-ID `3ad407bd-4e99-431b-bf40-93b911b6f487`, `VALID`, `usesNonExemptEncryption=false`, interne Gruppe "intern" (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION` (keine externe Gruppe, nichts eingereicht), "Was testen" (`de-DE`) per `asc` gelesen und gleich der Datei. Nachweise `orchestrator/runtime/nachweise/todolino-apple-mac-98.json` und `f-b0930e90/`. Nicht geprüft: Installation auf einem Gerät, Live-Server.

## Build 97 macOS – Agenten-Büro (7BBD6482, f-b0930e90), hochgeladen

- Mac 0.1.1 (97) aus `7494fdc` (PR #162) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Kein iOS-Build (Funktion gibt es nur am Mac).
- 23.12.2026 13:04 nach grünem Upload-Tor hochgeladen: Build-ID `ba28df14-cca3-4cd4-9696-18354122f54e`, `VALID`, `usesNonExemptEncryption=false`, interne Gruppe "intern" (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION` (keine externe Gruppe, nichts eingereicht), "Was testen" (`de-DE`) per `asc` gelesen und gleich der Datei. Nachweise `orchestrator/runtime/nachweise/todolino-apple-mac-97.json` und `f-b0930e90/`. Nicht geprüft: Installation auf einem Gerät, Live-Server.

## Build 96 – Fälligkeits-Vorwahlen mit Abnahme-Korrekturen (1EFDA6B6), iOS und macOS hochgeladen

Ersetzt Build 94 (1EFDA6B6). iOS: Upload am 22.12.2026, Build-ID `91e3f8a8-0f15-46a9-b977-f506cdca2577`, `VALID`, `usesNonExemptEncryption=false`, interne Gruppe "intern", extern `READY_FOR_BETA_SUBMISSION`, "Was testen" (`de-DE`) gesetzt und gelesen. Mac: Upload am 23.12.2026 über das Upload-Tor, Build-ID `73b532a7-0745-43f6-adf8-2055030463e0`, `VALID`, `usesNonExemptEncryption=false`, interne Gruppe "intern", extern `READY_FOR_BETA_SUBMISSION`, "Was testen" (`de-DE`) gesetzt und wortgleich gelesen.

## Build 94 – Fälligkeits-Vorwahlen (1EFDA6B6), überholt, nicht hochladen

- iOS und macOS 0.1.1 (94) aus `d7feecc` archiviert (`/private/tmp/todolino-tf-due`), `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`.
- Wartet auf das Upload-Tor (Bildsichtung Brain). Nachweise `orchestrator/runtime/nachweise/todolino-apple-94.json` und `todolino-apple-mac-94.json`, danach `todolino-apple-94/upload-befehl.sh`, „Was testen“ aus `was-testen.txt`, interne Gruppe zuweisen.

## Build 94 iOS – Abmelden fragt bei ungesendeten Änderungen (`0B4637C0`, f-51802a6d), überholt, nicht hochladen

- Die Nummer 94 wurde zweimal vergeben (parallele Branches). Die Änderung ist mit Build 96 in TestFlight: `02701c2` enthält PR #146 (`196c7cb`), Build-ID `91e3f8a8-0f15-46a9-b977-f506cdca2577`, `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“, extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ enthält die Prüfschritte zur Abmelde-Frage und zur Lösch-Frage (`0149A439`); ein paralleler Auftrag hatte den Abmelde-Absatz am 22.12. überschrieben, am 23.12. um 01:43 wieder ergänzt und zurückgelesen (`orchestrator/runtime/nachweise/f-51802a6d/was-testen-gelesen.txt`). Vor jedem Ändern den Live-Text lesen und ergänzen, nicht aus der eigenen Datei ersetzen.

## Build 92 iOS – Assistenten-Konten mit Ladezustand (`5EFACBBD`, f-170164d3), noch nicht hochgeladen

- 0.1.1 (92) aus `6750d07` (PR #141) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Nur iOS. Ersetzt Build 90, enthält auch den Stand von Build 91.
- Wartet auf das Upload-Tor (Bildsichtung Brain). Nachweis `orchestrator/runtime/nachweise/todolino-apple-92.json`, danach `…/todolino-apple-92/upload-befehl.sh`, „Was testen“ aus `was-testen.txt`, interne Gruppe zuweisen. Archiv `/private/tmp/todolino-tf-5efac/Todo-iOS.xcarchive`.

## Build 90 iOS – Assistenten-Konten in den Einstellungen (`5EFACBBD`, f-170164d3), durch Build 92 ersetzt, nie hochgeladen

- 0.1.1 (90) aus `34982f3` (PR #138) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Nur iOS.
- Wartet auf das Upload-Tor (Bildsichtung Brain). Nachweis `orchestrator/runtime/nachweise/todolino-apple-90.json`, danach `…/todolino-apple-90/upload-befehl.sh`, „Was testen“ aus `was-testen.txt`, interne Gruppe zuweisen. Archiv `/private/tmp/todolino-tf-5efac/Todo-iOS.xcarchive`.

## Build 89 (22.12.2026, `67DE135B` Nachforderung und `35024EC5`)
Nur iOS 0.1.1 (89) aus `6db0193` archiviert und geprüft; Upload offen bis zur Bildsichtung durch das Brain (`runtime/nachweise/todolino-apple-89.json`, Befehl `todolino-apple-89/upload-befehl.sh`). Ersetzt die nie hochgeladenen Builds 85 und 86 (87 und 88 sind andere Aufträge). „Was testen“ steht in `todolino-apple-89/was-testen.txt`.
## Build 87 iOS – Ereigniszeilen, „erledigt“ nur einmal (35024EC5, f-d2bc91db Nachforderung), noch nicht hochgeladen

- 0.1.1 (87) aus `48332b9` (App-Code PR #129 plus Buildzähler) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Nur iOS. Ersetzt Build 85 (nie hochgeladen); Build 86 gehört zur Karte 67DE135B.
- Wartet auf das Upload-Tor (Bildsichtung Brain). Nachweis `orchestrator/runtime/nachweise/todolino-apple-87.json`, danach `…/todolino-apple-87/upload-befehl.sh`, „Was testen“ aus `was-testen.txt`, interne Gruppe zuweisen. Archiv `/private/tmp/todolino-tf-35024/Todo-iOS.xcarchive`.

## Build 86 (21.12.2026, `67DE135B` und `35024EC5`)
Nur iOS 0.1.1 (86) aus `27fdb7d` archiviert und geprüft, Upload offen bis zur Bildsichtung durch das Brain (`runtime/nachweise/todolino-apple-86.json`, Befehl `todolino-apple-86/upload-befehl.sh`). Ersetzt den nie hochgeladenen Build 85. Danach „Was testen“ (`todolino-apple-86/was-testen.txt`) setzen und die interne Gruppe prüfen.

## Build 85 iOS – Ereigniszeilen im Projekt-Chat (35024EC5, f-d2bc91db), noch nicht hochgeladen

- 0.1.1 (85) aus `07a88e6` (App-Code PR #124 plus Buildzähler, PR #125) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Kein Mac-Build (Karte: iOS-App).
- Wartet auf das Upload-Tor (Bildsichtung Brain). Nachweis `orchestrator/runtime/nachweise/todolino-apple-85.json`, danach `…/todolino-apple-85/upload-befehl.sh`, „Was testen“ aus `was-testen.txt`, interne Gruppe zuweisen. Archiv `/private/tmp/todolino-tf-35024/Todo-iOS.xcarchive`.

## Build 82 iOS – Wartende Deploys im Überblick (92516C58, f-6cf94bea), noch nicht hochgeladen

- 0.1.1 (82) aus `4cb0ff8` (App-Code `bb732bc` plus Buildzähler, PR #117) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Kein Mac-Build (Karte: iOS-App).
- Ersetzt Build 81 (nicht hochladen: Befunde der Abnahme).
- Wartet auf das Upload-Tor (Sichtung Brain). Nachweis `orchestrator/runtime/nachweise/todolino-apple-82.json`, danach `…/todolino-apple-82/upload-befehl.sh`, „Was testen“ aus `was-testen.txt`, interne Gruppe zuweisen. Archiv `/private/tmp/todolino-tf-82/Todo-iOS.xcarchive`.

## Build 77 iOS – VoiceOver sagt die Reiter-Zahl (A3A7ACFA, f-a9326835), noch nicht hochgeladen

- 0.1.1 (77) aus `9614939` (PR #109) archiviert: `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`. Kein Mac-Build (Reiter nur iPhone).
- Wartet auf das Upload-Tor (Sichtung Brain). Nachweis `orchestrator/runtime/nachweise/todolino-apple-77.json`, Archiv `/private/tmp/todolino-tf-a3a7/Todo-iOS.xcarchive`.

## Upload 17.12.2026 – Vier Chat-Lücken zur Web-App (135EF4F8, E98B659A, BD823DC0, 6086C2C7, f-4250ec25)

- iOS und macOS 0.1.1 (76) aus `5b06d8a` (PR #106; danach im PR nur noch ein Mac-Test). iOS-Build-ID `45ab1eb1-a578-49c0-9847-fdfe01d1de26`.
- Über das Upload-Tor (Bildsichtung Brain, eine Nachforderung) und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 76, `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`.
- „Was testen“ `de-DE` setzt das Brain nach der Verarbeitung (Texte in `orchestrator/runtime/nachweise/todolino-apple-76/`).
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-76.json` und `todolino-apple-mac-76.json`.

## Upload 17.12.2026 – Bedienungshilfen: Aufklapper-Zustand und größte Schrift (C98E4DD3, 152847DF, f-dbf2bcf3)

- iOS und macOS 0.1.1 (75) aus `296c52a` (PR #104; Buildzähler im PR enthalten).
- Über das Upload-Tor (Bildsichtung Brain) und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 75, `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`, Mac arm64 und x86_64 mit Sandbox.
- „Was testen“ `de-DE` setzt das Brain nach der Verarbeitung (Texte in `orchestrator/runtime/nachweise/todolino-apple-75/`).
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-75.json` und `todolino-apple-mac-75.json`.

## Upload 16.12.2026 – Messwerte je Wortwechsel aus dem Gespräch (017E91CF, f-33742ffe)

- iOS 0.1.1 (74) aus `bd8dc75` (main nach PR #100, darüber nur der Buildzähler). Build-ID `ea35a33a-6d67-4b29-a7ca-58b6de1214e7`. Kein Mac-Build (Telefonton nur iOS).
- Über das Upload-Tor (Freigabe Brain, keine sichtbare Änderung) und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 74, `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`.
- `asc`: `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“ (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`, nichts eingereicht. „Was testen“ `de-DE` gesetzt und wortgleich zurückgelesen.
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-74.json`.

## Upload 16.12.2026 – Angenommener Anruf sagt dem Server, welcher es war (6B48648C, f-83ac3706)

- iOS 0.1.1 (73) aus `0b28da8` (main nach PR #99, darüber nur der Buildzähler). Build-ID `01d955ab-9b36-4871-bddb-7d3674d5b6d5`. Kein Mac-Build (CallKit nur iOS).
- Über das Upload-Tor (Freigabe Brain, keine sichtbare Änderung) und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 73, `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`.
- `asc`: `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“ (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`, nichts eingereicht. „Was testen“ `de-DE` gesetzt und zurückgelesen.
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-73.json`.

## Upload 16.12.2026 – Anrufkarte erst, wenn das Gespräch nicht zustande kommt (EE26B1A2, f-d485c92c)

- iOS 0.1.1 (72) aus `7ed7a25` (App-Code gleich main nach PR #98). Build-ID `15deb5fd-8de3-4502-8007-287c2f4b8802`. Kein Mac-Build (CallKit nur iOS).
- Über das Upload-Tor (Bildsichtung Brain) und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 72, `codesign --verify --deep --strict` ok, `ITSAppUsesNonExemptEncryption=false`.
- `asc`: `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“ (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`, nichts eingereicht. „Was testen“ `de-DE` gesetzt und wortgleich zurückgelesen.
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-72.json`.

## Upload 16.12.2026 – „Neue Nachrichten an dich“ in „Für dich“ (08ACA0F2)

- iOS und macOS 0.1.1 (71) aus `bb83d3c` (PR #97). Build-IDs: iOS `d355ac62-9544-40d6-b85b-416a14768856`, macOS `74a9c4d6-95b8-44d2-be34-c720d738ab79`.
- Über das Upload-Tor (Bildsichtung Brain) und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 71, `codesign --verify` ok, App-Icon, Verschlüsselungsangabe; Mac arm64 und x86_64 mit Sandbox.
- `asc`: beide `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“ (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ `de-DE` gesetzt und wortgleich zurückgelesen.
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-71.json` und `todolino-apple-mac-71.json`.

## Upload 16.12.2026 – Build 70 iOS und macOS (14B4D9C5, f-7526ac44)

- 0.1.1 (70) aus `cf79a86`: Chat-Mitteilung antippen öffnet den Projekt-Chat (auch bei beendeter App); iOS zusätzlich seit 65: angenommener Anruf öffnet das Gespräch (6135A4BD).
- Über das Upload-Tor und `testflight-upload.sh` hochgeladen (der Aufruf nach `--` muss direkt `xcodebuild -exportArchive` sein, `sparsam` gehört davor). `asc`: beide `VALID`, `usesNonExemptEncryption=false`, intern `IN_BETA_TESTING`, extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ `de-DE` gesetzt und wortgleich zurückgelesen. Build-IDs iOS `684f1838-139d-48ff-8c96-980758d9cc56`, macOS `83c2f813-4bc3-4293-a10a-08dee7d1ef8d`.
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-70.json`, `todolino-apple-mac-70.json`, Ordner `todolino-apple-70/`.

## Upload 16.12.2026 – Widerspruchsfreie Hinweise in „Dieser Mac“ (1B8250E4, Abnahme Runde 2)

- macOS 0.1.1 (69) aus `c37f956` (PR #93). Build-ID `6f2daf47-5192-482b-bbd1-bed39ee66f8f`. Enthält auch PR #92.
- Über das Upload-Tor und `testflight-upload.sh` hochgeladen. `asc`: `VALID`, `usesNonExemptEncryption=false`, intern `IN_BETA_TESTING`, extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ `de-DE` gesetzt und wortgleich zurückgelesen.
- „Anleitung öffnen“ führt auf `docs/DIESER-MAC-EINRICHTEN.md`; Runner und Wächter weiter nur per Terminal (Frage 11F266C4).
- Nachweis `orchestrator/runtime/nachweise/todolino-apple-mac-69.json`.

## Upload 16.12.2026 – Anleitung bei fehlendem Runner oder veralteter Menüleiste (1B8250E4)

- macOS 0.1.1 (68) aus `f699237` (PR #91). Build-ID `90e765b4-1e5b-4d5a-a5aa-f03cada6c47e`. Enthält PR #92 nicht (später gemergt).
- Über das Upload-Tor und `testflight-upload.sh` hochgeladen. `asc`: `VALID`, `usesNonExemptEncryption=false`, intern `IN_BETA_TESTING`, extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ `de-DE` gesetzt und wortgleich zurückgelesen.
- Vor dem Test im Terminal Wächter und Runner neu installieren (steht in „Was testen“). Per Klick geht das noch nicht (Frage 11F266C4).
- Nachweis `orchestrator/runtime/nachweise/todolino-apple-mac-68.json`.

## Upload 15.12.2026 – Einrichten ohne Terminal (1B8250E4)

- macOS 0.1.1 (67) aus `86eb5bd` (PR #90 `de2e286`). Build-ID `57efcb68-e2b2-45f2-8601-c4ce2ac77b7c`. Nummer 66 wurde archiviert, aber nicht hochgeladen (Text der Rückfrage beim Entkoppeln danach ergänzt).
- Nach Bildsichtung des Brain über das Upload-Tor und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 67, arm64 und x86_64, `codesign --verify` ok, Sandbox und App-Gruppe, App-Icon, Verschlüsselungsangabe, kein `--watchdog-probe`.
- App Store Connect per `asc` geprüft: `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“ (`IN_BETA_TESTING`, bekommt jeden Build von selbst), extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ für `de-DE` gesetzt und zurückgelesen.
- Für den Mac-Test braucht es Todolino Wächter ab PR #9 und den Runner aus diesem Stand (`scripts/install-runner.sh`).
- Nachweis `orchestrator/runtime/nachweise/todolino-apple-mac-67.json`.

## Upload 11.12.2026 – Markdown im Assistenz-Chat (F5347950)

- iOS und macOS 0.1.1 (60) aus `843fe4b` (Merge PR #76 `b7769c4` plus Zähler-Commit). Build-IDs: iOS `88e1929e-ad14-4fe6-8709-3a4444adb9e6`, macOS `46874108-fc52-471b-b4a0-65d42517da67`.
- Nach Bildsichtung des Brain über das Upload-Tor und `testflight-upload.sh` hochgeladen. Archivprüfung: Version 60, `codesign --verify` ok, Verschlüsselungsangabe; Mac arm64 und x86_64 mit Sandbox.
- App Store Connect per `asc` geprüft: beide `VALID`, `usesNonExemptEncryption=false`, Gruppe „intern“ (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ für `de-DE` gesetzt und zurückgelesen.
- Nachweise `orchestrator/runtime/nachweise/todolino-apple-60.json`, `todolino-apple-mac-60.json`, Ordner `todolino-markdown/`.
- Mac-Archiv in einem Worktree braucht wieder die kopierte `Signing.local.xcconfig` (siehe Stolperstein unten).

## Upload 10.12.2026 – Menüleistenverbindung (B5558C70)

- macOS 0.1.1 (58) aus `09b9a587f36a18fa48ea862752d84ecba4fe4899`, auf main über PR #74 (`2e8f6e4`). Build-ID `93103d94-30a6-490b-aa4f-10482155c080`.
- Nach Bildsichtung des Brain über das Upload-Tor und `testflight-upload.sh` hochgeladen. Die Archivprüfung belegt arm64 und x86_64, Sandbox und App-Gruppe, App-Icon und Verschlüsselungsangabe. Der lokale Distributionsexport behält Sandbox und App-Gruppe und setzt APNs auf `production`. Nach dem Upload ergänzt Xcode in der Archiv-Info.plist den Auslieferungsvermerk.
- App Store Connect per `asc` geprüft. Verarbeitung `VALID`, `usesNonExemptEncryption=false`, Mitglied der Gruppe „intern“ (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ für `de-DE` gesetzt und wortgleich zurückgelesen.
- Nachweis `orchestrator/runtime/nachweise/todolino-apple-mac-58.json`. Für den Mac-Gerätetest braucht es Todolino Wächter ab PR #2 im Wächter-Repo.

## Version und Buildnummern (seit 26.11.2026, Karte ACCA073C)
- Version `0.1.1` (`MARKETING_VERSION` in `App/Config/Base.xcconfig`).
- Buildnummern laufen fortlaufend, **nie nach Datum**. `CURRENT_PROJECT_VERSION` in derselben Datei ist die zuletzt vergebene Nummer (Start 23 = Zahl der iOS-Builds unter 0.1.0, erster neuer Build 24). Ein Zaehler fuer iOS und macOS.
- `scripts/build-number.sh current|next|pick`; die beiden Archivskripte rufen `pick` auf: mit `TODO_UPLOAD=1` oder `TODO_ARCHIVE_ONLY=1` wird die naechste Nummer reserviert und nur `Base.xcconfig` committet; `TODO_BUILD_NUMBER=<n>` nimmt eine schon vergebene Nummer (zweite Plattform desselben Stands, eine hoehere wird abgelehnt); sonst (Trockenlauf, `TODO_UNSIGNED=1`) die aktuelle ohne Commit.
- Eine reservierte Nummer bleibt verbraucht, auch wenn Build oder Upload scheitern. Vor dem Reservieren auf dem aktuellen `main` stehen, den Zaehler-Commit sofort mit pushen (sonst vergibt ein anderer Checkout dieselbe Nummer) und vorher mit `asc builds list --app 6827512177 --paginate` gegenpruefen. `ExportOptions.plist` hat `manageAppVersionAndBuildNumber=false`: Xcode aendert die Nummer nie still, App Store Connect lehnt eine doppelte ab.
- Mac-Regel (Probe 26.11.2026): App Store Connect hat macOS 0.1.1 (24) angenommen (`VALID`), obwohl unter 0.1.0 schon 2611172211 lag. Der Mac nutzt also denselben Zaehler wie iOS; beide Plattformen eines Stands duerfen dieselbe Nummer tragen. Belegt ist das nur fuer den Wechsel auf eine neue Version: unter 0.1.0 nichts mehr hochladen; lehnt Apple je eine Mac-Nummer ab, Fehlertext hier festhalten und die Regel neu waehlen.
- Test: `scripts/build-number-selftest.sh` (Wegwerf-Repo, `xcodegen`/`xcodebuild` als Stubs).

### Upload ueber das Tor
1. Archiv mit reservierter Nummer: `TODO_TEAM_ID=J2DU2P47XW TODO_ARCHIVE_ONLY=1 TODO_OUT_DIR=<Ordner ausserhalb von Documents> scripts/testflight-archive.sh` (Mac: `scripts/testflight-archive-mac.sh`).
2. Nachweis nach `~/Development/orchestrator/runtime/nachweise/`, Freigabe durch das Brain (`upload-tor.py pruefen`).
3. Export mit `destination=upload` ausschliesslich ueber `~/Development/orchestrator/tools/testflight-upload.sh <projekt> <build> <archiv> -- xcodebuild -exportArchive ...`.

## Was im Repo vorbereitet ist
- `App/Config/Base.xcconfig`: `TODO_BUNDLE_ID_PREFIX` (`de.linolaske.todo`), `DEVELOPMENT_TEAM` (leer), `MARKETING_VERSION` und `CURRENT_PROJECT_VERSION` (siehe oben). Lokale Werte in `App/Config/Signing.local.xcconfig` (gitignored, Vorlage: `Signing.local.xcconfig.example`).
- Bundle-IDs: iOS = `<Prefix>` selbst (`de.linolaske.todo`), macOS `<Prefix>.mac`, watchOS `<Prefix>.watch` (project.yml). Team-ID `J2DU2P47XW` nur in der gitignorierten `Signing.local.xcconfig`.
- `App/Shared/PrivacyInfo.xcprivacy`: kein Tracking, keine gesammelten Datentypen deklariert, Required-Reason-API UserDefaults (CA92.1, Server-Adresse). Vor Release gegen tatsaechliche Datennutzung (Server-Konto, Aufgabeninhalte) in App Store Connect "App-Datenschutz" abgleichen.
- Exportcompliance: `ITSAppUsesNonExemptEncryption = NO` (nur Standard-HTTPS/System-Kryptografie). Bei Aenderung (eigene Kryptografie) neu bewerten.
- Info.plist-Texte (deutsch): `NSFaceIDUsageDescription`, `NSLocalNetworkUsageDescription`. `NSMicrophoneUsageDescription` (Brain-Verlauf) und seit 30.11.2026 (Karte 54B1B960) `NSPhotoLibraryAddUsageDescription` (iOS, "In Fotos sichern", nur Hinzufuegen; die Mediathek wird nicht gelesen). Kamera wird nicht genutzt.
- `ExportOptions.plist`: Methode `app-store-connect`, Team-ID als Platzhalter `TEAM_ID_PLACEHOLDER` (das Skript setzt sie aus `TODO_TEAM_ID`).
- `scripts/testflight-archive.sh`: xcodegen, `xcodebuild archive`, `-exportArchive`. Umgebung: `TODO_TEAM_ID` (Pflicht), optional `TODO_BUNDLE_PREFIX`, `TODO_BUILD_NUMBER`, `TODO_VERSION`, `TODO_OUT_DIR`, `TODO_ARCHIVE_ONLY`. `TODO_UNSIGNED=1` archiviert nur unsigniert (Pruefung).
- (Ueberholt am 22.12.2026, seitdem Logo B2 aus `App/Icon/Assets.xcassets`.) App-Icon "Bausteine" (seit 26.11.2026, Karte 950D1506): `App/Icon/AppIcon.icon` ist eine unveraenderte Kopie von `design/icon/Todo.icon` aus dem Hauptrepo (einzige Quelle; Aenderungen dort, dann `UEBERGABE-APPLE.md` folgen). `project.yml` bindet es in iOS, macOS und watchOS ein (`ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`). Pruefung: `scripts/check-icon.py [--render-dir <Ordner>] [--app <gebaute .app>]` (Paket, Targets, `ictool`-Render, gebaute Bundles; headless).

## Associated Domains / Passkeys (aktiv)
`App/Config/Todo.entitlements` (`webcredentials:todo.linolaske.de`) ist ueber `CODE_SIGN_ENTITLEMENTS` in `project.yml` fuer Todo-iOS und Todo-macOS eingebunden. Die RP-ID/Passkey-Domain ist `todo.linolaske.de`.

### apple-app-site-association (AASA)
Fertige Datei: `docs/aasa/apple-app-site-association` (Team `J2DU2P47XW`, appID `J2DU2P47XW.de.linolaske.todo` (iOS+macOS, Universal Purchase)). Auf `todo.linolaske.de` ausliefern unter `https://todo.linolaske.de/.well-known/apple-app-site-association`: HTTPS mit gueltigem Zertifikat, ohne Dateiendung, `Content-Type: application/json`, kein Redirect, oeffentlich erreichbar. Apple holt die Datei ueber sein CDN (Aenderungen brauchen u. U. Stunden/Tage; fuer Entwicklung `?mode=developer` bei Entwicklungs-Signierung mit `webcredentials:todo.linolaske.de?mode=developer`). Status: Datei liegt im Repo, auf dem Server noch NICHT ausgeliefert/geprueft.

## Pruefung (27.10.2026)
`TODO_UNSIGNED=1 TODO_OUT_DIR=/private/tmp/claude-501/tfout scripts/testflight-archive.sh`: ARCHIVE SUCCEEDED (generic iOS, CODE_SIGNING_ALLOWED=NO). Im Archiv: Bundle-ID `example.todo.ios` (damals Platzhalter), 0.1.0 (1), Encryption false, Usage-Texte und `PrivacyInfo.xcprivacy` vorhanden. Signierter Export und Upload nicht geprueft (keine Team-ID).

## Signierter Lauf (27.10.2026, Team J2DU2P47XW)
`TODO_TEAM_ID=J2DU2P47XW scripts/testflight-archive.sh` mit `-allowProvisioningUpdates` (Xcode-Konto):
- App-ID `de.linolaske.todo` wurde automatisch angelegt (Profil "iOS Team Provisioning Profile: de.linolaske.todo" in `~/Library/Developer/Xcode/UserData/Provisioning Profiles`; Entitlement Associated Domains im Profil). Archiv: ARCHIVE SUCCEEDED, Entwicklungs-Signatur (Apple Development).
- Export `app-store-connect`: EXPORT SUCCEEDED. IPA signiert mit "Apple Distribution: Lino Laske (J2DU2P47XW)" (Cloud-managed, von Xcode automatisch erzeugt), Profil "iOS Team Store Provisioning Profile: de.linolaske.todo", `get-task-allow=false`, `webcredentials:todo.linolaske.de` in den Entitlements, Version 0.1.0 (1). Es fehlt also kein Distribution-Zertifikat.
- Nichts hochgeladen. App-Store-Connect-Eintrag existiert noch nicht (Nutzer legt ihn an, Bundle-ID `de.linolaske.todo`).
- Stolperstein: Mit Standard-Ausgabe `build/testflight` im Ordner "Documents" scheitert CodeSign ("resource fork, Finder information, or similar detritus not allowed", iCloud/File-Provider-Attribute). Loesung: `TODO_OUT_DIR` ausserhalb von Documents setzen, z. B. `TODO_OUT_DIR=/private/tmp/tfout`.
- Der Skriptlauf dauert (Icon-Compile) ueber 2 Minuten.

## Manuell durch den Nutzer
1. Erledigt: Team-ID `J2DU2P47XW` in `Signing.local.xcconfig` (lokal) und als `TODO_TEAM_ID`.
2. Erledigt: App-ID `de.linolaske.todo` angelegt (siehe oben). Im Developer-Portal pruefen, dass Capability "Associated Domains" an der App-ID aktiv ist.
3. App Store Connect: App-Eintrag mit dieser Bundle-ID anlegen; Datenschutz-Angaben und Exportcompliance beantworten; interne Tester einladen.
4. Domain + Passkeys: Domain/RP-ID festlegen (HTTPS), `https://<domain>/.well-known/apple-app-site-association` ausliefern, JSON ohne Dateiendung, `Content-Type: application/json`, Inhalt siehe `docs/aasa/apple-app-site-association`; Entitlement aktivieren (siehe oben). Server muss HTTPS bieten (der lokale `NSAllowsLocalNetworking`-Ausnahmepfad reicht fuer TestFlight nicht fuer entfernte Server).
5. Build: siehe "Version und Buildnummern"; die Nummer vergibt das Skript.
6. Upload (manuell): Transporter.app mit der IPA aus `build/testflight/export`, oder `xcrun altool --upload-app -f <ipa> -t ios --apiKey <KEY> --apiIssuer <ISSUER>` (API-Key aus App Store Connect; nicht ins Repo). `notarytool` ist nur fuer macOS-Notarisierung, nicht fuer TestFlight.
7. Nach der Verarbeitung Build in TestFlight dem Testteam zuweisen.

## Upload (27.10.2026, erfolgreich)
`scripts/testflight-archive.sh` mit `TODO_UPLOAD=1` (damals noch mit Datumsnummer von Hand, seit 26.11.2026 abgeschafft) setzt im Export `destination=upload` (PlistBuddy) und laedt ueber das in Xcode angemeldete Konto hoch (kein Passwort/API-Key noetig). Ergebnis: Version 0.1.0, Build 2610271206, "Upload succeeded", Delivery UUID `76573aed-cc05-4e99-bbfa-e425d8429ce4`, keine Warnungen/Fehler in den Distribution-Logs, App-Icon (Icon Composer) im Archiv. Es gibt dabei keine lokale IPA (`export/` bleibt leer).
Offen in App Store Connect: Verarbeitung abwarten (Mail/TestFlight-Tab), Build interner Testgruppe zuweisen; fuer externe Tester Beta-App-Pruefungsinfos ausfuellen. Jede weitere Runde braucht eine neue Build-Nummer (seit 26.11.2026 fortlaufend, siehe oben).

## macOS (27.10.2026)
`TODO_TEAM_ID=J2DU2P47XW TODO_ARCHIVE_ONLY=1 TODO_OUT_DIR=/private/tmp/claude-501/tfmac scripts/testflight-archive-mac.sh` archiviert `Todo-macOS` signiert (`-allowProvisioningUpdates`) und registriert dabei die App-ID `de.linolaske.todo.mac`. Ergebnis: ARCHIVE SUCCEEDED, Entitlements enthalten `webcredentials:todo.linolaske.de`, App-Sandbox, `network.client`, `files.user-selected.read-only`. Ohne `TODO_ARCHIVE_ONLY` folgt `-exportArchive` (Methode `app-store-connect`); `TODO_UPLOAD=1` laedt hoch, braucht aber einen macOS-App-Eintrag in App Store Connect (Bundle-ID `de.linolaske.todo.mac`) und wurde NICHT ausgefuehrt. Die AASA-Datei enthaelt die Mac-App-ID bereits. Fuer Mac-Distribution ausserhalb des App Store waere zusaetzlich Developer-ID-Signierung und Notarisierung noetig (nicht eingerichtet).

## Upload Steuerzentrale (30.10.2026)
iOS: Version 0.1.0, Build 2610301841, "Upload succeeded", Delivery UUID `8ce50dc8-5b74-40da-a570-cab8833dc967` (Stand 810e44d, Steuerzentrale Kanban/Liste). macOS: Archiv gebaut (Build 2610301841), Export/Upload SCHEITERT: `App record with bundle identifier "de.linolaske.todo.mac" not found on App Store Connect`. Der Nutzer muss den macOS-App-Eintrag anlegen, danach `TODO_UPLOAD=1 scripts/testflight-archive-mac.sh` erneut ausfuehren.

## Upload Recovery-Flow (30.10.2026)
iOS: Version 0.1.0, Build 2610302241, "Upload succeeded", Delivery UUID `f1f92ba9-5146-4e27-85a6-3a7a002692ef` (Stand e0a2018: Recovery-Anmeldung, Passkey-Fehlertexte, Steuerzentrale, Server-State). macOS nicht hochgeladen (App-Eintrag `de.linolaske.todo.mac` fehlt). Verarbeitung in App Store Connect nicht geprueft.

## Checkpoint: macOS Universal Purchase (2026-10-30)
macOS nutzt jetzt die Bundle-ID `de.linolaske.todo` (wie iOS, ein App-Store-Connect-Eintrag). macOS-Build 2610302313 (Version 0.1.0): "Upload succeeded" (Mac App-ID/Profil "Mac Team Provisioning Profile: de.linolaske.todo" automatisch). Erster Versuch (2610302310) scheiterte an fehlendem ICNS/512@2x-Icon; behoben, indem `Todo-macOS` das `AppIcon.icon` einbindet (`ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`). Delivery UUID nicht mitgeschrieben. Verarbeitung in App Store Connect nicht geprueft. Build-Nummern je Plattform eindeutig halten. Das Backend-AASA darf die alte `.mac`-ID behalten (harmlos).

## Upload Redesign + Steuerzentrale + Recovery (2026-10-30, Universal Purchase)
Beide aus sauberem Stand (main, nach `git pull --rebase`), Bundle-ID `de.linolaske.todo`, Version 0.1.0, Inhalt: Redesign (Aufgabenzeile, Detail, Schnell-Hinzufuegen, Tabs), Steuerzentrale, Recovery-Flow, Passkey-Fehlertexte.
- iOS: Build 2610302335, "Upload succeeded", Delivery UUID `773c19b8-afb2-44d4-b13e-c0203b997aab`.
- macOS: Build 2610302340, "Upload succeeded", Delivery UUID `4c0d573d-0736-4933-9744-f9be5c0af2cc`.
- UUIDs stammen aus `$TMPDIR/*.xcdistributionlogs` (das Skript druckt sie nicht). Die Logs enthalten je eine ERROR-Zeile "Failed to create URL for CDUploaderStateInfoResumeFilePath" (Resume-Datei, Upload lief trotzdem durch).
- Nicht geprueft: Verarbeitung/Freigabe in App Store Connect, Funktion der Builds auf Geraeten.

## Produktname "Todolino" (31.10.2026)
Der sichtbare Name ist "Todolino": `CFBundleDisplayName` (iOS/macOS/watchOS) per `INFOPLIST_KEY_CFBundleDisplayName`, `CFBundleName` (Mac-Menueleiste "Todolino", "Ueber Todolino", "Todolino beenden") ueber `App/Shared/InfoPlist.xcstrings`, Face-ID-/Netzwerk-Beschreibung, Login-Wortmarke und Fenstertitel ueber den String `app.title`. Unveraendert: Bundle-IDs (`de.linolaske.todo`, `.watch`), Target-/Scheme-Namen, Archivnamen der Skripte, Domain, Schluesselbund-/UserDefaults-Schluessel.
Hinweis: Den App-Store-Connect-Namen ("Todolino" oder Alternative) legt der Nutzer beim Anlegen des App-Eintrags selbst fest; er muss nicht mit dem Anzeigenamen auf dem Geraet uebereinstimmen, ist aber in App Store Connect eindeutig zu waehlen (ggf. Namenskonflikt pruefen).

## Upload HIG, Sync-410, Todolino (2026-10-31, Universal Purchase)
Aus sauberem Stand (main, nach `git pull --rebase`, Stand 0b81ee4-Nachfolger), Bundle-ID `de.linolaske.todo`, Version 0.1.0. Inhalt: HIG-Verbesserungen (Dynamic Type AX5, Kontraste, Inspector, Menueleiste, Undo, VoiceOver), 410-`cursor_expired`-Behandlung im Sync, Todolino-Name, Recovery-Flow, Steuerzentrale (Runner nur Mac-seitige Bibliothek, kein App-Feature).
- Vorab: Todo-watchOS Build (Simulator, unsigniert) erfolgreich; TodoCore-Tests (aus `TodoCore/`): 130 Tests, 17 uebersprungen, 0 Fehler.
- iOS: Build 2610310643, "Upload succeeded", Delivery UUID `e3180b33-e969-4948-a445-0dece42d0b4f`.
- macOS: Build 2610310645, "Upload succeeded", Delivery UUID `92716b88-96b1-4d98-9d06-26afa8c546d3`.
- Hinweis: `xcodebuild test -scheme TodoCore` muss im Verzeichnis `TodoCore/` laufen (im Repo-Root ist das Schema nicht fuer Tests konfiguriert).
- Nicht geprueft: Verarbeitung/Freigabe in App Store Connect, Funktion der Builds auf Geraeten.

## Upload Stand 0b81ee4 (2026-10-31, Universal Purchase)
Aus sauberem Stand (main, `git pull --rebase` ohne Aenderungen), Bundle-ID `de.linolaske.todo`, Version 0.1.0.
- Vorab: Todo-watchOS Build (unsigniert) erfolgreich; TodoCore-Tests (aus `TodoCore/`): 142 Tests, 18 uebersprungen, 0 Fehler.
- iOS: Build 2610310815, "Upload succeeded", Delivery UUID `6dec881f-608e-43a9-bf33-5b535d12d03c`.
- macOS: Build 2610310818, "Upload succeeded", Delivery UUID `902d14e2-6248-4dd4-9ed4-4d8cf8ed2db6`.
- Nicht geprueft: Verarbeitung/Freigabe in App Store Connect, Funktion der Builds auf Geraeten.

## Upload Stand d51900c (2026-10-31, Planung/Labels ueber Sync-Queue)
Aus sauberem Stand (main, `git pull --rebase` ohne Aenderungen), Version 0.1.0. Inhalt: Planung und Labels ueber die Sync-Queue (Contract 1.4.0), Detail-Audit-Fix.
- **Server mindestens sha-15b4f06 noetig** fuer Planung/Labels per Sync-Queue; aeltere Server: REST-Fallback.
- Vorab: Todo-watchOS Build (unsigniert) erfolgreich; TodoCore-Tests (aus `TodoCore/`): 159 Tests, 19 uebersprungen, 0 Fehler.
- iOS: Build 2610311104, "Upload succeeded", Delivery UUID `762ff3d6-4e2d-4d44-803f-3f50742efae9`.
- macOS: Build 2610311108, "Upload succeeded", Delivery UUID `f3b8301c-334b-4aa3-a4fa-d7825baf6a91`.
- Nicht geprueft: Verarbeitung/Freigabe in App Store Connect, Funktion der Builds auf Geraeten.

## Upload Push/Live-Refresh/Fuer-dich (2026-10-31, Stand ec3ff59, Universal Purchase)
Aus sauberem Stand (main, `git pull --rebase` ohne Aenderungen), Version 0.1.0, Push-Capability fuer `de.linolaske.todo` im Developer Portal aktiv. Inhalt: APNs-Push-Client, Live-Refresh (Long-Poll), Fuer-dich-Feed als erster Tab, Planung/Labels ueber Sync, HIG-Verbesserungen.
- **Server-Voraussetzung:** Backend mindestens Image mit `/v1/feed`, `/v1/sync/wait`, `/v1/push/*` (ab sha-02b91a4 oder neuer; Migrationen via update.sh).
- Vorab: Todo-watchOS Build (unsigniert) und Todo-iOS Simulator-Build (unsigniert) erfolgreich; TodoCore-Tests (aus `TodoCore/`): 192 Tests, 22 uebersprungen, 0 Fehler.
- iOS: Build 2610311632, "Upload succeeded", Delivery UUID `a0eb6018-3c86-4c43-ae1b-cc8e66d2a55c`.
- macOS: Build 2610311634, "Upload succeeded", Delivery UUID `0739c61e-8c12-4246-bbec-b837351f0cf9`.
- Entitlement-Befund: Archivierung lief mit automatischem Signieren ohne Capability-/Profilfehler. Im `.xcarchive` (Entwicklungs-signiert) zeigt `codesign -d --entitlements :-` erwartungsgemaess `aps-environment=development` (iOS) bzw. `com.apple.developer.aps-environment=development` (macOS). Beim Export/Upload signiert Xcode fuer Distribution neu; die xcdistributionlogs (IDEDistributionProvisioning) enthalten `aps-environment = production` fuer beide. Das fertige exportierte Binary wurde nicht separat per codesign geprueft (Export wird nur hochgeladen).
- Nicht geprueft: Verarbeitung/Freigabe in App Store Connect, Funktion der Builds und echter Push auf Geraeten.

## Upload Stand adb01e8 (2026-11-07, Universal Purchase)
Aus sauberem Stand (main adb01e8), Version 0.1.0, Bundle-ID `de.linolaske.todo`.
- iOS: Build 2611071735, "Upload succeeded", Delivery UUID `d64fc499-5026-46cd-91fa-f8d882d17d91`.
- macOS: Build 2611071736, "Upload succeeded", Delivery UUID `578b812a-f448-40dc-9790-da3bc950aae9`.
- Trockenlauf (Export ohne Upload, Build 2611071733): IPA entstand, Bundle-ID/Version/Build im Archiv geprueft.
- Stolperstein: Mit Homebrew-`rsync` 3.x vor `/usr/bin` im PATH scheitert der Export ("exportArchive Copy failed", `--extended-attributes: unknown option`). Loesung: `PATH=/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin` setzen.
- Nicht geprueft: Verarbeitung in App Store Connect, Testgruppen-Zuweisung, Funktion auf Geraeten.

## Upload Stand 0cf0162 (2026-11-08, Universal Purchase)
Aus sauberem Stand (main 0cf0162), Version 0.1.0, Bundle-ID `de.linolaske.todo`, Signatur ueber das Xcode-Konto (`-allowProvisioningUpdates`), `PATH=/usr/bin:/bin:$PATH` wegen Homebrew-rsync.
- iOS: Build 2611081645, "Upload succeeded", Delivery UUID `4baeb77d-50a9-404d-ba88-618a420d7f93`, Exit 0.
- macOS: Build 2611081650, "Upload succeeded", Delivery UUID `54f6f42d-7cbb-4cbf-961c-da00958d52a1`, Exit 0.
- Trockenlaeufe (Export ohne Upload): iOS Build 2611081633, macOS Build 2611081640, jeweils ARCHIVE und EXPORT SUCCEEDED, Exit 0.
- Die Delivery UUID steht nicht im Konsolenlog, sondern in `ContentDelivery.log` des `.xcdistributionlogs`-Bundles (in `/var/folders/.../T/`).
- Nicht geprueft: Verarbeitung in App Store Connect, Testgruppen-Zuweisung, Funktion auf Geraeten.

## Upload Stand def0e78 (2026-11-12, Branch glowup, Universal Purchase)
Aus Branch `glowup` (def0e78: Glow-up W1, iPhone-Navigation Variante A 432c190, Lage-Ampel und Plus-Fix), nicht main. Version 0.1.0, Bundle-ID `de.linolaske.todo`, Signatur ueber das Xcode-Konto, `PATH=/usr/bin:/bin:...` wegen Homebrew-rsync, `TODO_OUT_DIR` im Scratchpad.
- iOS: Build 2611121259, "Upload succeeded", Delivery UUID `cbe671cf-646f-4e25-baa7-fd1c040985c3`, Exit 0.
- macOS: Build 2611121304, "Upload succeeded", Delivery UUID `61b723c0-6ec7-4496-abd5-2f5a297b8615`, Exit 0.
- Stolperstein Worktree: In einem zusaetzlichen Worktree fehlt die gitignorierte `App/Config/Signing.local.xcconfig`. iOS laeuft trotzdem, macOS scheitert dann beim Archiv mit `"Todo-macOS" requires a provisioning profile with the Associated Domains and Push Notifications features` (Builds 2611121301/2611121302, nicht hochgeladen). Loesung: Datei aus dem Haupt-Worktree kopieren.
- Nicht geprueft: Verarbeitung in App Store Connect, Testgruppen-Zuweisung, Funktion auf Geraeten.

- Stolperstein 17.11.2026: Homebrew-rsync 3.5.2 vor /usr/bin/rsync im PATH laesst den Export mit "Packaging: Copy failed" scheitern. Beide Skripte setzen deshalb am Anfang `export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH`. Ein HTTP 500 beim "Error Downloading App Information" ist ein Serverfehler bei App Store Connect: spaeter wiederholen.

## Upload Stand 5f872c8 (2026-11-23, nur iOS, Karte 68AB3453)
Aus sauberem main 5f872c8 (Absturz beim Öffnen einer Benachrichtigung: Tests und Belege, Fix `ea11306` ist enthalten), Version 0.1.0, `scripts/testflight-archive.sh` mit `TODO_UPLOAD=1`, Team `J2DU2P47XW`.
- iOS: Build 2611231422, "Upload succeeded", Delivery UUID `6f275df3-0c08-4e43-9fcb-d97ef3a509ae` (= Build-ID in App Store Connect), Exit 0, ARCHIVE und EXPORT SUCCEEDED, Verarbeitung `VALID`.
- Upload-Prüfungen: Distribution-Log `aps-environment = production` (Archiv `development`, wie bisher erwartet); Icon (Icon Composer) im Archiv; `usesNonExemptEncryption=false` (Exportkonformität beantwortet, kommt aus dem Build); Homebrew-rsync umgangen (Skript setzt System-PATH).
- Testgruppen: interne Gruppe "ich" (alle Builds) enthält den Build, `internalBuildState IN_BETA_TESTING`. Extern: `externalBuildState READY_FOR_BETA_SUBMISSION`, keiner externen Gruppe zugewiesen, nicht zur Beta-App-Prüfung eingereicht (es gibt noch keine externe Gruppe).
- "Was testen" auf Deutsch (`de-DE`) gesetzt. Dabei hat `asc` die App-Lokalisierung `de-DE` angelegt, ohne Beschreibung und Feedback-E-Mail; die braucht Apple für externe Tester (Beta-App-Beschreibung, Feedback-E-Mail, Kontaktdaten der Beta-App-Prüfung sind leer): Lino muss sie eintragen.
- macOS nicht hochgeladen. Nicht geprüft: Gerätetest (Lino).

## Upload Stand 87410a8 (2026-11-23, nur iOS, Karte 06EB19A3 Webhook)
Aus sauberem main 87410a8 (Quellcode der App gleich 5f872c8, seit Build 2611231422 nur Doku geaendert), Version 0.1.0, `scripts/testflight-archive.sh` mit `TODO_UPLOAD=1`, Team `J2DU2P47XW`, Build 2611231933. Die App selbst bekommt kein Webhook-Feature (Einstellung nur in der PWA); der Build haelt das Paket testbar und belegt die Upload-Kette.
- iOS: Build 2611231933, "Upload succeeded", ARCHIVE und EXPORT SUCCEEDED, Exit 0, Build-ID in App Store Connect `df896d79-e8db-4621-96f0-017cb0b8c237`, Verarbeitung `VALID` (per `asc builds info`).
- Upload-Pruefungen: `aps-environment = production` im Export (Archiv `development`, wie bisher), Icon (Icon Composer) im Archiv, `usesNonExemptEncryption=false` am Build, System-PATH gegen Homebrew-rsync (Skript).
- Testgruppen: interne Gruppe "ich" (alle Builds) enthaelt den Build (`asc builds groups list`); extern `READY_FOR_BETA_SUBMISSION`, keiner externen Gruppe zugewiesen (es gibt keine), zuweisbar sobald Lino Beta-App-Beschreibung, Feedback-E-Mail und Pruefungskontakt eintraegt (siehe 5f872c8-Abschnitt).
- "Was testen" (`de-DE`) am Build gesetzt und per `asc builds test-notes view` gelesen: Hinweis auf den Webhook (Einstellungen > Webhook in der Web-App, nach dem Server-Deploy) und kurze Pruefung von Anmeldung, "Fuer dich", Aufgaben.
- macOS nicht hochgeladen. Nicht geprueft: Geraetetest (Lino).

## Upload Stand 73f5d8c (2026-11-23, nur iOS, Karte A6B0D5E3 W4-Rest)
Aus Branch `t3/apple-w4-macos-window-previews` (73f5d8c, sauberer Stand, gepusht), Version 0.1.0, `scripts/testflight-archive.sh` mit `TODO_UPLOAD=1`, Team `J2DU2P47XW`, Build 2611232050. Inhalt: macOS-Fenster-E2E und Previews je Screen (Debug-Code und Previews, fuer die iPhone-App keine sichtbare Aenderung).
- iOS: Build 2611232050, "Upload succeeded", ARCHIVE und EXPORT SUCCEEDED, Build-ID in App Store Connect `77adc713-580a-46ba-abb7-bd0d6378a9cc`, Verarbeitung `VALID` (`asc builds info`).
- Upload-Pruefungen: Distribution-Log `aps-environment = production` im Export (Archiv `development`, wie bisher), Icon (AppIcon60x60@2x, Assets.car) im Archiv, `usesNonExemptEncryption=false` am Build (Exportkonformitaet), System-PATH gegen Homebrew-rsync (Skript).
- Testgruppen: interne Gruppe "ich" (alle Builds) enthaelt den Build (`asc builds groups list`). Extern: keine externe Gruppe vorhanden, nicht eingereicht; zuweisbar, sobald Beta-App-Beschreibung, Feedback-E-Mail und Pruefungskontakt eingetragen sind (siehe 5f872c8-Abschnitt).
- "Was testen" (`de-DE`) am Build gesetzt und per `asc builds test-notes view` gelesen.
- macOS nicht hochgeladen. Nicht geprueft: Geraetetest (Lino).

## Upload Stand f273fef (2026-11-23, nur iOS, Karte 6199815B Passkey-1004-Retry)
Aus Branch `t3/apple-passkey-1004-retry` (Quelltext der App gleich 5ead94f, f273fef aendert nur Doku), Version 0.1.0, Team `J2DU2P47XW`. Archiv mit `xcodebuild archive` (Release, Build 2611232255), Export mit `destination=upload` ausschliesslich ueber `~/Development/orchestrator/tools/testflight-upload.sh` nach gruener Tor-Freigabe (`upload-tor.py gueltig` Exit 0; Nachweis `runtime/nachweise/todolino-apple-2611232255.json`).
- iOS: Build 2611232255, "Upload succeeded", EXPORT SUCCEEDED, Exit 0, Build-ID in App Store Connect `eba280b0-39b1-4e6b-a3be-7ce4ce667376`, Verarbeitung `VALID` (`asc builds wait`/`info`). `usesNonExemptEncryption=false` am Build (Exportkonformitaet beantwortet).
- Testgruppen: interne Gruppe "ich" (alle Builds) enthaelt den Build (`asc builds groups list`). Extern weiter keine Gruppe; zuweisbar sobald Lino Beta-App-Beschreibung, Feedback-E-Mail und Pruefungskontakt eintraegt.
- "Was testen" (`de-DE`) per `asc builds test-notes create` gesetzt und per `view` gelesen: Passkey-Wiederholung nach frischer Installation testen.
- Nicht geprueft: Geraetetest (Lino).

## Upload Stand dcf9137 (2026-11-24, nur iOS, Karte DF163B26 Benachrichtigungen buendeln)
Aus origin/main dcf9137 (sauber), Version 0.1.0, Team `J2DU2P47XW`, Build 2611240410. Archiv mit `xcodebuild archive` (Release, `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`), Export mit `destination=upload` ausschliesslich ueber `~/Development/orchestrator/tools/testflight-upload.sh` nach gruener Tor-Freigabe (`upload-tor.py pruefen` Exit 0 mit `brain_gesehen`, `gueltig` Exit 0; Nachweis `runtime/nachweise/todolino-apple-2611240410.json`).
- iOS: Build 2611240410, "Upload succeeded", EXPORT SUCCEEDED, Exit 0, Build-ID in App Store Connect `bbb61267-4a66-4b77-8fd9-a60e2d0e268b`, Verarbeitung `VALID`; `usesNonExemptEncryption=false` am Build (Exportkonformitaet beantwortet).
- Upload-Pruefungen: Icon (`AppIcon`, `Assets.car`) im Archiv; `ITSAppUsesNonExemptEncryption=false` im Archiv; `aps-environment` im Archiv `development` (der Export setzt production, wie bei 2611231422); System-PATH gegen Homebrew-rsync (testflight-upload.sh); Signing.local.xcconfig in den Worktree kopiert.
- Testgruppen: interne Gruppe "ich" enthaelt den Build (`asc builds groups list`), `internalBuildState IN_BETA_TESTING`; extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe vorhanden (zuweisbar, sobald Lino Beta-App-Beschreibung, Feedback-E-Mail und Pruefungskontakt eintraegt).
- "Was testen" (`de-DE`) per `asc builds test-notes create` gesetzt und per `view` gelesen: Stapel pro Projekt, Zusammenfassungszeile, "Spaeter"-Kopie im selben Stapel.
- Nicht geprueft: Geraetetest (Lino); die Zusammenfassungszeile auf dem Sperrbildschirm ist im Simulator nicht sichtbar.

## Upload Stand 61d7126 (2026-11-25, nur iOS, Karte 5DD1AED0 Plan-Freigabe und Pipeline-Status)
Aus `t3/testflight-pipeline` = origin/main 61d7126 (sauber), Version 0.1.0, Team `J2DU2P47XW`, Build 2611251650. Archiv mit `xcodebuild archive` (Release, `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`), Export mit `destination=upload` ausschliesslich ueber `~/Development/orchestrator/tools/testflight-upload.sh` nach Tor-Freigabe (`upload-tor.py pruefen` durch das Brain, Bilder vom Brain gesichtet; `gueltig` Exit 0; Nachweis `runtime/nachweise/todolino-apple-2611251650.json`).
- iOS: Build 2611251650, "Upload succeeded", EXPORT SUCCEEDED, Exit 0 (17:17), Build-ID in App Store Connect `0e224f6a-54b9-413e-96f7-7feed49d9db3`, Verarbeitung `VALID`; `usesNonExemptEncryption=false` am Build (Exportkonformitaet beantwortet).
- Upload-Pruefungen: Icon (`AppIcon`, `Assets.car`) im Archiv; `ITSAppUsesNonExemptEncryption=false` im Archiv; `aps-environment` im Archiv `development`, im Distribution-Log fuer den Export `production`; System-PATH gegen Homebrew-rsync (testflight-upload.sh); `Signing.local.xcconfig` im Worktree.
- Testgruppen: interne Gruppe "ich" (alle Builds) enthaelt den Build (`asc builds groups list`), `internalBuildState IN_BETA_TESTING`; extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe vorhanden (zuweisbar, sobald Lino Beta-App-Beschreibung, Feedback-E-Mail und Pruefungskontakt eintraegt).
- "Was testen" (`de-DE`) per `asc builds test-notes create` gesetzt und per `view` gelesen (wortgleich zur Vorlage, 1183 Zeichen).
- macOS nicht hochgeladen. Nicht geprueft: Geraetetest (Lino).

## Upload Stand 7038534 / fe9b300 (2026-11-26, iOS und macOS, Version 0.1.1 (24), Karte ACCA073C)
Erster Upload mit fortlaufender Nummer. Archive ueber die Skripte (`TODO_ARCHIVE_ONLY=1`; iOS aus 7038534, Mac aus fe9b300, App-Code gleich), Nachweise `runtime/nachweise/todolino-apple-24` und `todolino-apple-mac-24`, Freigabe durch das Brain 16:47, Export mit `destination=upload` ueber `tools/testflight-upload.sh`. Vorher per `asc builds list`: 24 auf beiden Plattformen frei.
- iOS: "Upload succeeded" 16:49, EXPORT SUCCEEDED, Build-ID `f7686946-12d5-4c4a-a91a-04a0048b6561`, `VALID`.
- macOS: "Upload succeeded" 16:51, EXPORT SUCCEEDED, Build-ID `6ef1ea6c-ef28-443f-83af-51c6598447f9`, `VALID`.
- Beide: interne Gruppe "ich" enthaelt den Build, `internalBuildState IN_BETA_TESTING`; extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts zur Pruefung eingereicht; `usesNonExemptEncryption=false`. "Was testen" (`de-DE`) je Plattform gesetzt und gelesen (Texte im Nachweisordner).
- Distribution-Log: `aps-environment` production im Export (Archiv development, wie bisher); die ERROR-Zeile "CDUploaderStateInfoResumeFilePath" ist die bekannte harmlose.
- Kein App-Store-Release. Nicht geprueft: Geraetetest (Lino), Mac-Oberflaeche.

## Upload Stand 7ec1154 (2026-11-26, iOS und macOS, Version 0.1.1 (25), Karte 950D1506)
Icon "Bausteine" und B6D004D4. Archive ueber die Skripte (`TODO_ARCHIVE_ONLY=1 TODO_BUILD_NUMBER=25`, Nummer vorher mit `scripts/build-number.sh next` in 4d46b28 reserviert), Nachweise `runtime/nachweise/todolino-apple-25` und `todolino-apple-mac-25`, Freigabe durch das Brain 23:15, Export mit `destination=upload` ueber `tools/testflight-upload.sh`. Vorher per `asc builds list`: 25 auf beiden Plattformen frei.
- iOS: "Upload succeeded" 23:18, EXPORT SUCCEEDED, Build-ID `f1c7fd1e-11b8-4a58-adc4-d2686b0e2a38`, `VALID`.
- macOS: "Upload succeeded" 23:20, EXPORT SUCCEEDED, Build-ID `584f04be-6511-468a-bf40-3d6335445e6d`, `VALID`.
- Beide: interne Gruppe "ich" enthaelt den Build, `internalBuildState IN_BETA_TESTING`; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) je Plattform gesetzt, zurueckgelesen und gleich der Datei (`asc-test-notes-view.json` im Nachweisordner).
- Extern: `externalBuildState READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht. Fuer externe Tester fehlen weiterhin Beta-App-Beschreibung, Feedback-E-Mail und Pruefungskontakt (26.11. per `asc` gelesen: leer); die traegt Lino ein.
- Distribution-Log (`IDEDistributionPipeline.log`): Archiv `aps-environment development`, Export "are: ... production", `get-task-allow 0`, Signatur "Apple Distribution" (macOS ebenso); 0 ERROR-Zeilen in `upload.log`.
- Kein App-Store-Release. Nicht geprueft: Geraetetest (Lino), Mac-Oberflaeche, Icon-Composer-Oberflaeche.

## Upload Stand 4d70500 (2026-11-27, iOS und macOS, Version 0.1.1 (26), Karten 80738AEA, 21A79A08, 6C3E3F88)
Projektgruppen, eindeutige Listen-IDs, Vorschau/"Sichern" passen zur gezeigten Auswahl. Nummer 26 mit `scripts/build-number.sh next` in f6ff00c reserviert, vorher per `asc builds list` frei; die ersten Archive (f6ff00c) wurden nicht hochgeladen und verworfen, die Archive aus 4d70500 (`TODO_BUILD_NUMBER=26`) hochgeladen. Nachweise `runtime/nachweise/todolino-apple-naechster-build.json` und `todolino-apple-mac-26.json`, Freigabe des Brains 27.11. 07:39, Export mit `destination=upload` ueber `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 07:41, EXPORT SUCCEEDED, Build-ID `07933cdb-60dd-4de5-8d3e-bb6988c1b2eb`, `VALID`.
- macOS: "Upload succeeded" 07:43, EXPORT SUCCEEDED, Build-ID `e77b21fa-2a13-48df-b8c8-b3abe7b9daed`, `VALID`.
- Beide: interne Gruppe "ich" enthaelt den Build; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, zurueckgelesen und gleich der Datei; Distribution-Log: `aps-environment` production im Export (Archiv development), Signatur "Apple Distribution", eine bekannte harmlose ERROR-Zeile (Resume-Datei).
- Extern: keine Gruppe, nichts eingereicht (Beta-Beschreibung, Feedback-E-Mail, Pruefungskontakt fuer externe Tester traegt Lino ein). Kein App-Store-Release. Nicht geprueft: Geraetetest (Lino), Mac-Oberflaeche.


## Upload Stand 758780d (2026-11-28, iOS und macOS, Version 0.1.1 (28), Karte 28832496)
Push-Korrekturen (Tap beim Kaltstart, Chatfeld bei grosser Schrift) und Konto-/Serverwechsel. Nummer 28 in `ced0bc0` reserviert (vorher per `asc builds list` frei, hoechste 27, erneut vor dem Upload geprueft); die ersten Archive aus `ced0bc0` wurden verworfen und aus `758780d` neu gebaut (`TODO_BUILD_NUMBER=28`, nie hochgeladen). Nachweise `runtime/nachweise/todolino-apple-28.json` und `-mac-28.json`, Freigabe des Brains (`upload-tor.py gueltig` Exit 0), Export mit `destination=upload` ausschliesslich ueber `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 12:24, EXPORT SUCCEEDED, Build-ID `239ba3b2-bfe3-4254-807e-6f8016b423d0`, `VALID` (12:32).
- macOS: "Upload succeeded" 12:26, EXPORT SUCCEEDED, Build-ID `aea85215-afd5-4724-adce-c0914deb5456`, `VALID`.
- Beide: interne Gruppe "intern" enthaelt den Build (alle Builds), `internalBuildState IN_BETA_TESTING`; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, per `asc builds test-notes view` gelesen und gleich der Datei (1579 Zeichen); Distribution-Log: `aps-environment` production im Export (Archiv development), `get-task-allow` 0 (iOS), Signatur "Apple Distribution", eine bekannte harmlose ERROR-Zeile (Resume-Datei).
- Stolperstein: ASC antwortete zeitweise mit "context deadline exceeded"; `ASC_TIMEOUT=120s` setzen, `asc builds wait` bricht nach 5 solchen Fehlern ab (eigene Abfrage per `asc builds list --platform IOS`).
- Extern: `externalBuildState READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht (Beta-Beschreibung, Feedback-E-Mail, Pruefungskontakt traegt Lino ein). Kein App-Store-Release. Nicht geprueft: Geraetetest (Lino, `docs/PUSH.md`), Mac-Oberflaeche mit Eingaben.

## Upload Stand 080680f (2026-11-28, iOS und macOS, Version 0.1.1 (29), Karte A8BCD1F3)
Fehlalarm "Server nicht erreichbar" beim Tab-Wechsel. Nummer 29 in `080680f` reserviert (vorher per `asc builds list` frei, hoechste 28, direkt vor dem Upload erneut geprueft); beide Archive aus `080680f` (danach auf main nur Test und Doku). Nachweise `runtime/nachweise/todolino-apple-29.json` und `-mac-29.json`, Freigabe des Brains 28.11. 20:19 (`upload-tor.py gueltig` beide Exit 0), Export mit `destination=upload` ausschliesslich ueber `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 20:22, EXPORT SUCCEEDED, Build-ID `4943dda5-6029-49fe-8707-c2de37e54637`, `VALID` (20:33).
- macOS: "Upload succeeded" 20:23, EXPORT SUCCEEDED, Build-ID `b1db9b54-c19c-4f2c-b2c8-f6fc853f9cc6`, `VALID`.
- Beide: nur interne Gruppe "intern", `IN_BETA_TESTING`; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, gelesen und gleich der Datei (1174 Zeichen); effektive Export-Rechte `aps-environment` production, iOS `get-task-allow` 0; je Distribution-Log die bekannte harmlose ERROR-Zeile (Resume-Datei).
- Extern: `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht (Beta-Beschreibung, Feedback-E-Mail, Pruefungskontakt traegt Lino ein). Kein App-Store-Release. Nicht geprueft: Geraetetest, Live-Server.

## Upload Stand 67ec6a5 (2026-11-29, iOS und macOS, Version 0.1.1 (30), Karte E9300901)
Zustaendigkeit ("Fuer mich", "Zustaendig", "Weitergeben", Push oeffnet die Karte, Schalter "Zuweisungen"). Nummer 30 in `67ec6a5` reserviert (vorher per `asc builds list` frei, hoechste 29, direkt vor dem Upload erneut geprueft); beide Archive aus `67ec6a5` (danach auf main nur Tests, Testskript/Proxy und Doku). Nachweise `runtime/nachweise/todolino-apple-30.json` und `-mac-30.json`. Das Brain verlangte zuerst Nachtraege (Abbruch, "nichts Neues", Hinweis "veraltet", Kreis beim Weitergeben; `e6af359`, `c817812`), Freigabe 29.11. 01:42, Export mit `destination=upload` ausschliesslich ueber `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 01:48, EXPORT SUCCEEDED, Build-ID `95077fff-33a3-42d5-b921-2b6f31708896`, `VALID` (01:50).
- macOS: "Upload succeeded" 01:50, EXPORT SUCCEEDED, Build-ID `bd0bd420-6d26-485f-9449-a54dd9990d39`, `VALID` (02:00).
- Beide: nur interne Gruppe "intern", `IN_BETA_TESTING`; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, gelesen und gleich der Datei (1875 Zeichen); effektive Export-Rechte `aps-environment` production; je Distribution-Log die bekannte harmlose ERROR-Zeile (Resume-Datei).
- Stolperstein: App Store Connect entfernt "<" aus "Was testen"; Platzhalter in spitzen Klammern vermeiden und den gelesenen Text mit der Datei vergleichen.
- Extern: `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht. Kein App-Store-Release. Nicht geprueft: Geraetetest, Live-Server (Zustaendigkeit dort noch nicht eingespielt).

## Upload Stand 28f9ad7 (2026-11-29, iOS und macOS, Version 0.1.1 (31), Karte 5541A382)
"Weitergeben" in "Fuer mich" und auf der Karte ueber den Antwortknoepfen. Nummer 31 mit `scripts/build-number.sh next` in 28f9ad7 reserviert (vorher per `asc builds list` frei, direkt vor dem Upload erneut geprueft), Archive aus 28f9ad7 (App-Code = 284177d, `TODO_ARCHIVE_ONLY=1 TODO_BUILD_NUMBER=31`). Nachweise `runtime/nachweise/todolino-apple-31.json` und `todolino-apple-mac-31.json`, Freigabe des Brains 29.11. 05:58 (`upload-tor.py pruefen` Exit 0), Export mit `destination=upload` ausschliesslich ueber `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 05:59, EXPORT SUCCEEDED, Build-ID `825af439-0949-4986-b1e4-2fe5c5313c6b`, `VALID`.
- macOS: "Upload succeeded" 06:04, EXPORT SUCCEEDED, Build-ID `ce7b9dd2-f768-4f8f-92ee-796656c889f5`, `VALID`.
- Beide: interne Gruppe "intern" enthaelt den Build, `internalBuildState IN_BETA_TESTING`; extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, per `asc builds test-notes view` gelesen und gleich der Datei (813 Zeichen); Distribution-Log: `aps-environment` production im Export (Archiv development), eine bekannte harmlose ERROR-Zeile (Resume-Datei).
- Kein App-Store-Release. Nicht geprueft: Geraetetest (Lino).

## Upload Stand 03096c7 (2026-11-29, iOS und macOS, Version 0.1.1 (32), Karte 8D1C2B07)
Gleicher Abstand ueber und unter "Weitergeben", kein Umbruch im Wort in der Angabenzeile. Nummer 32 mit `scripts/build-number.sh next` in `ce4bbee` reserviert (vorher per `asc builds list` frei, hoechste 31, direkt vor dem Upload erneut geprueft); beide Archive aus `03096c7` (erste Archive aus `ce4bbee` verworfen, nie hochgeladen: Umbruchfehler im `FlowLayout`). Nachweise `runtime/nachweise/todolino-apple-32.json` und `todolino-apple-mac-32.json`, Freigabe des Brains 29.11. 15:46, Export mit `destination=upload` ausschliesslich ueber `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 15:48, EXPORT SUCCEEDED, Build-ID `7c596061-ef37-42f7-98b3-8ff8669d6762`, `VALID` (15:53).
- macOS: "Upload succeeded" 15:50, EXPORT SUCCEEDED, Build-ID `efe0f6cc-808f-47fc-9796-8fe0cc9d76f6`, `VALID` (15:59).
- Beide: interne Gruppe "intern" enthaelt den Build, `internalBuildState IN_BETA_TESTING`; extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, per `asc builds test-notes view` gelesen und gleich der Datei (1268 Zeichen); Distribution-Log: `aps-environment` production im Export (Archiv development), iOS `get-task-allow` 0, je eine bekannte harmlose ERROR-Zeile (Resume-Datei).
- Kein App-Store-Release. Nicht geprueft: Geraetetest (Lino), iPad.

## Upload Stand 3adde7a (2026-11-30, iOS und macOS, Version 0.1.1 (33), Karten A291CAB7 und 209CC3F7)
Deploy-Abgleich gegen GitHub (nur lesend) und Anzeige „Interne Deploy-Ziele“. Nummer 33 mit `scripts/build-number.sh next` in `dfb266c` reserviert (vorher per `asc builds list` frei, hoechste 32, direkt vor dem Upload erneut geprueft); beide Archive aus `3adde7a` (erste Archive aus `dfb266c` verworfen, nie hochgeladen: Erklaertexte auf dem Mac abgeschnitten). Nachweise `runtime/nachweise/todolino-apple-33.json` und `todolino-apple-mac-33.json`, Freigabe des Brains 30.11., Export mit `destination=upload` ausschliesslich ueber `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 02:25, EXPORT SUCCEEDED, Build-ID `51a50890-f1c0-4224-bafd-789aad191afb`, `VALID` (02:27).
- macOS: "Upload succeeded" 02:27, EXPORT SUCCEEDED, Build-ID `9e250585-6250-43d5-9046-a454f3b3e4e9`, `VALID` (02:29).
- Beide: interne Gruppe "intern" enthaelt den Build, `internalBuildState IN_BETA_TESTING`; extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, per `asc builds test-notes view` gelesen und gleich der Datei (1658 Zeichen); Distribution-Log: `aps-environment` production im Export (Archiv development), je eine bekannte harmlose ERROR-Zeile (Resume-Datei).
- Kein App-Store-Release. Nicht geprueft: Geraetetest, iPad, echtes github.com. Wirkt erst nach dem Server-Deploy und mit eingerichteter GitHub-App.


## Upload Stand 5ac83c4 (2026-11-30, nur iOS, Version 0.1.1 (34), Karte 54B1B960)
Bild-Anhaenge am iPhone: Zoom, Verschieben, Zuruecksetzen und "In Fotos sichern" (neue Berechtigung nur zum Hinzufuegen). Nummer 34 mit `scripts/build-number.sh next` in `5ac83c4` reserviert (vorher und direkt vor dem Upload per `asc builds list` frei, hoechste 33); Archiv aus `5ac83c4` (App-Code = `15145b1`). Nachweis `runtime/nachweise/todolino-apple-34.json`, Freigabe des Brains 30.11. 08:12, Export mit `destination=upload` ausschliesslich ueber `tools/testflight-upload.sh`. Mac unveraendert, kein Mac-Upload.
- iOS: "Upload succeeded" 08:14, EXPORT SUCCEEDED, Build-ID `423df1e4-6d78-4cf9-a6f8-1af73f70acc3`, `VALID`.
- Interne Gruppe "intern" enthaelt den Build, `internalBuildState IN_BETA_TESTING`; extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt, per `asc builds test-notes view` gelesen und gleich der Datei (1350 Zeichen); Distribution-Log: `aps-environment` production und `get-task-allow` 0 im Export (Archiv development), eine bekannte harmlose ERROR-Zeile (Resume-Datei).
- Kein App-Store-Release. Nicht geprueft: Geraetetest (Lino, "Was testen" 1-8), iPad.

## Upload Stand 90a9464 (2026-11-30, iOS und macOS, Version 0.1.1 (36), Karten 05B87E9E und 3694F5FE)
Review: „Annehmen“ bei Freitext gesperrt; „Meine Projekte“ im iPhone-Tab nicht einklappbar. Archive aus `90a9464` (App-Code `ed13a06`), 36 vor dem Upload per `asc builds list` frei (höchste 34; 35 durch `build-number.sh next` verbraucht, nie gebaut). Freigabe Brain (Upload-Tor), Upload nur über `tools/testflight-upload.sh`.
- iOS: "Upload succeeded", EXPORT SUCCEEDED, Build-ID `b0f27e5c-a0a3-418c-9048-b31366bcf78c`, `VALID`.
- macOS: "Upload succeeded", EXPORT SUCCEEDED, Build-ID `cfed8fe5-636f-41e0-b0ee-5055ebb89a95`, `VALID`.
- Beide: Gruppe "intern" (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt und per `test-notes view` gleich der Datei; Distribution-Log `aps-environment = production`. Belege: `~/Development/orchestrator/runtime/nachweise/todolino-apple-36/`.
- Lehre: `scripts/build-number.sh next` reserviert sofort (Commit); zum Nachsehen `current` nehmen.

## Upload Stand f3c61e0 (2026-12-01, iOS und macOS, Version 0.1.1 (37), Karten 682BB5C2 und EABB035C)
Deploy wie PhpStorm: Sync-Ansicht je Ziel, Holen als Pull Request, Prod über SFTP/FTPS mit Pflicht-Bestätigung (Abbrechen neutral), Prod über plain FTP gesperrt. Nummer 37 durch `scripts/testflight-archive.sh` (`pick`) in `f3c61e0` reserviert und sofort gepusht (vorher und direkt vor dem Upload per `asc builds list` frei, höchste 36); Archive aus `f3c61e0` (App-Code `9bacc26`). Nachweise `runtime/nachweise/todolino-apple-37.json` und `todolino-apple-mac-37.json`, Freigabe Brain (Upload-Tor) 01.12., Upload nur über `tools/testflight-upload.sh`.
- iOS: "Upload succeeded" 00:57, EXPORT SUCCEEDED, Build-ID `02eedbe2-5e5b-4176-ab77-636f3de64193`, `VALID`.
- macOS: "Upload succeeded" 00:59, EXPORT SUCCEEDED, Build-ID `e1cba811-41c0-4f57-bb46-5e3de619bccd`, `VALID`.
- Beide: Gruppe "intern" (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`, keine externe Gruppe, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) gesetzt und per `test-notes view` gleich der Datei (1706 Zeichen). Belege: `~/Development/orchestrator/runtime/nachweise/todolino-apple-37/`.
- Kein App-Store-Release. Wirkt gegen den Live-Server erst nach dessen Deploy (Vertrag deploy.yaml 1.10.0, bleibt bei Lino). Nicht geprüft: Gerätetest.

## Build 49 (07.12.2026, Chat 10b App)
iOS und macOS 0.1.1 (49) aus `20fe3ec` mit `TODO_ARCHIVE_ONLY=1` archiviert (beide ARCHIVE SUCCEEDED), Archive unter `~/Development/orchestrator/runtime/nachweise/todolino-apple-chat10b/out{,-mac}/`. Upload offen: Freigabe durch das Brain, danach `upload_befehl` aus den Nachweisen `todolino-apple-49.json` und `todolino-apple-mac-49.json`. Build 48 nie hochgeladen, Inhalt in 49.

## Build 54 (08.12.2026, Chat 10c, Karte 94781A2B)
iOS und macOS 0.1.1 (54) aus `f4d74fc` (Branch `k8/chat-10c`, PR #67, enthält main bis `74cb811`). Freigabe Brain (Upload-Tor) 08.12. 05:45, Upload nur über `tools/testflight-upload.sh`.
- iOS Build-ID `53bb442d-67ac-437b-a788-57ed358427b2`, macOS Build-ID `bc2e9154-0d3a-43f8-aef7-9bc9eea7d696`, beide `VALID`.
- Beide: Gruppe "intern" (`IN_BETA_TESTING`), extern `READY_FOR_BETA_SUBMISSION`, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) per `test-notes view` gleich der Datei. Nachweise: `~/Development/orchestrator/runtime/nachweise/todolino-apple{,-mac}-54.json`.
- Die Vorschlagskarten erscheinen erst nach dem Server-Deploy (todo PR #142). Build 53 wurde reserviert, aber (Stand 05:50) nicht hochgeladen.

## Build 78 (18.12.2026, „Dieser Mac“: Runner installieren, Karte 1B8250E4)
Nur macOS 0.1.1 (78) aus `40f2b47` (enthält PR #114), Freigabe Brain (Upload-Tor) 18.12., Upload nur über `tools/testflight-upload.sh`.
- "Upload succeeded", Build-ID `d222d723-fae2-487c-9541-07d103d51dbd`, `VALID`; intern `IN_BETA_TESTING`, extern `READY_FOR_BETA_SUBMISSION`, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) per `test-notes view` gleich der Datei.
- Der Knopf braucht den Wächter ab todolino-waechter PR #10 (bringt den Runner mit). Belege: `~/Development/orchestrator/runtime/nachweise/todolino-apple-mac-78.json` und `todolino-mac-paket4/`.
- Stolperstein wieder: In einem neu angelegten Worktree fehlte `App/Config/Signing.local.xcconfig` (siehe oben).

## Build 79 (18.12.2026, „Nur ansehen“ ohne Runner, Karte 1B8250E4)
Nur macOS 0.1.1 (79) aus `57915d4` (enthält PR #115), Freigabe Brain (Upload-Tor) 18.12., Upload nur über `tools/testflight-upload.sh`.
- "Upload succeeded", Build-ID `d26588d5-3cda-4672-be17-e5c914542281`, `VALID`; intern `IN_BETA_TESTING`, extern `READY_FOR_BETA_SUBMISSION`, nichts eingereicht; `usesNonExemptEncryption=false`; "Was testen" (`de-DE`) per `test-notes view` gleich der Datei.
- Belege: `~/Development/orchestrator/runtime/nachweise/todolino-apple-mac-79.json` und `todolino-mac-paket4/`.
