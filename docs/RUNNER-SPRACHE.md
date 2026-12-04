# Runner: Sprach-Worker (Telefon T1, Schritt 4)

Der Mac-Runner (`TodoRunner`) bearbeitet Sprachaufträge des Kanals #brain (Backend: `contracts/voice.yaml` 1.4.0, `/v1/runner/voice/*`, ADR 0030).

## Ablauf
Claim (Lease 60 s, Generation) -> Heartbeat alle 30 s -> Aufnahme laden (SHA-256 aus dem Claim prüfen) -> lokal transkribieren (Deutsch) -> `POST /v1/runner/voice/jobs/{id}/transcript` (Transkript steht sofort im Kanal, der Server antwortet mit `intent` und `replyText`) -> Antwortaudio (M4A, höchstens 120 s / 5 MiB) -> `reply-audio` -> `result`.
- Lange Antworten: Gesprochen werden höchstens 1200 Zeichen (gemessen 88 s mit der Systemstimme, Grenze 120 s), gekürzt am letzten Satz- oder Zeilenende, dann „Den Rest findest du im Kanal.“ Der volle Text steht im Kanal (`replyText` im Ergebnis). Wird die Aufnahme trotzdem länger als erlaubt, spricht der Runner nur „Die Antwort ist zu lang zum Vorlesen. Du findest sie im Kanal.“
- Der Runner spricht nur den `replyText` des Servers: `status` (Lage aus Command Center), `refused` (Klasse C wie löschen, übertragen, deployen: wird per Sprache nie ausgeführt, die Antwort verweist auf die App) oder `forwarded` (für die Brain-Session im Kanal). Der Sprach-Worker kennt nur die Sprach-API; aus einem Transkript entsteht keine Aktion, kein Agentenauftrag und keine Shell.
- 409/410/404 auf einem Aufruf bedeuten Besitzverlust: nichts mehr veröffentlichen, Verarbeitung abbrechen. Fehler werden als `errorCode` gemeldet (`transcription_failed`, auch bei leerem Transkript; `reply_failed`, wenn `/transcript` scheitert; `audio_corrupt`). Fällt nur die Sprachausgabe aus, geht die Antwort als Text.

## Fähigkeit "sprache"
Der Heartbeat `/v1/runner/voice/heartbeat` (alle 30 s) meldet `sprache` nur, wenn eine Spracherkennung bereit ist (WhisperKit-Modell oder whisper.cpp-Rückfall) UND eine lokale Stimme bereit ist: die deutsche Systemstimme oder die externe Sprachausgabe auf diesem Mac, diese aber nur, wenn ihre Engine bei der letzten Prüfung geantwortet hat (der Runner prüft vor jeder Meldung, höchstens 2 s; ein hinterlegter Schlüssel allein reicht nicht). Die OpenAI-Stimme zählt dafür nicht: Ohne lokale Stimme meldet der Runner die Fähigkeit nicht, damit der Rückfall immer da ist. Prüfen: `todo-runner voice-status`, `todo-runner doctor`.

## Einrichtung
- `todo-runner voice-setup [--model M]`: lädt das WhisperKit-Modell EINMALIG und ausdrücklich (huggingface.co) in `<Zustandsordner>/voice-models` und schreibt `voice.json`. Standard: `openai_whisper-large-v3-v20240930_turbo_632MB` (Apple Silicon, Deutsch); kleiner: `openai_whisper-small_216MB`. Dabei holt es auch den Tokenizer in den Modellordner (`<Modell>/models/openai/whisper-*/tokenizer.json`) und lädt das Modell einmal (Kompilierung für diesen Mac; mit turbo rund 5 Minuten). Beim Verarbeiten von Audio wird nie nachgeladen (`download: false`, fester Modell- und Tokenizer-Ordner); fehlt der Tokenizer (Modellordner von vor dem 03.12.2026), gilt die Erkennung als nicht bereit (`voice-status`: „Tokenizer fehlt im Modellordner (`todo-runner voice-setup` erneut ausführen)“; fehlt das ganze Modell: „Modell fehlt“) statt aus dem Netz oder aus `~/Documents/huggingface` zu laden. Modelle gehören nie ins Repository.
- Deutsche Stimme: Systemeinstellungen > Bedienungshilfen > Gesprochene Inhalte > Systemstimme.
- `todo-runner run` startet den Sprach-Worker automatisch, wenn `voice.json` existiert. `voice-once [--timeout s]` bearbeitet genau einen Auftrag.
- **Nach jedem `voice-setup` den laufenden Runner neu starten**, sonst gilt die alte Einrichtung weiter. Läuft er als LaunchAgent (Plist aus `todo-runner launchd-plist`, Label Standard `de.todo.runner`): `launchctl kickstart -k gui/$(id -u)/<Label>`; sonst `todo-runner run` beenden und neu starten.

## Rückfall Spracherkennung: whisper.cpp
`todo-runner voice-setup --whisper-cpp <whisper-cli> <ggml-Modell>` (z. B. `brew install whisper-cpp`, Modell `ggml-small.bin` selbst laden). Der Runner nutzt whisper.cpp, wenn das WhisperKit-Modell fehlt oder WhisperKit scheitert; allein reicht es auch für die Fähigkeit. Ablauf: `afconvert` (macOS) wandelt die Aufnahme im Auftragsordner in 16 kHz Mono-WAV, `whisper-cli -m <Modell> -f <wav> -l de -nt -np` liefert den Text; die WAV-Datei wird danach gelöscht. Kein Netz.

## Sprachausgabe: lokale Stimme, optional externe Stimme und OpenAI mit Kostendeckel
Standard ist die lokale deutsche Systemstimme (`AVSpeechSynthesizer`, nichts verlässt den Mac). Optional spricht eine externe Sprachausgabe auf diesem Mac mit besserer Stimme (siehe „Externe Sprachausgabe“); sie gilt als lokal und spricht auch Kubus-Antworten.
Lino hat am 03.12.2026 OpenAI-TTS erlaubt, wenn die Kosten begrenzt sind; Kostendeckel und lokaler Rückfall sind Pflicht, Kubus-Patientendaten gehen nie an OpenAI. Umsetzung:
- Einschalten nur ausdrücklich, den Schlüssel dabei nicht in die Befehlszeile schreiben (sonst steht er in der Shell-History):
  ```sh
  read -rs OPENAI_API_KEY && export OPENAI_API_KEY   # Schlüssel einfügen, Eingabe bleibt unsichtbar
  todo-runner voice-setup --cloud-tts [--limit Zeichen] [--voice alloy] [--model gpt-4o-mini-tts]
  unset OPENAI_API_KEY
  ```
  Der Schlüssel liegt im Schlüsselbund (Konto `voice-cloud-tts-key`), nie in `voice.json` oder im Log. Ausschalten: `voice-setup --cloud-tts off` (löscht auch den Schlüssel).
- An OpenAI geht nur der Antworttext des Servers (`POST https://api.openai.com/v1/audio/speech`, `response_format: pcm`), nie die Aufnahme und nie das Transkript. Der Runner wandelt das PCM selbst in M4A.
- Kostendeckel: Zeichen je Kalendermonat (Europe/Berlin) in `<Zustandsordner>/voice-usage.json`, Standard 200 000 (bei rund 15 USD je Million Zeichen etwa 3 USD im Monat). Gebucht wird vor dem Aufruf (so kann kein paralleler Aufruf den Deckel überschreiten); scheitert der OpenAI-Aufruf, wird die Buchung zurückgenommen, sodass nur gelieferte Antworten zählen. Passt eine Antwort nicht mehr hinein oder lässt sich die Buchung nicht speichern, spricht die lokale Stimme. `voice-status` zeigt den Monatsstand.
- Warum je Mac und nicht je Konto in Todolino: Ein Runner gehört genau einem Konto, der Schlüssel liegt im Schlüsselbund dieses Macs, und die Kosten entstehen auf dem OpenAI-Konto dieses Schlüssels. Bei einem Mac (heute Linos Fall) ist der Deckel damit der Deckel des Nutzers. **Offen:** Mit mehreren Macs gilt der Deckel je Mac; die Anzeige in Todolino fehlt, weil `report_usage` (`contracts/usage.yaml`) nur Claude/Codex-Tokens kennt und eine Sprach-Zeile erst einen Vertrag braucht (Zeichen statt Tokens, Monatsgrenze je Konto). Lino hatte die Zählung pro Nutzer über `report_usage` skizziert (3906D275, Kommentar 1 und Nachtrag 8); ob das in T1-4 kommt, als Folgekarte oder entfällt, entscheidet er (Frage 7C8589C6 an Karte 044F3620, gestellt 04.12.2026).
- **Kubus-Sperre, strukturell (Server):** Der Server markiert jede Antwort mit `cloudVoice` (`contracts/voice.yaml` 1.4.0). Er setzt `false`, sobald eine gesprochene Zeile aus einem lokal-only-Projekt stammt: Projekt oder Elternprojekt heißt „…Kubus…“, oder Projekt bzw. Elternprojekt steht in `TODO_VOICE_LOCAL_ONLY_PROJECTS` auf dem Server (für Produktion: die ID von Kubus Website `E3C1E2AF-…`), samt aller Unterprojekte. Zeilen ohne Projekt gelten als lokal-only. Der Runner nutzt OpenAI nur bei `cloudVoice: true`; fehlt das Feld (älterer Server), spricht er lokal. Damit hängt die Sperre nicht mehr am Wortlaut: Auch „Empfängerliste geprüft“ im Unterprojekt Newsletter von Kubus Website bleibt lokal.
- Sperrbegriffe als zweite Prüfung: Antworten mit `kubus` (Groß-/Kleinschreibung und Akzente egal) spricht immer die lokale Stimme (`blockedTerms` in `voice.json`, erweiterbar).
- Lokaler Rückfall: ohne Schlüssel, ohne Freigabe des Servers, über dem Deckel, bei Sperrbegriff und bei jedem OpenAI-Fehler (Netz, 4xx/5xx) spricht die lokale Stimme (externe Sprachausgabe, falls eingerichtet, sonst die Systemstimme).

## Austauschbare Engine
Protokolle `SpeechToText` und `TextToSpeech` (`Sources/TodoRunner/Voice/VoiceEngines.swift`); Zusammenbau in `VoiceEngines.make` (`VoiceCLI.swift`): primäre Erkennung, optional `FallbackSpeechToText` (whisper.cpp), Stimme: Systemstimme, optional `FallbackTextToSpeech` (externe Sprachausgabe vor der Systemstimme), optional `CappedCloudTextToSpeech` (OpenAI mit Deckel vor der lokalen Stimme).
Eine externe Spracherkennung mit OpenAI-kompatibler Schnittstelle (ein lokaler Whisper-Server, getrennt selbst installiert, nie gebündelt) wird über `todo-runner voice-setup --http <URL> [--model M]` angebunden:
- **Loopback-Bindung:** Die Engine muss auf diesem Mac lauschen (127.0.0.1, ::1, localhost); andere Hosts lehnt der Runner ab. In der Engine selbst ebenfalls nur an 127.0.0.1 binden, LAN-Freigabe aus, kein Reverse-Proxy. Loopback ohne Schlüssel hieße: jeder Prozess auf dem Mac kann sie nutzen.
- **API-Key:** Die Engine muss einen Schlüssel verlangen; der Runner liest ihn aus `TODO_RUNNER_VOICE_KEY` und legt ihn im Schlüsselbund ab (Konto `voice-engine-key`).
- Vertrag (OpenAI-kompatibel): `POST <URL>/v1/audio/transcriptions` als `multipart/form-data` mit `file` (die Aufnahme), `model` (Standard `whisper-1`, sonst `--model`), `language=de`, `response_format=json` und `Authorization: Bearer <Key>`; Antwort `{"text": "..."}`. VoiceStudio nennt diese Schnittstelle laut ADR 0030; mit diesem Adapter geprüft ist keine bestimmte Engine (Tests gegen den Vertrag).

### Externe Sprachausgabe (bessere Stimme)
Eine externe Sprachausgabe auf diesem Mac (ADR 0030 Punkt 7, ein lokaler neuronaler TTS-Server, getrennt selbst installiert, nie gebündelt; Lizenz der Stimme selbst prüfen) wird angebunden mit:
```sh
read -rs TODO_RUNNER_VOICE_KEY && export TODO_RUNNER_VOICE_KEY   # Schlüssel der Engine, Eingabe bleibt unsichtbar
todo-runner voice-setup --http-tts http://127.0.0.1:<Port> [--voice <Stimme>] [--model <Modell>]
unset TODO_RUNNER_VOICE_KEY
```
- Nicht geprüft: Ob eine konkrete Engine (Piper-Server, VoiceStudio oder andere) diesen Vertrag mit WAV-Antwort anbietet, ist offen. Getestet ist der Adapter nur gegen einen Ersatzdienst auf Loopback, der mit der macOS-Stimme „Anna“ spricht; eine bessere Stimme war bisher nicht angebunden.
- Stimme: Die Stimmnamen nennt die Engine (ihre Stimmenliste bzw. Doku). Ohne `--voice` sendet der Runner `alloy`, den Namen einer OpenAI-Stimme, den lokale Engines meist nicht kennen.
- Vertrag (einfaches TTS-JSON, OpenAI-kompatibel): `POST <URL>/v1/audio/speech` mit `{"model": "tts-1", "input": "<Antworttext>", "voice": "alloy", "response_format": "wav"}` (Modell und Stimme per `--model`/`--voice`) und `Authorization: Bearer <Key>`; Antwort: WAV. Der Runner wandelt die WAV selbst in M4A (höchstens 120 s / 5 MiB) und löscht die Zwischendatei.
- Wie bei der Erkennung: nur Loopback (127.0.0.1, ::1, localhost), Schlüssel Pflicht (Schlüsselbund, Konto `voice-tts-engine-key`, nie in `voice.json`). Die Engine muss selbst offline arbeiten, sonst verlässt der Antworttext den Mac.
- Rückfall: Ist sie nicht erreichbar oder scheitert sie, spricht die Systemstimme; das Log nennt den Weg („externe Stimme“ / „Systemstimme“). Mit OpenAI-Stimme bleibt die Reihenfolge: OpenAI (nur mit Freigabe des Servers und im Deckel), sonst externe Stimme, sonst Systemstimme.
- `voice-status` prüft, ob der Dienst antwortet (höchstens 2 s): „Externe Sprachausgabe: <URL> (Modell …, Stimme …), erreichbar, Rückfall Systemstimme“ oder „…, nicht erreichbar: es spricht die Systemstimme“; ohne deutsche Systemstimme „…, erreichbar, ohne Rückfall (keine deutsche Systemstimme)“ bzw. „…, nicht erreichbar, und es gibt keine deutsche Systemstimme: niemand kann sprechen (Engine starten oder …)“, dann wird die Fähigkeit nicht gemeldet. Die Zeile „Sprachausgabe:“ nennt, wer spricht (externe Stimme / deutsche Systemstimme / keine Stimme bereit). Fehlt der Schlüssel, nennen Einrichtung und Status den Befehl zum Setzen. Ausschalten: `voice-setup --http-tts off` (löscht auch den Schlüssel). Danach den Runner neu starten.

## Zeiten je Schritt
Jeder Auftrag schreibt eine Zeile ins Runner-Log: `Zeiten <Auftrag>: Laden x s, Erkennung x s, Antwort x s, Sprachausgabe x s, Hochladen x s, Ergebnis x s, gesamt x s` (Antwort = `/transcript`, Sprachausgabe = ganze Antwortdatei).
Gemessen am 03.12.2026 (`scripts/voice-live.sh`, natives Backend lokal, Mac unter hoher Last, Modell turbo, Aufnahme 3 s, Erkennung inklusive Laden des Modells beim ersten Auftrag):

| Fall | Laden | Erkennung | Antwort | Sprachausgabe | Hochladen | Ergebnis | gesamt |
|---|---|---|---|---|---|---|---|
| echte Erkennung (turbo), kurze Antwort | 0,1 s | 4,4 s | 0,1 s | 3,0 s | 1,6 s | 2,2 s | 11,4 s |
| lange Lage (2502 Zeichen, gesprochen 1074) | 0,0 s | 0,0 s (Platzhalter) | 0,1 s | 3,1 s | 0,1 s | 0,1 s | 3,4 s |

Einordnung: Lino nennt 2–3 s bis zum ersten Ton. T1 arbeitet mit Dateien (Antwort ganz erzeugen, hochladen, die App lädt sie danach), der erste Ton kommt also frühestens nach „gesamt“. 2–3 s sind erst mit Streaming in T2 erreichbar. Der größte Posten ist die Erkennung; ein laufender Runner lädt das Modell nur beim ersten Auftrag.

## Datenschutz
Audio geht nur an den Todolino-Server des Nutzers; die Spracherkennung läuft lokal. Die externe Sprachausgabe bekommt den Antworttext nur auf Loopback. Mit eingeschalteter OpenAI-Stimme verlässt allein der Antworttext den Mac (siehe oben). Eingangs-, Zwischen- und Antwortdateien liegen in `<Zustandsordner>/voice-work/<Auftrag>-<Generation>/` (0700), werden nach Erfolg, Fehler und Besitzverlust gelöscht und beim Start eines Workers aufgeräumt. Logs enthalten nur Auftrags-IDs, Fehlercodes und den Weg der Sprachausgabe (OpenAI/lokal), nie Audio, Transkripte oder Antworttexte.

## Tests
- `swift test` (163 Tests, Stand 04.12.2026): Fakes (Claim-Wettlauf, Lease-Verlust, Fehlerpfade, `/transcript` vor der Sprachausgabe, Klasse C nur gesprochen, Löschung, Log ohne Inhalt, gekürzte Sprachfassung, Zeiten je Schritt), Cloud-Freigabe nur mit `cloudVoice` des Servers, Kostendeckel (Monatswechsel, Sperrbegriffe, Rückfall, keine Buchung bei Fehler), OpenAI-kompatible HTTP-Erkennung, whisper.cpp als echter Prozess mit echter `afconvert`-Wandlung, OpenAI-Stimme mit echter M4A-Kodierung, URLProtocol-Guard (Aufnahme geht nirgendwohin, OpenAI bekommt nur den Antworttext), echte AVSpeech-Ausgabe (längste Sprachfassung 1196 Zeichen = 88 s), Tokenizer im Modellordner (eigene Meldung, wenn nur der Tokenizer fehlt), externe Sprachausgabe (Vertrag `/v1/audio/speech`, WAV nach M4A, Loopback-Pflicht, Rückfall Systemstimme, bereit nur bei antwortender Engine, Fähigkeit und `voice-status` bei Engine aus ohne Systemstimme), CLI-Einrichtung.
- Live externe Sprachausgabe: `TODO_VOICE_LIVE_TTS_URL=http://127.0.0.1:<Port> TODO_VOICE_LIVE_TTS_KEY=<Key> swift test --filter ExternalVoiceLiveTests` gegen einen echten TTS-Server auf Loopback (04.12.2026 mit einem `say`-Server als Stand-in: 6,6 s Antwort in 1,5–4,5 s je nach Last, falscher Schlüssel → Systemstimme, `voice-status` „erreichbar“).
- `scripts/voice-live.sh` (natives Backend, Scratch-SQLite): echter Ablauf mit Gerätetoken inklusive `/transcript` (Lage-Frage beantwortet, Klasse C abgelehnt, Projekt bleibt; lange Lage gekürzt gesprochen; Kubus-Unterprojekt ohne das Wort bleibt lokal); mit `RUNNER_VOICE_MODEL_FOLDER` echte WhisperKit-Transkription (03.12.2026 mit dem Standardmodell turbo aus `voice-setup`: 6/6 grün); mit `NET_LOOPBACK_ONLY=1` läuft der gesamte Testprozess unter `sandbox-exec`, das nur Loopback erlaubt.
- CI: `.github/workflows/runner.yml` führt `swift test` für den Runner auf macOS aus.
