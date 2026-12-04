# Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 04.12.2026 | Die OpenAI-Stimme kommt vom Todolino-Server; der Runner hat keinen OpenAI-Schlüssel und keinen Kostendeckel mehr (`voice-setup --cloud-tts`, `voice-usage.json` entfernt). | Lino, Frage 7C8589C6: „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen.“ |
| 04.12.2026 | Jeder Fehler beim Holen der Serverstimme führt zur lokalen Stimme, nie zum Fehlschlag des Auftrags. | Die Antwort soll auch bei erreichter Grenze, falschem Schlüssel, Ausfall von OpenAI oder älterem Server ankommen. |
