# Überblick-Filter angeglichen (Karte 5B836055) – Bilder der echten App

Quelle: `OverviewFilterUITests` (iPhone 18 Pro, iPad Pro 13", echtes lokales Backend) und `OverviewFilterStatesMacTests` (Mac). Stand: Commit nach `6ae2ece`.

| Bild | Hier prüfen |
|---|---|
| iphone-hell-5-eingeklappt / iphone-dunkel-5-eingeklappt | Handy, kein Filter gesetzt: nur Suchfeld und ein Knopf „Filter“, die erste Karte steht gleich darunter (vorher fünf Menüs davor). |
| iphone-hell-6-eingeklappt-gesetzt / iphone-dunkel-6-eingeklappt-gesetzt | Handy, zwei Filter gesetzt, Leiste eingeklappt: Knopf „Filter“ zeigt die Zahl 2, darunter „1 Treffer“, „Alle zurücksetzen“ und die Treffer-Karte. |
| iphone-hell-2-kombiniert / iphone-dunkel-2-kombiniert | Handy, Leiste aufgeklappt, alle fünf Menüs gesetzt: Knopf zeigt 5, Pfeil nach oben. |
| iphone-hell-3-leer / iphone-dunkel-3-leer | Handy, Filter ohne Treffer: „Keine Karte passt“ mit Erklärung und „Alle zurücksetzen“, Zahl 5 am Knopf. |
| iphone-hell-1-ohne-filter / -dunkel- | Handy ohne Filter: Menüs aufgeklappt, alle Karten. |
| iphone-hell-4-gespeichert / -dunkel- | Handy, gespeicherter Filter angewendet (1 Treffer). |
| ipad-hell-2-kombiniert / ipad-dunkel-2-kombiniert | iPad: alle Menüs ohne Einklappen in einer Zeile, fünf gesetzt, „1 Treffer“. |
| ipad-hell-3-leer / ipad-dunkel-3-leer | iPad, Leerzustand „Keine Karte passt“ mit „Alle zurücksetzen“. |
| ipad-*-1-ohne-filter, ipad-*-4-gespeichert | iPad ohne Filter; mit gespeichertem Filter. |
| mac-leer-2-waehrend-hell / -dunkel | Mac: Suche ohne Treffer, „0 Treffer“, „Keine Karte passt“; Menüs wie bisher in einer Zeile (kein Einklappen am Mac). |
| mac-laden-3-nachher-hell / -dunkel | Mac: Meilenstein-Filter gesetzt, nur die Karte des Meilensteins. |
