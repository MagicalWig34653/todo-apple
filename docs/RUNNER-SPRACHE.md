# Runner: Sprach-Worker (Telefon T1, Schritt 4)

Der Mac-Runner (`TodoRunner`) bearbeitet Sprachaufträge des Kanals #brain (Backend: `contracts/voice.yaml` 1.3.0, `/v1/runner/voice/*`, ADR 0030).

## Ablauf
Claim (Lease 60 s, Generation) -> Heartbeat alle 30 s -> Aufnahme laden (SHA-256 aus dem Claim prüfen) -> lokal transkribieren (Deutsch) -> `POST /v1/runner/voice/jobs/{id}/transcript` (Transkript steht sofort im Kanal, der Server antwortet mit `intent` und `replyText`) -> Antwortaudio (M4A, höchstens 120 s / 5 MiB) -> `reply-audio` -> `result`.
- Der Runner spricht nur den `replyText` des Servers: `status` (Lage aus Command Center), `refused` (Klasse C wie löschen, übertragen, deployen: wird per Sprache nie ausgeführt, die Antwort verweist auf die App) oder `forwarded` (für die Brain-Session im Kanal). Der Sprach-Worker kennt nur die Sprach-API; aus einem Transkript entsteht keine Aktion, kein Agentenauftrag und keine Shell.
- 409/410/404 auf einem Aufruf bedeuten Besitzverlust: nichts mehr veröffentlichen, Verarbeitung abbrechen. Fehler werden als `errorCode` gemeldet (`transcription_failed`, auch bei leerem Transkript; `reply_failed`, wenn `/transcript` scheitert; `audio_corrupt`). Fällt nur die Sprachausgabe aus, geht die Antwort als Text.

## Fähigkeit "sprache"
Der Heartbeat `/v1/runner/voice/heartbeat` (alle 30 s) meldet `sprache` nur, wenn eine Spracherkennung bereit ist (WhisperKit-Modell oder whisper.cpp-Rückfall) UND eine deutsche Systemstimme existiert. Die OpenAI-Stimme zählt dafür nicht: Ohne lokale Stimme meldet der Runner die Fähigkeit nicht, damit der Rückfall immer da ist. Prüfen: `todo-runner voice-status`, `todo-runner doctor`.

## Einrichtung
- `todo-runner voice-setup [--model M]`: lädt das WhisperKit-Modell EINMALIG und ausdrücklich (huggingface.co) in `<Zustandsordner>/voice-models` und schreibt `voice.json`. Standard: `openai_whisper-large-v3-v20240930_turbo_632MB` (Apple Silicon, Deutsch); kleiner: `openai_whisper-small_216MB`. Beim Verarbeiten von Audio wird nie nachgeladen (`download: false`, fester Modellordner). Modelle gehören nie ins Repository.
- Deutsche Stimme: Systemeinstellungen > Bedienungshilfen > Gesprochene Inhalte > Systemstimme.
- `todo-runner run` startet den Sprach-Worker automatisch, wenn `voice.json` existiert. `voice-once [--timeout s]` bearbeitet genau einen Auftrag.

## Rückfall Spracherkennung: whisper.cpp
`todo-runner voice-setup --whisper-cpp <whisper-cli> <ggml-Modell>` (z. B. `brew install whisper-cpp`, Modell `ggml-small.bin` selbst laden). Der Runner nutzt whisper.cpp, wenn das WhisperKit-Modell fehlt oder WhisperKit scheitert; allein reicht es auch für die Fähigkeit. Ablauf: `afconvert` (macOS) wandelt die Aufnahme im Auftragsordner in 16 kHz Mono-WAV, `whisper-cli -m <Modell> -f <wav> -l de -nt -np` liefert den Text; die WAV-Datei wird danach gelöscht. Kein Netz.

## Sprachausgabe: lokale Stimme, optional OpenAI mit Kostendeckel
Standard ist die lokale deutsche Systemstimme (`AVSpeechSynthesizer`, nichts verlässt den Mac).
Lino hat am 03.12.2026 OpenAI-TTS erlaubt, wenn die Kosten begrenzt sind; Kostendeckel und lokaler Rückfall sind Pflicht, Kubus-Patientendaten gehen nie an OpenAI. Umsetzung:
- Einschalten nur ausdrücklich: `OPENAI_API_KEY=… todo-runner voice-setup --cloud-tts [--limit Zeichen] [--voice alloy] [--model gpt-4o-mini-tts]`. Der Schlüssel liegt im Schlüsselbund (Konto `voice-cloud-tts-key`), nie in `voice.json` oder im Log. Ausschalten: `voice-setup --cloud-tts off` (löscht auch den Schlüssel).
- An OpenAI geht nur der Antworttext des Servers (`POST https://api.openai.com/v1/audio/speech`, `response_format: pcm`), nie die Aufnahme und nie das Transkript. Der Runner wandelt das PCM selbst in M4A.
- Kostendeckel: Zeichen je Kalendermonat (Europe/Berlin) in `<Zustandsordner>/voice-usage.json`, Standard 200 000 (bei rund 15 USD je Million Zeichen etwa 3 USD im Monat). Gebucht wird vor dem Aufruf; passt eine Antwort nicht mehr hinein oder lässt sich die Buchung nicht speichern, spricht die lokale Stimme. `voice-status` zeigt den Monatsstand.
- Sperrbegriffe: Antworten mit `kubus` (Groß-/Kleinschreibung und Akzente egal) spricht immer die lokale Stimme (`blockedTerms` in `voice.json`, erweiterbar). Grenze: Das schützt nur Antworten, in denen der Begriff vorkommt; die Lage-Antwort nennt Projekte mit Namen, Kubus-Aufgaben tragen daher den Projektnamen.
- Lokaler Rückfall: ohne Schlüssel, über dem Deckel, bei Sperrbegriff und bei jedem OpenAI-Fehler (Netz, 4xx/5xx, zu lang) spricht die Systemstimme.

## Austauschbare Engine
Protokolle `SpeechToText` und `TextToSpeech` (`Sources/TodoRunner/Voice/VoiceEngines.swift`); Zusammenbau in `VoiceEngines.make` (`VoiceCLI.swift`): primäre Erkennung, optional `FallbackSpeechToText` (whisper.cpp), Stimme lokal oder `CappedCloudTextToSpeech` (OpenAI mit Deckel vor der lokalen Stimme).
Ein externes STT (z. B. VoiceStudio, NICHT gebündelt, AGPL, nur getrennt selbst installiert) wird über `todo-runner voice-setup --http <URL>` angebunden:
- **Loopback-Bindung:** Die Engine muss auf diesem Mac lauschen (127.0.0.1, ::1, localhost); andere Hosts lehnt der Runner ab. In der Engine selbst ebenfalls nur an 127.0.0.1 binden, LAN-Freigabe aus, kein Reverse-Proxy. Loopback ohne Schlüssel hieße: jeder Prozess auf dem Mac kann sie nutzen.
- **API-Key:** Die Engine muss einen Schlüssel verlangen; der Runner liest ihn aus `TODO_RUNNER_VOICE_KEY` und legt ihn im Schlüsselbund ab (Konto `voice-engine-key`).
- Vertrag: `POST <URL>/transcribe` mit Rohaudio und `Authorization: Bearer <Key>`, Antwort `{"text": "..."}`.

## Datenschutz
Audio geht nur an den Todolino-Server des Nutzers; die Spracherkennung läuft lokal. Mit eingeschalteter OpenAI-Stimme verlässt allein der Antworttext den Mac (siehe oben). Eingangs-, Zwischen- und Antwortdateien liegen in `<Zustandsordner>/voice-work/<Auftrag>-<Generation>/` (0700), werden nach Erfolg, Fehler und Besitzverlust gelöscht und beim Start eines Workers aufgeräumt. Logs enthalten nur Auftrags-IDs, Fehlercodes und den Weg der Sprachausgabe (OpenAI/lokal), nie Audio, Transkripte oder Antworttexte.

## Tests
- `swift test` (139 Tests): Fakes (Claim-Wettlauf, Lease-Verlust, Fehlerpfade, `/transcript` vor der Sprachausgabe, Klasse C nur gesprochen, Löschung, Log ohne Inhalt), Kostendeckel (Monatswechsel, Sperrbegriffe, Rückfall), whisper.cpp als echter Prozess mit echter `afconvert`-Wandlung, OpenAI-Stimme mit echter M4A-Kodierung, URLProtocol-Guard (Aufnahme geht nirgendwohin, OpenAI bekommt nur den Antworttext), echte AVSpeech-Ausgabe, CLI-Einrichtung.
- `scripts/voice-live.sh` (natives Backend, Scratch-SQLite): echter Ablauf mit Gerätetoken inklusive `/transcript` (Lage-Frage beantwortet, Klasse C abgelehnt, Projekt bleibt); mit `RUNNER_VOICE_MODEL_FOLDER` echte WhisperKit-Transkription; mit `NET_LOOPBACK_ONLY=1` läuft der gesamte Testprozess unter `sandbox-exec`, das nur Loopback erlaubt.
- CI: `.github/workflows/runner.yml` führt `swift test` für den Runner auf macOS aus.
