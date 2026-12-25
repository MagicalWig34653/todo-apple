# Apple – Status

Hier stehen nur die laufenden Nachträge. Älteres: `docs/archiv/STATUS-bis-2026-12-10.md`. Neue Nachträge oben anfügen.


## 25.12.2026 – Keine alten Reiterleisten in der App (`11F45981`, f-defd939e)

- Code durchsucht: keine Reiterleiste mit Unterlinie oder beigen Zählern. Kein Code geändert.
- Belege hell und dunkel: `docs/screenshots/view-switchers-11F45981/` (vorhandene Bilder; dunkler Überblick Stand 15.12.). Nicht im Bild: Deploy-Blatt, „Aufgaben“-Segmente, Chat-Filter (nur im Code geprüft).
- Offen: Die Projekt-Reiter sind eckiger als das System-Segment (Liste/Board, Überblick). Ob angeglichen wird, entscheidet Lino.

## 24.12.2026 – Neues App-Symbol: Upload vorbereitet, wartet auf das Upload-Tor (`37259666`, f-d1478a72, PR #181)

- `origin/main` eingemischt (`18468af`), Buildnummer 104 reserviert (`06ea44d`); App-Quellen gegenüber `cf13ef4` sonst unverändert.
- Icon-Bilder (iPhone, iPad, Mac, Watch, Browser) und Nachweise: `orchestrator/runtime/nachweise/f-d1478a72/`, `todolino-apple-104.json`, `todolino-apple-mac-104.json`.
- **Kein Archiv 104:** die Build-Warteschlange (`sparsam`) war dreimal länger als 20 Minuten belegt (zuletzt 21:25 bis 21:46). CI auf `06ea44d` (Lauf 51648753815) stand um 22:19 noch in der GitHub-Warteschlange. `f-d1478a72/upload-befehl.sh` baut es nach, prüft das Tor und lädt hoch.
- Nächster Schritt: Brain sichtet die Bilder, PR #181 zusammenführen, dann `upload-befehl.sh`. iOS-Build 103 ist durch 104 ersetzt und wird nicht mehr hochgeladen.
