## 1 · Zielbild: Aufbau der PWA in iOS-Optik {h=165}

> Entwurf, noch nichts gebaut (Karte 1B8D2CE0). Reiter, Wörter, Reihenfolge und Knöpfe wie in der PWA; Schrift, Leisten, Blätter und Wischen wie in iOS. Farbe hier: Konto-Akzent (Blau). Das iPhone zeigt den ersten Bildschirm: „Weitere Ansichten“ beginnt unten mit Überblick und Aktivität; Brain, Plätze und Kosteneffizienz erst nach Scrollen. Symbole sind Platzhalter, gebaut wird mit SF Symbols.

![Ziel iPhone · hell](bilder/ziel-iphone-hell.jpg)
![Ziel iPhone · dunkel](bilder/ziel-iphone-dunkel.jpg)
![Ziel iPad · hell](bilder/ziel-ipad-hell.jpg)
![Ziel iPad · dunkel](bilder/ziel-ipad-dunkel.jpg)

+++open

### Gerüst: was sich ändert

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Reiter iPhone | 5: Für dich, Jetzt, Projekte, Planen, Suche | 4: **Für dich, Aufgaben, Projekte, Suche** |
| Oben rechts | Avatar links, „+“ schwebt unten | **„+“ und Avatar oben rechts**, kein schwebender Knopf |
| Seitenleiste iPad | 10 Einträge plus Projekte, Konto oben | **Aufgabe erstellen**, die 4 Bereiche, Meine Projekte, **Konto unten** |
| Aufgaben | „Planen“: Heute, Anstehend, Eingang; Kalender als Symbol | **„Aufgaben“**: Liste oder Kalender; Heute, Anstehend, Als Nächstes, Eingang |

|||

### Das entscheidest du (alles auf einen Blick)

| Frage | Empfehlung |
|---|---|
| 1. Gliederung unten und links genau wie PWA (dieses Zielbild)? | ja |
| 2. „Jetzt“ nur noch als Zeile in „Für dich“, kein eigener Reiter (S. 2)? | ja |
| 3. Akzentfarbe aus deinem Konto statt App-Rot? | Konto-Farbe |
| 4. „Weitere Ansichten“ wie PWA am Ende von „Für dich“ (Plätze am iPhone erst nach Scrollen)? | wie PWA |
| 5. Mac mit umbauen? Er nutzt denselben Code (App/Shared) und damit dieselbe Seitenleiste. | ja, je Schritt mitprüfen |

**Geltungsbereich:** iPhone, iPad und Mac. Die Watch-App (eigener Code) bleibt unverändert.

+++close

## 2 · Für dich und Jetzt {h=100}

> Oben „Für dich“ (Mitte ausgeschnitten, gestrichelte Linie), unten „Jetzt“. „Jetzt“ ist in der PWA kein Reiter, sondern eine Zeile oben in „Für dich“.

![PWA · iPhone](bilder/foryou-iphone-pwa.jpg#0-0.52,0.91-1)
![App heute · iPhone](bilder/foryou-iphone-app.jpg#0-0.52,0.91-1)
![PWA · iPad](bilder/foryou-ipad-pwa.jpg#0-0.52,0.91-1)
![App heute · iPad](bilder/foryou-ipad-app.jpg#0-0.52,0.91-1)

![PWA · iPhone](bilder/now-iphone-pwa.jpg#0-0.6)
![App heute · iPhone](bilder/now-iphone-app.jpg#0-0.6)
![PWA · iPad](bilder/now-ipad-pwa.jpg#0-0.6)
![App heute · iPad](bilder/now-ipad-app.jpg#0-0.6)

**Hier prüfen:** Reicht „Jetzt“ als Zeile in „Für dich“ statt eines eigenen Reiters?

+++open

### Für dich

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Für mich | eigener Abschnitt, darunter Agenten-Kacheln und „Heute“ | Umschalter **Für mich / Alle** an „Braucht dich“; die Agenten-Kacheln und „Heute“ entfallen |
| Braucht dich | Frage nur mit Knöpfen | Rückfrage, Review, Fällig; **eigene Antwort schreiben**; „Erledigt“ an Fälligem |
| Weitere Ansichten | verteilt auf Reiter, Seitenleiste, Avatar-Menü | unten in Für dich: **Überblick, Aktivität, Brain, Plätze, Kosteneffizienz** |

|||

### Jetzt

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Einstieg | eigener Reiter und Seitenleisten-Eintrag | Zeile **Jetzt** oben in „Für dich“ |
| Kopf | nur Überschrift und Stand | 4 **Jetzt-Zähler**: Wartet auf dich, Läuft gerade, Zuletzt fertig, Ohne Lebenszeichen; „Live“ mit Stand |
| Reihenfolge | Läuft gerade, Wartet auf dich, Projekte | Zähler, Läuft gerade, Wartet auf dich, Projekte |
| Abweichung (SwiftUI) | | zusätzlich Herunterziehen zum Aktualisieren (iOS-Gewohnheit) |

+++close

## 3 · Überblick und Projekte {h=88}

> Oben Überblick (App heute: „Steuerzentrale“), unten ein Projekt. Jeweils der obere Teil des Bildschirms.

![PWA · iPhone](bilder/overview-iphone-pwa.jpg#0-0.6)
![App heute · iPhone](bilder/overview-iphone-app.jpg#0-0.6)
![PWA · iPad](bilder/overview-ipad-pwa.jpg#0-0.6)
![App heute · iPad](bilder/overview-ipad-app.jpg#0-0.6)

![PWA · iPhone](bilder/board-iphone-pwa.jpg#0-0.6)
![App heute · iPhone](bilder/board-iphone-app.jpg#0-0.6)
![PWA · iPad](bilder/board-ipad-pwa.jpg#0-0.6)
![App heute · iPad](bilder/board-ipad-app.jpg#0-0.6)

**Hier prüfen:** Überblick ohne die Technik-Texte der PWA (rechte Tabelle)? Im Projekt eine Liste mit Statusmarke statt Gruppen?

+++open

### Projekte und Board

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Projektliste | Unterprojekte zugeklappt, ohne „…“ | Baum wie PWA, je Zeile **„…“**, Marken und Aufgabenzahl |
| Kopf | Umschalter Liste / Board; Teilen, Kommentare, Deploy im „…“ | Oben: **Anzeige, Kommentare, „…“, „+“**; darunter **Teilen** und „Du: Eigentümer“ |
| Reiter | keine | **Aufgaben, Deploy** (Deploy nur, wenn es ein Ziel oder Recht gibt, wie in der PWA) |
| Liste | Gruppen Offen, In Arbeit, In Prüfung; Unterprojekt als Zeile | eine Liste, Status als **Marke an der Karte** (Standard „Gruppieren“ wie PWA) |
| Zeile | „P1“, „Heute 18:48“, Beschreibung mit Sternchen | **„Hoch / Mittel“**, „Fällig …“, Formatierung statt Sternchen |
| Board | Spalten zum Wischen | bleibt; Karten-Kurz-ID wie PWA |
| Abweichung (SwiftUI) | | Verschieben per Ziehen und Wischaktionen bleiben (nativ besser) |

|||

### Überblick: wie PWA, ohne ihre Schwächen

| PWA heute (Bild oben) | App nach dem Umbau |
|---|---|
| Name „Überblick“, Reiter Board, Offene Fragen, Reviews, Updates, Kanban / Liste | so übernehmen (heute „Steuerzentrale“ mit Überblick, Updates, Fragen) |
| „Wächter“, „Token im Schlüsselbund ablegen“ | **nicht**: „Noch keine Lage-Meldung“ mit Knopf „Einrichten“, eine Zeile |
| „Abgleich der Projekte“, „Nie abgeglichen“, Filter | **nicht** als Block: nur bei Bedarf eine Zeile „Board nicht aktuell“ |
| Zählerzeile mit „Features“, „Backlog“ | **nicht**: Zahlen stehen schon an den Reitern und Spalten |
| Reiter brechen am iPhone um | eine Zeile, iOS-Segmente mit kurzen Wörtern (Board, Fragen, Reviews, Updates) |
| Kanban-Spalte am iPhone abgeschnitten | am iPhone Liste als Standard, Kanban zum Wischen |

+++close

## 4 · Karte mit Chat und Plätze {h=91}

> Oben dieselbe Karte beim Öffnen (am iPad zum Chat), unten Plätze. **Plätze** fehlt in der App ganz; „App heute“ zeigt, was stattdessen unter „Agenten & Runner“ steht.

![PWA · iPhone](bilder/talk-iphone-pwa.jpg#0-0.6)
![App heute · iPhone](bilder/talk-iphone-app.jpg#0-0.6)
![PWA · iPad](bilder/talk-ipad-pwa.jpg#0.15-0.85)
![App heute · iPad](bilder/talk-ipad-app.jpg#0-0.7)

![PWA · iPhone](bilder/seats-iphone-pwa.jpg#0-0.6)
![App heute · iPhone](bilder/seats-iphone-app.jpg#0-0.6)
![PWA · iPad](bilder/seats-ipad-pwa.jpg#0-0.6)
![App heute · iPad](bilder/seats-ipad-app.jpg#0-0.6)

**Hier prüfen:** Felder oben kompakt (iPhone) bzw. rechts (iPad) und der Chat darunter, wie in der PWA? Den Chat zeigt das iPad-Bild; am iPhone liegt er unter den gezeigten Feldern.

+++open

### Karte mit Chat

| Stelle | App heute | Wird wie in der PWA |
|---|---|---|
| Kopfzeile | „Fertig“, Projekt-Menü, „…“ | Projekt, **vorige / nächste Karte, „…“, schließen** |
| Felder iPhone | 7 große Zeilen vor dem Inhalt | **Zuständig, Datum, Priorität**, Rest hinter „Weitere Felder“ |
| Reiter | keine; „Aktivität“ zum Aufklappen | **Übersicht, Verlauf** |
| Agentenstand | Kasten „Agent“; zeigte 0 %, die PWA 60 % für dieselbe Karte | **„Letzte Meldung“** mit demselben Prozentwert, „Alle im Verlauf“ |
| Chat | Eingabe ohne Anhang | **„Nachricht schreiben“ mit Büroklammer**, Nachrichten gut sichtbar |
| iPad | schmale Seitenspalte neben der Liste | großes Fenster: links Inhalt und Chat, **rechts Felder** |
| Bleibt nativ | | QuickLook für Anhänge, Fotos sichern, Teilen-Blatt, Push öffnet Karte, Frage oder Review |

|||

### Plätze (neu)

| Stelle | Wird wie in der PWA |
|---|---|
| Einstieg | Für dich → Weitere Ansichten → **Plätze** |
| Zähler | arbeitet, wartet berechtigt, hängt, frei |
| Listen | Claude- und Codex-Plätze, Sofort-Platz, Warteschlange, Aufträge ans Brain |
| Leer | „Noch kein Platz gemeldet“ mit Knopf „Agenten einrichten“ |

+++close

## 5 · Einstellungen und Zustände {h=92}

> Oben Einstellungen (App heute: eine lange Seite). Unten der Entwurf für die Zustände der neuen Struktur, gezeigt an „Braucht dich“.

![PWA · iPhone](bilder/settings-iphone-pwa.jpg#0-0.6)
![App heute · iPhone](bilder/settings-iphone-app.jpg#0-0.6)
![PWA · iPad](bilder/settings-ipad-pwa.jpg#0-0.6)
![App heute · iPad](bilder/settings-ipad-app.jpg#0-0.6)

![Leer · hell](bilder/zustand-leer-hell.jpg){42}
![Laden · hell](bilder/zustand-laden-hell.jpg){42}
![Fehler · hell](bilder/zustand-fehler-hell.jpg){42}
![Offline · hell](bilder/zustand-offline-hell.jpg){42}
![Ohne Rechte · hell](bilder/zustand-rechte-hell.jpg){42}

![Leer · dunkel](bilder/zustand-leer-dunkel.jpg){42}
![Laden · dunkel](bilder/zustand-laden-dunkel.jpg){42}
![Fehler · dunkel](bilder/zustand-fehler-dunkel.jpg){42}
![Offline · dunkel](bilder/zustand-offline-dunkel.jpg){42}
![Ohne Rechte · dunkel](bilder/zustand-rechte-dunkel.jpg){42}

**Hier prüfen:** Sagen die fünf Zustände klar, was los ist und was du tun kannst? **Einstellungen:** durchsuchbare Liste mit den Gruppen der PWA in derselben Reihenfolge (Profil, Sicherheit, Darstellung, Benachrichtigungen & E-Mail, Berechtigungen, Verbundene Apps & Agenten, Daten, Verwaltung), iPad zweispaltig. Passkey, Mitteilungen und Siri nutzen die iOS-Dialoge; reine Web-Seiten öffnen die PWA mit Hinweis.

**Zustände in jeder neuen Ansicht:** leer = was hier erscheint plus ein Knopf; Laden = Text und Platzhalter, Aufbau springt nicht; Fehler = was los ist plus „Neu laden“, Zähler nie als aktuell zeigen (652BCAD4); offline = letzter Stand mit Uhrzeit, Aktionen gesperrt; ohne Rechte = sagen warum, kein toter Knopf. Dynamische Schrift bis zur größten Stufe, VoiceOver und 4,5 : 1 hell und dunkel gehören zur Abnahme jedes Schritts.

## 6 · Negativliste, Schritte, offene Karten

### Nicht wieder (Linos Kritik)

| Wann | Wortlaut oder Befund | Regel für den Umbau |
|---|---|---|
| 2.11. | „Apple App nachziehen“ (Review 5379526E) | die App folgt der PWA; je Schritt nachziehen |
| 12.11. | dreimal „TestFlight hochladen, damit ich testen kann“ (Reviews 3D2A03B3, BBA50709, CCAEB3DF) | jeder Schritt endet mit einem TestFlight-Build |
| 12.11. | „Auf dem iPhone nutze ich gerade lieber die PWA statt App.“ „zu unaufgeräumt … keine Ahnung, wo ich was finde … von Todoist kopiert“ | ein Ding an einem Ort, Gliederung der PWA |
| 12.11. | Review-Notiz: Plus-Knopf verdeckt „Änderungen anfordern“ | kein schwebender Knopf; „+“ oben rechts |
| 12.11. | Review-Notiz: Lage-Zeile bricht auf 3 Zeilen um | Statuszeilen und Reiter einzeilig am iPhone |
| 25.11. | Review-Notiz: Jetzt-Seite „ansprechender designen“ | Jetzt-Zähler und Karten, Schritt 2 mit Bildern abnehmen |
| 29.11. | „Es darf nicht sein dass ich auf dem Handy die PWA nutzen will weil die Swift App mist ist.“; Swift-App und PWA zu unübersichtlich (03BA5012) | iPhone ist der Maßstab; PWA nicht blind kopieren (S. 3) |
| 29.11. | TestFlight-Meldung: Bilder im Anhang nicht zu vergrößern (behoben, 54B1B960) | QuickLook, Zoom, Sichern bleiben |
| 30.11. | „Die braucht überhaupt erstmal eine anständige Oberfläche.“ | keine neuen Funktionen nebenher |
| 1.12. | „Nur bitte nicht das aussehen übernehmen, das ist halt das AI Slop.“ | Aufbau übernehmen, Optik bleibt iOS (S. 1) |
| 3.12. | Offene Reviews und Fragen kennzeichnen, „stärker wenn es was blockierendes ist“ | Marken wie PWA an Reiter, Leiste, Projekt |
| 4.12. | „209 Anhänge sind bodenlos“, Belege direkt ans Review | wenige Belege, je mit „Hier prüfen“ |
| Review 07956C5D | „Jeder Benutzer soll auch akzentfarben anpassen können.“ | App folgt der Konto-Farbe (Frage 3) |
| 5.12. | „Die Todolino iOS-App nervt. Am besten wird sie im Aufbau so wie die PWA.“ | dieses Konzept |
| Abnahmen | Anruftexte versprachen Dinge, die nicht gingen; Kontrast zu schwach; Zähler ohne Zeichen | nur sagen, was geht; hell und dunkel mit 4,5 : 1 |

### Umbau: je Schritt ein TestFlight-Build

| Schritt | Inhalt | Abnahme am Gerät |
|---|---|---|
| 1 Gerüst | 4 Reiter, Seitenleiste, „+“ und Avatar oben, Wörter, Aufgaben mit Liste/Kalender; alle bisherigen Ziele und Push-Ziele erreichbar | jedes Ziel in höchstens 2 Tipps |
| 2 Für dich | Braucht dich, Für mich/Alle, eigene Antwort, Jetzt-Zeile und Jetzt-Zähler, Überblick | Frage und Review ohne Umweg erledigen |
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

Quellen: Repo, Notizen des Orchestrators, abgelehnte Reviews des Projekts und die Karten-Chats von 1B8D2CE0, 03BA5012, 652BCAD4, 65124E26, 330C57F8 und 54B1B960 (dort keine Kommentare von dir; gelesen in der Abnahme am 5.12.). Die Zeitleiste kommt als 5. Reiter erst, wenn die PWA sie hat. Widgets gibt es noch keine; sie sind nicht Teil dieses Umbaus.
