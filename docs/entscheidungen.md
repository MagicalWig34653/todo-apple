# Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 04.12.2026 | Die OpenAI-Stimme kommt vom Todolino-Server; der Runner hat keinen OpenAI-Schlüssel und keinen Kostendeckel mehr (`voice-setup --cloud-tts`, `voice-usage.json` entfernt). | Lino, Frage 7C8589C6: „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen.“ |
| 04.12.2026 | Jeder Fehler beim Holen der Serverstimme führt zur lokalen Stimme, nie zum Fehlschlag des Auftrags. | Die Antwort soll auch bei erreichter Grenze, falschem Schlüssel, Ausfall von OpenAI oder älterem Server ankommen. |
| 04.12.2026 | Die Markierung offener Fragen und Reviews in der App nutzt `summary.concerningByProject` des Servers (command-center 1.13.0) und die Regeln der PWA (rot nur für blockierende, Rest dezent mit Art-Symbol, zugeklappte Eltern zählen Unterprojekte mit, Deckel „9+“/„99+“). Die App zählt nicht selbst. | Karte 652BCAD4; eine Zählweise für PWA und App, sonst weichen die Zahlen ab. |
