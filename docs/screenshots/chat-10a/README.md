# Chat 10a: Bilder (Karte 9D7426AB)

Hier prüfen: Reiter „Chat“ im Projekt „Todolino“, hell und dunkel, gegen einen echten lokalen Server (Seed `TODO_LIVE_SEED_CHAT`).

- `chat-iphone-*`, `chat-ipad-*`: UI-Test `ChatTabUITests` (1 Liste mit „2 neu“ und „1 Rückfrage offen“, 2 Gespräch an der Karte mit offener Rückfrage, 3 Tippen von `#Akz` bietet Karten an, 4 gesendete Nachricht mit Chip).
- `chat-mac-*`: Mac-Fenster (`scripts/mac-window-e2e.sh` mit `E2E_SEED_CHAT=1 TODO_DEBUG_PROJECT_TAB=chat TODO_DEBUG_WINDOW_ONLY=chat`): Liste und Gespräch nebeneinander, „2 neu“ am Reiter und an der Projektzeile der Seitenleiste.
