# iPhone: Chat, Deploy, Einstellungen neben der Handy-Web-App (FC0F92F0)

Je Bild links die Web-App, rechts die App. Nur erfundene Testdaten.
Große Schrift: App mit `accessibility-large`, Web-App mit 135 % Grundschrift (nicht dieselbe Stufe).

Bekannte Abweichungen (Stand 30.12.2026):

- Leiste unten: Apples Leiste (Vorgabe). Projektkopf und Projektreiter (Aufgaben/Chat/Deploy) gehören zu einem anderen Paket.
- Deploy-Konflikt: „Hochladen“ geht über die bestehende Rückfrage der App vor dem Überschreiben.
- „Server“, „Zustellung“ und weitere Web-Abschnitte öffnen die Web-App im Browser.

Entstanden mit `PhonePagesUITests` (`TODO_DEPLOY_UI_CLASS=PhonePagesUITests scripts/deploy-ui-e2e.sh`).
