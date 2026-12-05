# Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 04.12.2026 | Die OpenAI-Stimme kommt vom Todolino-Server; der Runner hat keinen OpenAI-Schlüssel und keinen Kostendeckel mehr (`voice-setup --cloud-tts`, `voice-usage.json` entfernt). | Lino, Frage 7C8589C6: „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen.“ |
| 04.12.2026 | Jeder Fehler beim Holen der Serverstimme führt zur lokalen Stimme, nie zum Fehlschlag des Auftrags. | Die Antwort soll auch bei erreichter Grenze, falschem Schlüssel, Ausfall von OpenAI oder älterem Server ankommen. |
| 4.12.2026 | Anrufe (Telefon T3, Karte 20B90D05): Die Zustände der CallKit-Anrufe stehen als reine Zustandsmaschine in TodoCore (`CallKitLedger` in `TodoCore/Calls.swift`); die App (`App/Shared/CallCoordinator.swift`) setzt nur PushKit und CallKit darum. | Die Zustände sind ohne CallKit testbar; die Hülle bleibt dünn. |
| 4.12.2026 | Das PushKit-Token läuft über denselben `PushRegistrationState` wie das Alert-Token, nur an `/v1/push/voip-devices`, und braucht keine Mitteilungs-Erlaubnis. | Keine zweite Registrierungslogik; VoIP-Pushes brauchen keine Erlaubnis. |
| 4.12.2026 | Jeder VoIP-Push wird an CallKit gemeldet, auch ein unbrauchbarer oder ein zweiter während eines Anrufs; diese enden sofort als „fehlgeschlagen“. Ein Anruf, den niemand annimmt, endet nach 45 s (wie der Server) als `unanswered` und meldet `missed`. | PushKit beendet die App sonst. CallKit klingelt ohne eigene Grenze. |
| 4.12.2026 | Rückruf aus der Anrufliste der Telefon-App: festes Handle `todolino` (generic); `INStartCallIntent` startet einen ausgehenden CallKit-Anruf und darin das Gespräch ohne `callID`. | Lino 3.12. (Nachtrag 3 in 3906D275): Anrufliste und Rückruf. |
| 4.12.2026 | Naht zum T2-U-Gespräch (48BD0E19, Branch k8/t2u-app-fragen noch nicht auf main): Protokoll `CallConversationStarting`. Solange keins gesetzt ist, endet „Annehmen“ als fehlgeschlagen und die App öffnet den Brain-Verlauf. | Auftrag: nur gegen main bauen und den Anschluss als benannte Naht lassen. |
