# T2-U E2E-Smoke App ↔ Server (Karte 1E1E5195)

- **Stand:** 5.12.2026. App: `k5/t2u-e2e-smoke` (ab k8/t2u-app-fragen, abgeglichen auf Server b4d7dfd4). Server: PR #35, `origin/t3/t2u-server` f2d69c8c (`contracts/voice.yaml` 1.6.0).
- **Lauf:** `scripts/smoke-telefon.sh` (holt einen sparsam-Platz, startet MariaDB 12.3 im Docker-Container, OpenAI-Stand-in `scripts/telefon-openai-standin.py` auf Loopback, Server mit und ohne Schlüssel, führt `PhoneE2ETests` aus, räumt auf). Ohne `TODO_E2E_SERVER` überspringt TodoCore den Test.
- **Geprüft (echter `APIClient`, `PhoneCall`, WebSocket):** Start 201 mit `streamPath`/`usage`, Agenda (blockierend zuerst), Weiter → `item` mit Optionen A/B, propose → Satz, vor dem Bestätigen nichts gespeichert, confirm → gespeichert mit `answeredVia=telefon`, Später bleibt offen, Ende → Zusammenfassung in #brain („1 beantwortet, 1 auf später“). Negativ: 403 `voice_not_allowed` (Konto ohne Freigabe), 409 `no_route` ohne Schlüssel (App zeigt `.noRoute`).
- **Vertragsabweichungen App ↔ #35:** keine gefunden. Es gibt darum keine Patch-Datei.
- **Grenze:** Der Stand-in ruft keine Werkzeuge auf; `propose_answer`/`confirm_answer` des Assistenten und echtes Audio sind nicht Teil des Smokes (Realtime-Smoke gegen OpenAI bleibt Schritt nach dem Deploy, Server-Doku Punkt 7).
