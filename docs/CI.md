# CI: drei Teststufen

Stand 26.12.2026. Regel: Orchestrator `docs/testumfang.md`; Entscheidung dazu in [entscheidungen.md](entscheidungen.md).

| Stufe | Wann | Was läuft |
|---|---|---|
| Doku | nur Texte und Doku | Links und Zugangsdaten in den geänderten Dateien, kein Mac |
| Klein | ein Bereich der App oder einzelne Tests | die Tests dieses Bereichs |
| Voll | Risiko, CI, Testwerkzeuge, gemeinsamer Kern, unbekannte Datei, Label `full-tests`, von Hand, nachts | alles |

- Urteil ist der Job `test-scope (docs|small|full)` in `.github/workflows/tests.yml`.
- Die Auswahl steht in `scripts/test_level.py`, ihr Test in `scripts/test_level_test.py`.
- iPhone-Oberflächentests: vor dem Zusammenführen nur die geänderten Bereiche (`scripts/ci-areas.py`), nachts alle.
- Nachtlauf: `.github/workflows/nightly.yml`; von Hand: Actions, „Nightly“, „Run workflow“.
- Images werden hier keine gebaut.
