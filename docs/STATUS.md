# Apple – Status

Hier stehen nur die laufenden Nachträge. Älteres: `docs/archiv/STATUS-bis-2026-12-10.md`. Neue Nachträge oben anfügen.

## 24.12.2026 – macOS-Warteschlange bei GitHub entlastet (f-bfdaaa95)

- `App`: Plan-Job auf Linux wählt die Bereiche, ein gemeinsamer Mac-Job statt zwei kurzer, Simulator-Jobs nur bei PRs (Entwurf: betroffen, fertig: alle).
- `iOS UI` auf main (bisher nur auf `ci/ios-ui/**`-Branches): Abbrechen veralteter Läufe, höchstens 3 Jobs gleichzeitig, Push testet nur betroffene Bereiche, manuell alles.
- Offen: Branch `brain/iphone-for-you-59c7cac4` bringt eine eigene `ios-ui.yml` mit; beim Zusammenführen die Fassung von main nehmen (Gruppen stehen in `scripts/ci-areas.py`).
