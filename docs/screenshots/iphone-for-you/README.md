# „Für dich“ am iPhone wie die Web-App (59C7CAC4, Teil 1)

Vorlage: Web-App `todo` origin/main `2ac9e797c` (Stand 26.12.). Die Bilder in diesem Ordner sind noch der Stand `a1181bbd` vom 24.12.; die aktuellen Vergleichsbilder hängen an Karte `59C7CAC4`. Die GitHub-Prüfung (`ios-ui.yml`) baut den Server weiter aus `a1181bbd`.

- Ganzes Team: [hell](pwa-vs-app-ganz-team-hell.png) · [dunkel](pwa-vs-app-ganz-team-dunkel.png)
- Nur an mich: [hell](pwa-vs-app-ganz-mich-hell.png) · [dunkel](pwa-vs-app-ganz-mich-dunkel.png)

- Leer, lädt, Fehler: [Zustände](app-zustaende.png) – das Fehlerbild ist **veraltet**: Seit 25.12. zeigt das iPhone nur noch die Karte mit dem Satz der Web-App („Etwas ist schiefgelaufen. …“ bzw. „Der Server ist nicht erreichbar.“) und kein Hinweisfenster; neues Bild folgt aus der GitHub-Prüfung (nur die Seiteninhalte sind dafür leer bzw. gestört; die Zahl am Reiter stammt weiter aus den Testdaten)
- Größte Bedienungshilfen-Schrift: [sechs Ausschnitte](app-grosse-schrift.png)

Das Build-Bild unter „Neuigkeiten“ ist in den Testdaten ein winziger Farbpunkt. Die Web-App zieht ihn zur Farbfläche auf, die App zeigt dafür seit jeher ein Bildzeichen; echte Bilder erscheinen in beiden.

## Abweichungen (von Lino noch nicht freigegeben, außer der ersten)

1. Untere Leiste samt Sprechtaste ist Apples (von Lino so gewollt). Sie klappt beim Scrollen ein; der Bereich darunter ist deckend.
2. Kein Reiter „Übersicht“ und keine „Zeitleiste“ (Teil 2).
3. **Seitenanfang:** Die App zeigt oben Logo, Punktfeld und die Tasten Assistent, neue Aufgabe, Konto. Die Web-App hat oben seit 23.12. nichts mehr; die drei Tasten stehen dort unten neben „Heute“. Entschieden (Brain, 27.12.): bleibt in Build 109, Angleichen ist Folgepunkt.
4. Datum „31. Dez. 2026, 18:39“ statt „31.12.2026, 18:39“.
5. Symbole aus SF Symbols statt aus der Web-App.
6. Oben die iOS-Statuszeile.
7. „Weitere Ansichten“: Jetzt, Überblick, Aktivität, Brain. Die Web-App zeigt Jetzt, Aktivität, Pipeline, Kosteneffizienz.
8. Eigene Karte abhaken: zusätzlich lange drücken, ohne sichtbaren Hinweis.
9. Die Sprechtaste-Leiste zeigt ihren App-Text („Noch nicht eingerichtet …“) statt der Tagesstriche.
10. Dateien einer eigenen Abnahme: immer groß untereinander (Web-App: ab drei Dateien Kacheln); „Ansehen“ öffnet den Betrachter der App, „Herunterladen“ die Dateiablage.
11. „Neue Nachrichten an dich“: Lange Kartentitel brechen in der App um.
12. Bei größter Schrift sind der Hinweis in der Sprechtaste-Leiste und im Antwortfeld gekürzt; sehr lange Wörter brechen ohne Trennstrich.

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
