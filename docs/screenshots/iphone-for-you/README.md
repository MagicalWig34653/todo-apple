# „Für dich“ am iPhone wie die Web-App (59C7CAC4, Teil 1)

Vorlage: `todo` origin/main `a1181bbd`. Ganze Seite, Web-App (Handy-Ansicht, 402 pt) oben, iPhone-App (iPhone 18 Pro, 402 pt) unten, aus **demselben Datenstand** (erfundene Testdaten, ein Lauf).

- Ganzes Team: [hell](pwa-vs-app-ganz-team-hell.png) · [dunkel](pwa-vs-app-ganz-team-dunkel.png)
- Nur an mich: [hell](pwa-vs-app-ganz-mich-hell.png) · [dunkel](pwa-vs-app-ganz-mich-dunkel.png)

- Leer, lädt, Fehler: [Zustände](app-zustaende.png) – das Fehlerbild ist **veraltet**: Seit 25.12. zeigt das iPhone nur noch die Karte mit dem Satz der Web-App („Etwas ist schiefgelaufen. …“ bzw. „Der Server ist nicht erreichbar.“) und kein Hinweisfenster; neues Bild folgt aus der GitHub-Prüfung (nur die Seiteninhalte sind dafür leer bzw. gestört; die Zahl am Reiter stammt weiter aus den Testdaten)
- Größte Bedienungshilfen-Schrift: [sechs Ausschnitte](app-grosse-schrift.png)

Das Build-Bild unter „Neuigkeiten“ ist in den Testdaten ein winziger Farbpunkt. Die Web-App zieht ihn zur Farbfläche auf, die App zeigt dafür seit jeher ein Bildzeichen; echte Bilder erscheinen in beiden.

## Abweichungen (von Lino noch nicht freigegeben, außer der ersten)

1. Untere Leiste samt Sprechtaste ist Apples (von Lino so gewollt). Sie klappt beim Scrollen ein; der Bereich darunter ist deckend.
2. Kein Reiter „Übersicht“ (Teil 2).
3. Datum „31. Dez. 2026, 18:39“ statt „31.12.2026, 18:39“.
4. Symbole aus SF Symbols statt aus der Web-App (Assistent-Stern, Plus, Senden, etwas anderer Strich).
5. Oben die iOS-Statuszeile; der Kopf beginnt darunter.
6. „Weitere Ansichten“: Jetzt, Überblick, Aktivität, Brain. Die Web-App zeigt Jetzt, Aktivität, Pipeline, Kosteneffizienz.
7. Eigene Karte abhaken: zusätzlich lange drücken, ohne sichtbaren Hinweis (die Web-App hat auf der Karte nichts zum Abhaken).
8. Die Sprechtaste-Leiste zeigt ihren App-Text („Noch nicht eingerichtet …“) statt der Tagesstriche.
9. Dateien einer eigenen Abnahme stehen als Bild auf der Karte; Antippen öffnet die Karte (Web-App: Betrachter, ab drei Dateien Kacheln).
10. „Neue Nachrichten an dich“: Lange Kartentitel („Chat sichtbar machen“) brechen in der App um, weil der Öffnen-Knopf seine volle Breite behält.
11. Bei größter Schrift ist der Hinweistext im Antwortfeld gekürzt („Oder eigen…“).

Noch nicht als Bild belegt: eigene Rückfrage, Abnahme, Karte, Plan und Zugriffsanfrage unter „Nur an mich“ sowie der zweite Löschschritt. Testdaten (`TODO_LIVE_SEED_MINE`) und Test (`testOwnEntriesAndTheSecondDeleteStep`) stehen, die Bilder entstehen in der GitHub-Prüfung.

## Inventar iPhone „Für dich“: vorher → nachher

| Funktion | Vorher | Nachher |
|---|---|---|
| Lage-Zeile (Systemstatus) | oben | oben |
| Wartende Deploys | Abschnitt | Abschnitt |
| Lösch- und Assistent-Bestätigungen, Rollenanfragen | Abschnitte | unter „Braucht dich“ |
| Eigene Rückfragen, Abnahmen, Karten, Zuständigkeit ändern | „Für mich“ | „Nur an mich“ |
| Alles im Team (Rückfrage, Review, blockiert, fällig, wartender Plan) | „Braucht dich“ | „Ganzes Team“ |
| Eigene Antwort auf eine Frage mit Auswahl | nur auf der Karte | Feld auf der Seite |
| Zugriffsanfrage einer Verbindung | fehlte | unter „Braucht dich“ (wie Web-App) |
| Zahl am Reiter „Aufgaben“ | ja | nein (wie Web-App); die Tagesanzeige über der Leiste zählt weiter |
| Neue Nachrichten | Abschnitt | Abschnitt |
| Neuigkeiten mit Bildern, Nachladen | Abschnitt | Abschnitt |
| Weitere Ansichten (Jetzt, Überblick, Aktivität, Brain) | unten, mit Sprungzeile oben | über „Neuigkeiten“ |
| Überblick-Block | auf der Seite | „Weitere Ansichten“ > Überblick |
| „Heute“ | auf der Seite | Reiter Aufgaben > Heute |
| Sprechen über eine Frage | Knopf an der Karte | Knopf an der Karte |
| Assistent, neue Aufgabe, Konto | Navigationsleiste | Kopf der Seite |
