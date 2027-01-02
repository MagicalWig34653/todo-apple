# iPhone: Chat, Deploy, Einstellungen neben der Handy-Web-App (FC0F92F0)

Je Bild links die Web-App, rechts die App. Nur erfundene Testdaten.
Große Schrift: App mit `accessibility-large`, Web-App mit 135 % Grundschrift (nicht dieselbe Stufe).

Bekannte Abweichungen (Stand 30.12.2026):

- Leiste unten: Apples Leiste (Vorgabe). Projektkopf und Projektreiter (Aufgaben/Chat/Deploy) gehören zu einem anderen Paket.
- Deploy-Konflikt: „Hochladen“ geht über die bestehende Rückfrage der App vor dem Überschreiben.
- Deploy: Die zwei Hinweistexte unter dem Zählfeld (Holen, fehlende Prüfadresse) und die Zeile „Gesperrt …“ an der wartenden Freigabe fehlen in der App. „übersprungen“ zählt in der Web-App eine Datei mehr.
- Einstellungen: Die Unterseiten sind weiter die Listen der App, nicht die Karten der Web-App. „Hilfe“ hat einen anderen Untertitel.
- „Server“, „Zustellung“ und weitere Web-Abschnitte öffnen die Web-App im Browser.

Nachtrag 02.01.2027 (f-0165f088):

- `ipad-unveraendert-chat.png`, `ipad-unveraendert-deploy.png`: iPad mit `main` neben iPad mit diesem Stand (`testPadPictures`). Die iPad-Einstellungen sind nicht abgebildet, der Test erreicht dort den Menüeintrag nicht.
- `iphone-deploy-nur-lesen.png`: ohne Schreibrecht (`testDeployReadOnly`, Seed `READONLY`).
- `iphone-verlauf-grosse-schrift.png`: Verlauf bei großer Schrift.

Entstanden mit `PhonePagesUITests` (`TODO_DEPLOY_UI_CLASS=PhonePagesUITests scripts/deploy-ui-e2e.sh`).
