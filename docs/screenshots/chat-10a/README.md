# Chat 10a: Bilder (Karte 9D7426AB)

Hier prüfen: Reiter „Chat“ im Projekt „Todolino“, hell und dunkel. Namen wie „Bob 9fb6ac“ und „Alice 2fa3d6“ sind Testkonten des lokalen Testservers (Zufallsendung), keine echten Personen.

- `chat-iphone-*`, `chat-ipad-*`: UI-Test `ChatTabUITests` gegen einen echten lokalen Server (1 Liste mit „2 neu“ und „1 Rückfrage offen“, 2 Gespräch an der Karte, 3 Tippen von `#Akz` bietet Karten an, 4 gesendete Nachricht mit Chip und „Gesendet HH:MM“, 5 Tipp auf den Chip öffnet die Karte). iPhone: Das Gespräch füllt den Bildschirm.
- `chat-zustand-*`: `ChatStatesMacTests`, die echte Ansicht (leer, laden, Ladefehler, keine Verbindung, nicht gesendet, Rolle Lesen/Kommentieren, Rückfrage ohne Knopf bei Lesen, Mac-Kartengespräch).
- `chat-mac-*`: Mac-Fenster (`scripts/mac-window-e2e.sh` mit `E2E_SEED_CHAT=1 TODO_DEBUG_PROJECT_TAB=chat TODO_DEBUG_WINDOW_ONLY=chat`).
