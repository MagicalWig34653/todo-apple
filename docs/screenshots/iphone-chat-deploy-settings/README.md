# iPhone: Chat, Deploy, Einstellungen neben der Handy-Web-App (FC0F92F0)

Je Bild links die Web-App, rechts die App: hell, dunkel, große Schrift. Nur erfundene Testdaten.
Große Schrift: App mit `accessibility-large`, Web-App mit 135 % Grundschrift (nicht dieselbe Stufe).

Bekannte Abweichungen:

- Deploy: Unter dem Ziel-Umschalter bleibt der bisherige Vergleich der App (Formular mit „Abgleichen“), nicht die Karten der Web-App.
- Deploy ohne Ziel: Die App zeigt die bisherige leere Liste statt der Web-Karte „Ziel einrichten“.
- Einstellungen: Die Web-Seiten „Server“ und „Zustellung“ gibt es in der App nicht.
- Leiste unten: Apples Leiste (Vorgabe). Projektkopf und Projektreiter gehören zu einem anderen Paket.

Entstanden mit `PhonePagesUITests` (`TODO_DEPLOY_UI_CLASS=PhonePagesUITests scripts/deploy-ui-e2e.sh`).
