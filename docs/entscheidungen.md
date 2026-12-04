# Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 04.12.2026 | Die OpenAI-Stimme kommt vom Todolino-Server; der Runner hat keinen OpenAI-Schlüssel und keinen Kostendeckel mehr (`voice-setup --cloud-tts`, `voice-usage.json` entfernt). | Lino, Frage 7C8589C6: „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen.“ |
| 04.12.2026 | Jeder Fehler beim Holen der Serverstimme führt zur lokalen Stimme, nie zum Fehlschlag des Auftrags. | Die Antwort soll auch bei erreichter Grenze, falschem Schlüssel, Ausfall von OpenAI oder älterem Server ankommen. |
| 4.12.2026 | Gespräch (T2, Karte 48BD0E19): Reihenfolge, Zuordnen der Antwort, Wiederholen, Speichern nach dem Ja, Vermerk „per Telefon“ und #brain-Zusammenfassung macht nur der Server (`FRAGEN-PER-GESPRAECH.md` im Server-Repo). Die App zeigt und steuert (`TodoCore/PhoneCall.swift`), sie sortiert und deutet nichts. | Keine zweite Lösung für dasselbe. |
| 4.12.2026 | Gespräch hat eine eigene Einwilligung (OpenAI, Kosten), nicht die der Sprachnachrichten. Abweichung von Konzept 3.1. | Die vorhandene sagt „Audio geht an keine Cloud“; für ein Gespräch wäre das falsch. |
| 4.12.2026 | Erster Ausbau: Gespräch nur in der iOS-App; Plakette zeigt „OpenAI · Verbrauch“ ohne Antippen (Szene 07 „Weg und Verbrauch“ folgt mit dem Weg Mac). | Auftrag nennt iOS; kein Ziel hinter dem Antippen. |

- **5.12.2026, E2E-Smoke Telefon:** OpenAI-Stand-in als eigenständiges Python-Skript (nur Standardbibliothek) statt Swift-Server-Test, weil das Skript ohne Server-Quelltext läuft. Grund: Smoke muss vom Mac und vom Brain wiederholbar sein; Test bleibt in TodoCore, nur mit `TODO_E2E_SERVER`.
- **5.12.2026:** `smoke-telefon.sh` hält einen sparsam-Platz für den ganzen Lauf (Server laufen nicht leer, während der Test wartet).
