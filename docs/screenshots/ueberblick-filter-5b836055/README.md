# Überblick-Filter angeglichen (Karte 5B836055) – Bilder der echten App

Quelle: `OverviewFilterUITests` (iPhone, iPad Pro 13", echtes lokales Backend aus PWA-main 6746bb65) und `OverviewFilterStatesMacTests` (Mac). Jedes Bild gibt es hell und dunkel (`-hell-`/`-dunkel-`).

| Bild | Hier prüfen |
|---|---|
| iphone-*-5-eingeklappt | Handy, kein Filter: nur Suchfeld und Knopf „Filter“, darunter „Gespeichert“ und gleich die erste Karte. |
| iphone-*-6-eingeklappt-gesetzt | Handy, 5 Filter gesetzt, eingeklappt: Zahl 5 am Knopf „Filter“ (lesbar, auch dunkel), „1 Treffer“, „Alle zurücksetzen“ und „Gespeichert“ in einer Zeile. |
| iphone-*-7-aufgeklappt-gesetzt | Handy, aufgeklappt: alle fünf gesetzten Menüs (Mir, Offen, Label, Meilenstein, Frist) stehen umgebrochen vollständig im Bild, keins abgeschnitten. |
| iphone-*-8-eingeklappt-gespeichert | Handy, eingeklappt: „Gespeichert“ bleibt ohne Aufklappen erreichbar (wie in der PWA). |
| iphone-*-9-meilenstein-weg | Handy: gelöschter Meilenstein, Hinweis „Den gewählten Meilenstein gibt es nicht mehr.“ mit „Filter entfernen“ (wie in der PWA). |
| iphone-*-1-ohne-filter, -4-gespeichert | Handy aufgeklappt ohne Filter; mit angewendetem gespeicherten Filter („1 Treffer“). |
| iphone-*-2-kombiniert | Handy, alle fünf Menüs gesetzt, „1 Treffer“. |
| iphone-*-3-leer | Handy, Leerzustand: „0 Treffer“, „Keine Karte passt“ mit Erklärung und „Alle zurücksetzen“. |
| ipad-*-2-kombiniert | iPad: alle Menüs in einer Zeile (kein Einklappen), fünf gesetzt, „1 Treffer“. |
| ipad-*-3-leer | iPad, Leerzustand mit „Alle zurücksetzen“. |
| ipad-*-1-ohne-filter, -4-gespeichert | iPad ohne Filter; mit gespeichertem Filter. |
| mac-filter-gesetzt-* | Mac: Status „Offen“ und Suche „Startseite“ gesetzt, „1 Treffer“, nur die passende Karte; alle Menüs in einer Zeile. |
| mac-filter-leer-* | Mac: Suche ohne Treffer, „Keine Karte passt“ mit „Alle zurücksetzen“. |
