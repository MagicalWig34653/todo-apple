# Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 04.12.2026 | Die OpenAI-Stimme kommt vom Todolino-Server; der Runner hat keinen OpenAI-Schlüssel und keinen Kostendeckel mehr (`voice-setup --cloud-tts`, `voice-usage.json` entfernt). | Lino, Frage 7C8589C6: „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen.“ |
| 04.12.2026 | Jeder Fehler beim Holen der Serverstimme führt zur lokalen Stimme, nie zum Fehlschlag des Auftrags. | Die Antwort soll auch bei erreichter Grenze, falschem Schlüssel, Ausfall von OpenAI oder älterem Server ankommen. |
| 4.12.2026 | Gespräch (T2, Karte 48BD0E19): Reihenfolge, Zuordnen der Antwort, Wiederholen, Speichern nach dem Ja, Vermerk „per Telefon“ und #brain-Zusammenfassung macht nur der Server (`FRAGEN-PER-GESPRAECH.md` im Server-Repo). Die App zeigt und steuert (`TodoCore/PhoneCall.swift`), sie sortiert und deutet nichts. | Keine zweite Lösung für dasselbe. |
| 4.12.2026 | Gespräch hat eine eigene Einwilligung (OpenAI, Kosten), nicht die der Sprachnachrichten. Abweichung von Konzept 3.1. | Die vorhandene sagt „Audio geht an keine Cloud“; für ein Gespräch wäre das falsch. |
| 4.12.2026 | Erster Ausbau: Gespräch nur in der iOS-App; Plakette zeigt „OpenAI · Verbrauch“ ohne Antippen (Szene 07 „Weg und Verbrauch“ folgt mit dem Weg Mac). | Auftrag nennt iOS; kein Ziel hinter dem Antippen. |

## 5.12.2026: Telefon T2, Fehler und Monatsgrenze in der App (Karte 48BD0E19)

- Kommt kein Gespräch zustande, erscheint der Grund als Blatt über #brain (Konzept Szene 06), nicht als Endbildschirm.
- Der Hinweis „Monatsgrenze erreicht“ nennt keine Person, weil der Server keine nennt. Er gilt bis zum Neustart der App oder bis zum nächsten Gespräch.
