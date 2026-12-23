# Verbindung zur Todolino-Menüleiste

Todolino für macOS zeigt auf der vorhandenen Seite **Agenten & Runner** den Abschnitt **Todolino Wächter**. Todolino Wächter liefert dort dieselbe Ampel wie für das Menüleistensymbol, dazu den Zeitstempel der Statusdatei. **Status neu einlesen** liest die vorhandene Datei beim Wächter erneut und wartet auf dessen Antwort. Dazu muss eine Version von Todolino Wächter aus der Nachbesserung von Paket 1 laufen.

## Lokaler Vertrag

Beide Targets tragen die App-Gruppen-Berechtigung `<Development Team>.todo.ipc` und denselben Wert in `WatchdogAppGroup` in der Info.plist. Die signierten Apps ermitteln den gemeinsamen Ordner über `FileManager.containerURL`. Darin lauscht der Wächter am Unix-Socket `v1`. Es gibt keinen Netzwerkport, keinen zusätzlichen LaunchAgent und keine Änderungen an REST oder Datenbank.

| Anfrage | Wirkung |
| --- | --- |
| Ein Byte `S` (`0x53`) | Aktuellen Stand samt Grundcode lesen |
| Ein Byte `R` (`0x52`) | Statusdatei erneut lesen, dann Stand samt Grundcode zurückgeben |
| `s` (`0x73`) / `r` (`0x72`) | Bestehende v1-Antwort für macOS-Build 58 |

Pro Anfrage eine Verbindung. Die ersten neun Antwortbytes bestehen aus Ampel (0 unbekannt, 1 grün, 2 gelb, 3 rot) und acht Bytes Unix-Zeitstempel in Sekunden, unsigned big-endian. Null steht für einen fehlenden Zeitstempel. Bei v2 folgt ein Grundbyte (0 keiner, 1 Speicher, 2 Claude-Kontingent, 3 Codex-Kontingent, 4 veraltet, 5 Daten fehlen, 6 Daten unvollständig oder ungültig). Die Stärke kommt aus der bestehenden Ampel. Die Antwort enthält keine Kontodaten oder Pfade. Beide Befehle lesen Daten und starten keine Programme.

Die App nutzt die Kennung `de.linolaske.waechter` und die Info.plist-Angabe `WatchdogProtocolVersion`, wenn der Socket nicht antwortet. Damit kann sie zwischen einer fehlenden oder älteren Installation, einer geschlossenen App und einer laufenden App ohne Antwort unterscheiden. „Öffnen“ startet eine kompatible Installation ohne Aktivierung des Vordergrunds.

## „Dieser Mac“ (Protokoll 4)

| Anfrage | Wirkung |
| --- | --- |
| Ein Byte `D` (`0x44`) | Stand dieses Macs als JSON (Runner, Ordner, Konten, Speicher, Einstellungen) |
| `A` + eine JSON-Zeile | Feste Aktion (u. a. koppeln, Ordner freigeben/entfernen, Prüfbefehl, entkoppeln, abbrechen, anhalten), Antwort wie bei `D` |

Die Menüleiste führt nur diese festen Aktionen aus, nie einen übergebenen Befehl. Werte werden geprüft (Code, absoluter Pfad, UUID).

## Reproduzieren

`scripts/mac-watchdog-e2e.sh <Wächter-Checkout> /private/tmp/todolino-ipc-e2e --backend <Server> --out <Ordner>` baut und prüft beide echten Apps als signierte Debug-Bundles: ungekoppelter Mac ohne Runner, „Runner installieren“ (der Wächter baut ihn aus `TodoRunner` dieses Checkouts ein), Einrichten per Klick, erster Auftrag über launchd (eigenes Testlabel), Abbruch, Freigabe entfernen, Entkoppeln. Es benötigt einen Apple-Development-Signaturschlüssel des Todolino-Teams. Die Test-Bundles nutzen eigene Kennungen und eine separate App-Gruppe. Der Test startet keine Fenster, keinen Wächter-Takt und keinen Dienst an der installierten App. Die echten Ansichten zeichnet `WatchdogPageMacTests` im unsichtbaren AppKit-Testfenster. Die PNGs lassen sich mit `xcrun xcresulttool export attachments --test-id WatchdogPageMacTests --path <xcresult> --output-path <Verzeichnis>` exportieren. Der Test ist für macOS 27.2 belegt.
