## 1 · Gerüst und Für dich

> Die App bekommt den Aufbau der PWA: dieselben vier Reiter, Wörter, Reihenfolge und Knöpfe. Sie sieht weiter aus wie eine iOS-App (Systemleisten, Blätter, Wischen), nicht wie eine Webseite. Noch ist nichts umgebaut. Karte 1B8D2CE0.

![PWA · iPhone](bilder/foryou-iphone-pwa.jpg)
![App heute · iPhone](bilder/foryou-iphone-app.jpg)
![PWA · iPad](bilder/foryou-ipad-pwa.jpg)
![App heute · iPad](bilder/foryou-ipad-app.jpg)

**Hier prüfen:** Soll die App unten und links genau so gegliedert sein wie im jeweils linken Bild (PWA)?

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Reiter iPhone | 5: Für dich, Jetzt, Projekte, Planen, Suche | 4: **Für dich, Aufgaben, Projekte, Suche** |
| Oben rechts | Avatar links, „+“ schwebt unten | **„+“ und Avatar oben rechts**, kein schwebender Knopf |
| Seitenleiste iPad | 10 Einträge plus Projekte, Konto oben | **Aufgabe erstellen**, die 4 Bereiche, Meine Projekte, **Konto unten** |
| Aufgaben | „Planen“: Heute, Anstehend, Eingang; Kalender als Symbol | **„Aufgaben“**: Liste oder Kalender; Heute, Anstehend, Als Nächstes, Eingang |
| Für mich | eigener Abschnitt, darunter Agenten-Kacheln und „Heute“ | Umschalter **Für mich / Alle** an „Braucht dich“; Kacheln und „Heute“ entfallen |
| Braucht dich | Frage nur mit Knöpfen | Rückfrage, Review, Fällig; **eigene Antwort schreiben**; „Erledigt“ an Fälligem |
| Weitere Ansichten | verteilt auf Reiter, Seitenleiste, Avatar-Menü | unten in Für dich: **Überblick, Aktivität, Brain, Plätze, Kosteneffizienz** |

## 2 · Überblick und Jetzt

> „Jetzt“ ist in der PWA kein Reiter, sondern eine Zeile oben in „Für dich“ („2 laufen · 2 warten auf dich“). „Steuerzentrale“ heißt in der PWA „Überblick“.

![PWA · iPhone](bilder/now-iphone-pwa.jpg)
![App heute · iPhone](bilder/now-iphone-app.jpg)
![PWA · iPad](bilder/now-ipad-pwa.jpg)
![App heute · iPad](bilder/now-ipad-app.jpg)

![PWA Überblick · iPhone](bilder/overview-iphone-pwa.jpg)
![App „Steuerzentrale“ · iPhone](bilder/overview-iphone-app.jpg)
![PWA Überblick · iPad](bilder/overview-ipad-pwa.jpg)
![App „Steuerzentrale“ · iPad](bilder/overview-ipad-app.jpg)

**Hier prüfen:** Oben Jetzt, unten Überblick. Reicht „Jetzt“ als Zeile in „Für dich“ statt eines eigenen Reiters?

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Einstieg | eigener Reiter und Seitenleisten-Eintrag | Zeile **Jetzt** oben in „Für dich“ |
| Kopf | nur Überschrift und Stand | 4 Kacheln: **Wartet auf dich, Läuft gerade, Zuletzt fertig, Ohne Lebenszeichen**; „Live“ mit Stand |
| Reihenfolge | Läuft gerade, Wartet auf dich, Projekte | iPhone und iPad wie PWA: Kacheln, Läuft gerade, Wartet auf dich, Projekte |
| Name | „Steuerzentrale“ | **„Überblick“** |
| Reiter im Überblick | Überblick, Updates, Fragen | **Board, Offene Fragen, Reviews, Updates**; Umschalter Kanban / Liste |
| Abweichung (SwiftUI) | | Aktualisieren durch Herunterziehen zusätzlich zum Knopf (iOS-Gewohnheit) |

## 3 · Projekte und Board

> Hier liegen beide schon nah beieinander. Es geht um Kopfzeile, Gruppierung und Wörter.

![PWA · iPhone](bilder/board-iphone-pwa.jpg)
![App heute · iPhone](bilder/board-iphone-app.jpg)
![PWA · iPad](bilder/board-ipad-pwa.jpg)
![App heute · iPad](bilder/board-ipad-app.jpg)

**Hier prüfen:** Kopf des Projekts (Teilen, Rolle, Reiter) und die Liste: eine Reihe mit Statusmarke statt Gruppen.

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Projektliste | Unterprojekte zugeklappt, ohne „…“ | Baum wie PWA, je Zeile **„…“**, Marken und Aufgabenzahl |
| Kopf | Umschalter Liste / Board; Teilen, Kommentare, Deploy im „…“ | Oben: **Anzeige, Kommentare, „…“, „+“**; darunter **Teilen** und „Du: Eigentümer“ |
| Reiter | keine | **Aufgaben, Deploy** (Deploy nur, wenn es ein Ziel oder Recht gibt, wie in der PWA) |
| Liste | Gruppen Offen, In Arbeit, In Prüfung; Unterprojekt als Zeile | eine Liste, Status als **Marke an der Karte** (Standard „Gruppieren“ wie PWA) |
| Zeile | „P1“, „Heute 18:48“, Beschreibung mit Sternchen | **„Hoch / Mittel“**, „Fällig …“, Formatierung statt Sternchen |
| Board | Spalten zum Wischen | bleibt; Karten-Kurz-ID wie PWA |
| Abweichung (SwiftUI) | | Verschieben per Ziehen und Wischaktionen bleiben (nativ besser) |

## 4 · Karte mit Chat

> In der PWA steht der Chat unter Beschreibung und Anhängen, mit Büroklammer. In der App kommt er erst nach allen Feldern: am iPhone ist er beim Öffnen nicht zu sehen.

![PWA · iPhone](bilder/talk-iphone-pwa.jpg)
![App heute · iPhone](bilder/talk-iphone-app.jpg)
![PWA · iPad](bilder/talk-ipad-pwa.jpg)
![App heute · iPad](bilder/talk-ipad-app.jpg)

**Hier prüfen:** Dieselbe Karte, dieselben drei Nachrichten. Sollen Felder nach oben kompakt bzw. am iPad nach rechts?

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Kopfzeile | „Fertig“, Projekt-Menü, „…“ | Projekt, **vorige / nächste Karte, „…“, schließen** |
| Felder iPhone | 7 große Zeilen vor dem Inhalt | **Zuständig, Datum, Priorität**, Rest hinter „Weitere Felder“ |
| Reiter | keine; „Aktivität“ zum Aufklappen | **Übersicht, Verlauf** |
| Agentenstand | Kasten „Agent“; zeigte 0 %, die PWA 60 % für dieselbe Karte | **„Letzte Meldung“** mit demselben Prozentwert, „Alle im Verlauf“ |
| Chat | Eingabe ohne Anhang | **„Nachricht schreiben“ mit Büroklammer**, Nachrichten gut sichtbar |
| iPad | schmale Seitenspalte neben der Liste | großes Fenster: links Inhalt und Chat, **rechts Felder** |
| Bleibt nativ | | QuickLook für Anhänge, Fotos sichern, Teilen-Blatt, Push öffnet Karte, Frage oder Review |

## 5 · Plätze und Einstellungen

> **Plätze** fehlt in der App ganz. Rechts steht, was sie stattdessen unter „Agenten & Runner“ zeigt. **Einstellungen** sind in der App eine lange Seite.

![PWA · iPhone](bilder/seats-iphone-pwa.jpg)
![App heute · iPhone](bilder/seats-iphone-app.jpg)
![PWA · iPad](bilder/seats-ipad-pwa.jpg)
![App heute · iPad](bilder/seats-ipad-app.jpg)

![PWA · iPhone](bilder/settings-iphone-pwa.jpg)
![App heute · iPhone](bilder/settings-iphone-app.jpg)
![PWA · iPad](bilder/settings-ipad-pwa.jpg)
![App heute · iPad](bilder/settings-ipad-app.jpg)

**Hier prüfen:** Oben Plätze, unten Einstellungen. **Plätze neu:** unter Für dich → Weitere Ansichten, mit denselben vier Zählern (arbeitet, wartet berechtigt, hängt, frei), Claude- und Codex-Plätzen, Sofort-Platz, Warteschlange, Aufträgen ans Brain. **Einstellungen:** durchsuchbare Liste mit denselben Gruppen in derselben Reihenfolge (Profil, Sicherheit, Darstellung, Benachrichtigungen & E-Mail, Berechtigungen, Verbundene Apps & Agenten, Daten, Verwaltung); iPad zweispaltig. Abweichung: Passkey, Mitteilungen und Siri nutzen die iOS-Dialoge; Seiten, die es nur im Web gibt, öffnen die PWA mit einem Hinweis.

## 6 · Negativliste, Schritte, offene Karten

### Nicht wieder (Linos Kritik)

| Wann | Wortlaut oder Befund | Regel für den Umbau |
|---|---|---|
| 12.11. | „Auf dem iPhone nutze ich gerade lieber die PWA statt App.“ „zu unaufgeräumt … keine Ahnung, wo ich was finde … von Todoist kopiert“ | ein Ding an einem Ort, Gliederung der PWA |
| 29.11. | „Es darf nicht sein dass ich auf dem Handy die PWA nutzen will weil die Swift App mist ist.“ | iPhone ist der Maßstab je Schritt |
| 29.11. | TestFlight-Meldung: Bilder im Anhang nicht zu vergrößern (behoben, 54B1B960) | QuickLook, Zoom, Sichern bleiben |
| 1.12. | „Die braucht überhaupt erstmal eine anständige Oberfläche.“ | keine neuen Funktionen nebenher |
| Zielkonzept | „Struktur sieht gut aus. Nur bitte nicht das aussehen übernehmen, das ist halt das AI Slop.“ | Aufbau übernehmen, Optik bleibt iOS |
| 3.12. | Offene Reviews und Fragen kennzeichnen, „stärker wenn es was blockierendes ist“ | Marken wie PWA an Reiter, Leiste, Projekt |
| 5.12. | „Die Todolino iOS-App nervt. Am besten wird sie im Aufbau so wie die PWA.“ | dieses Konzept |
| Abnahmen | Anruftexte versprachen Dinge, die nicht gingen; Kontrast zu schwach; Zähler ohne Zeichen | nur sagen, was geht; hell und dunkel mit 4,5 : 1 |

### Umbau: je Schritt ein TestFlight-Build

| Schritt | Inhalt | Abnahme am Gerät |
|---|---|---|
| 1 Gerüst | 4 Reiter, Seitenleiste, „+“ und Avatar oben, Wörter, Aufgaben mit Liste/Kalender; alle bisherigen Ziele und Push-Ziele erreichbar | jedes Ziel in höchstens 2 Tipps |
| 2 Für dich | Braucht dich, Für mich/Alle, eigene Antwort, Jetzt-Zeile und Kacheln, Überblick | Frage und Review ohne Umweg erledigen |
| 3 Karte und Chat | Kopf, Felder, Übersicht/Verlauf, Meldung, Chat; iPad-Fenster | Chat finden und mit Anhang schreiben |
| 4 Projekte und Board | Kopf, Reiter, Liste, Wörter, Baum | Projekt am iPhone wie in der PWA bedienen |
| 5 Plätze | neue Ansicht inkl. Sofort-Platz | gleiche Zahlen wie PWA |
| 6 Einstellungen | gleiche Gruppen, Suche, iPad zweispaltig | Eintrag an derselben Stelle finden |

### Offene Apple-Karten

| Karte | Thema | Einordnung |
|---|---|---|
| 65124E26 (aus 330C57F8) | Zeitanzeige wie PWA | läuft; vor Schritt 1 mergen |
| 652BCAD4 | Marken für Fragen und Reviews | Code auf main, TestFlight offen: mit Schritt 1 |
| 752EA185 | „Freigeben für“ | Schritt 2 |
| 03BA5012 · 1786DB8B | Bedienkonzept · Glow-up „besser als die PWA“ | durch dieses Konzept ersetzt; die PWA-Struktur aus 03BA5012 gilt jetzt auch für die App |
| 28832496 · 9B691C3A | Push-Gerätetest | beim Build aus Schritt 1 mitprüfen |
| E9300901 · 5541A382 · 8D1C2B07 | Zuständigkeit, Weitergeben | Gerätetest mit Schritt 2 |
| A8BCD1F3 · 54B1B960 | Tab-Wechsel, Bild-Zoom | Gerätetest mit Schritt 1 bzw. 3 |
| 98722EC1 | PDF-Vorschau | iOS bleibt bei QuickLook, kein App-Umbau |
| 20B90D05 · 48BD0E19 (mit 18C85554, 046BF783, E0D21E27) | Telefonie | außen vor; Einstieg bleibt unter Brain |

Liste aus Repo und Notizen des Orchestrators; das Board war in dieser Sitzung nicht lesbar, Karten-Chats sind deshalb nicht ausgewertet. Die Zeitleiste kommt als 5. Reiter erst, wenn die PWA sie hat. Widgets gibt es noch keine; sie sind nicht Teil dieses Umbaus. **Offen für Lino:** Akzentfarbe aus deinem Konto (PWA-Standard Blau) oder weiter App-Rot? Empfehlung: Konto-Farbe.
