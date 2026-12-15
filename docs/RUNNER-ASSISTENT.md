# Runner: Assistent-Aufträge (Chat 10b)

Der Runner beantwortet Fragen der Seitenleisten-Assistenz. Vertrag: Runner-API `/v1/runner/assistant/*` des Hauptrepositorys.

- Fähigkeit `assistent` wird im gemeinsamen Heartbeat (`/v1/runner/voice/heartbeat`) gemeldet, sobald die `claude`-CLI ausführbar ist
  (`TODO_RUNNER_CLAUDE`). Läuft der Sprach-Worker, hängt er `assistent` an seine Meldung an (der Server behält nur die letzte).
- Ablauf: `POST claim` -> Job-Heartbeat alle 20 s (Lease 60 s; `cancelled: true` stoppt den Prozess, nichts wird gemeldet) -> `claude -p` -> `POST result`.
- Aufruf: `claude -p --output-format json --tools "" --no-session-persistence --disable-slash-commands --strict-mcp-config --safe-mode`,
  Prompt über stdin (Datei im 0700-Ordner), Arbeitsverzeichnis ein leerer temporärer Ordner unter `assistant-work/`, Zeitlimit 300 s.
- `--safe-mode` und `--no-session-persistence`: keine Hooks, Plugins oder persönlichen Anweisungen des Rechners, keine Sitzungsdatei.
  Der Aufruf schreibt damit keine Inhalte weg, auch nicht die fremder Konten.
  Beleg mit der echten CLI (Fallen: CLAUDE.md, Hooks; Schein-API, ohne Login und Kosten): `AssistantSafeModeTests`.
- Freigegebener Runner (Verwaltung → Assistent, ADR 0051 im Hauptrepository): Er beantwortet die Fragen aller Konten der
  Assistentenliste, jede nur mit den Rechten der fragenden Person. Der Server entscheidet, der Runner braucht keine Einstellung.
- Ergebnis: `ok:true` mit Text (auf `maxChars` gekürzt); Abo-Limit ("usage limit ... resets ...", Uhrzeit oder Epoche lesbar -> `retryAt`)
  -> `ok:false, code:"limit"`; alles andere -> `code:"failed"`.
- Fragen, Antworten und Prompts stehen nie im Log (nur Job-ID, Generation, Ergebniscode).
- Befehle: `todo-runner assistant-once [--timeout S]`, `run` startet den Worker mit, `doctor`/`status` nennen die Fähigkeit.
