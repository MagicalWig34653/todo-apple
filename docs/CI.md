# CI: drei Teststufen, gebündelte Mac-Läufe

Stand 26.12.2026. Regeln: Orchestrator `docs/testumfang.md` (Stufen und „Mac-Läufe bündeln“); Entscheidungen dazu in [entscheidungen.md](entscheidungen.md).

## Was läuft wann

| Anlass | Was läuft | Name des Urteils |
|---|---|---|
| Push auf einen Arbeitszweig, auch `bundle/**`; PR aus einem Fork | nur Linux: Auswahl mit ihren Tests, Links und Zugangsdaten, bei „Voll“ die Skript-Selbsttests | `test-scope (docs)`, wenn keine Mac-Tests nötig sind, sonst `linux-check (<Stufe>)` |
| Gestarteter Lauf auf `bundle/**` (gemeinsame Startreihenfolge) | die Stufe aller Änderungen seit `main`, mit Macs | `test-scope (<Stufe>)`, `full` nur mit allen iPhone-Bereichen |
| Nachts (gemeinsame Startreihenfolge, Repos nacheinander) | alles, nur wenn `main` noch keinen Volllauf (grün oder rot) hat | `test-scope (full)` |
| Vor einem Release, von Hand | alles: Workflow „Tests“ auf dem Release-Stand starten | `test-scope (full)` |

`linux-check` ist kein Prüfbeleg: die Mac-Tests stehen noch aus und laufen im Bündel.

## Stufen

| Stufe | Wann | Tests |
|---|---|---|
| Doku | nur Texte und Doku, oder ein Bündel ohne Änderung | Links und Zugangsdaten in den geänderten Dateien |
| Klein | ein Bereich der App oder einzelne Tests | die Tests dieses Bereichs; bei Bildschirmen mit eigenen Tests nur diese (unten) |
| Voll | Risiko, CI, Testwerkzeuge, gemeinsamer Kern, unbekannte Datei | TodoCore, Mac-Tests, Runner, Büro, Überblick-Filter, iPhone-Bereiche der Änderung |

iPhone-Oberflächentests: im Bündel nur die geänderten Bereiche (`scripts/ci-areas.py`), nachts und von Hand alle.

**Kleine Änderung an einem Bildschirm (29.12.2026):** Ändert ein Bündel nur Bildschirme aus `SCREENS` in `scripts/ci-areas.py` (dazu höchstens UI-Testdateien und Doku), laufen vor dem Merge nur deren Tests. Kommt ein Bildschirm ohne Eintrag dazu, laufen wieder die ganzen Bereiche. Stufe „Voll“, Nachtlauf und Läufe von Hand sind unverändert. Ist eine Datei als Ganzes nur für das iPhone übersetzt (`#if os(iOS)`), entfallen auch die Mac-Tests.

Der Name des Urteils sagt, was lief: `test-scope (full)` nur mit allen iPhone-Bereichen. Ein Risiko-Bündel mit nur einem Teil davon heißt `test-scope (small)`: gut zum Mergen, kein Release-Beleg.

## Bündeln

1. Arbeit in einen Branch `bundle/<Datum>-<Nr>` zusammenführen und pushen: ein Lauf für alles. Er startet, sobald Macs frei sind (höchstens 5 für alle Repos; `bundle/urgent-…` zuerst, sonst der älteste).
2. Höchstens ein Bündel-Lauf je Repo arbeitet; der nächste Stand wartet im Zweig. Kein gestarteter Lauf wird abgebrochen.
3. Läufe von Hand (auch nachts und vor einem Release) warten getrennt davon und können neben einem Bündel laufen.
4. Grünes Bündel nach `main` mergen. Nach dem Merge läuft nichts.

## Dateien

- `.github/workflows/tests.yml`: einziger Workflow, der auf Push und PR reagiert.
- `scripts/test_level.py`: Auswahl und Urteil; Tests in `scripts/test_level_test.py`.
- Von Hand: `pictures.yml` (Review-Bilder).
- Images werden hier keine gebaut.

## Bau wiederverwenden (28.12.2026)

Jeder Job mit iPhone-Oberflächentests braucht TodoCore samt Tests, um die Testdaten anzulegen (Bau 5 bis 9 Minuten). `TodoCore/.build` liegt darum im Actions-Cache, Schlüssel aus Xcode-Build und den Quellen von TodoCore; nur ein genauer Treffer wird benutzt (`TODO_UITEST_SEED_PREBUILT=1`, kein erneuter Bau). Caches von `main` (Nachtlauf) sehen alle Zweige.
