# Verbindung zur Todolino-Menüleiste

Todolino für macOS zeigt auf der vorhandenen Seite **Agenten & Runner** den Abschnitt **Menüleiste**. Todolino Wächter liefert dort dieselbe Ampel wie für das Menüleistensymbol, dazu den Zeitstempel der Statusdatei. **Status neu einlesen** liest die vorhandene Datei beim Wächter erneut und wartet auf dessen Antwort. Dazu muss eine Version von Todolino Wächter mit Paket 1 laufen.

## Lokaler Vertrag

Beide Targets tragen die App-Gruppen-Berechtigung `<Development Team>.todo.ipc` und denselben Wert in `WatchdogAppGroup` in der Info.plist. Die signierten Apps ermitteln den gemeinsamen Ordner über `FileManager.containerURL`. Darin lauscht der Wächter am Unix-Socket `v1`. Es gibt keinen Netzwerkport, keinen zusätzlichen LaunchAgent und keine Änderungen an REST oder Datenbank.

| Anfrage | Wirkung |
| --- | --- |
| Ein Byte `s` (`0x73`) | Aktuellen Stand aus dem Menüleistenmodell lesen |
| Ein Byte `r` (`0x72`) | Statusdatei erneut lesen, dann denselben Stand zurückgeben |

Je Anfrage eine Verbindung und eine Antwort mit neun Bytes. Byte 1 kodiert die Ampel (0 unbekannt, 1 grün, 2 gelb, 3 rot). Die übrigen acht Bytes sind der Unix-Zeitstempel in Sekunden, unsigned big-endian. Null steht für einen fehlenden Zeitstempel. Alte oder unvollständige Daten liefert der Wächter als unbekannte Ampel. Die Antwort überträgt weder Kontodaten noch Ordnerpfade. Der Wächter akzeptiert nur die beiden Leseoperationen und führt dafür keine Programme aus. Für spätere Befehle mit weitergehenden Rechten ist die Absicherung des Absenders gesondert zu prüfen.

## Reproduzieren

`scripts/mac-watchdog-e2e.sh <Wächter-Checkout> /private/tmp/todolino-ipc-e2e` baut und prüft beide echten Apps als signierte Debug-Bundles. Es benötigt einen Apple-Development-Signaturschlüssel des Todolino-Teams. Die Test-Bundles nutzen eigene Kennungen und eine separate App-Gruppe. Der Test startet keine Fenster, keinen Wächter-Takt und keinen Dienst an der installierten App. Mit `--images <Verzeichnis>` schreibt er zusätzlich die gerenderten Zustände des echten SwiftUI-Abschnitts. Der Test ist für macOS 27.2 belegt.
