# Überblick filtern – Verhalten für PWA und App (Karte 5483B935)

## Bestand (geprüft 07.12.2026, überholt: seit 19.12. kennt `/v1/filters` auch `assignee`, `milestoneID`, `due`)

- Server: `GET/POST/PATCH/DELETE /v1/filters` und `/v1/filters/{id}/results`, MCP `list_filters`, `run_filter`. Kriterien nur
  `q`, `projectID`, `labelID`, `status` (contracts/discovery.yaml). Keine Zuständigkeit, kein Meilenstein, keine Frist.
- PWA: gespeicherte Filter nur in der Suche; der Überblick hat keinen Filter.
- App vorher: keine gespeicherten Filter, kein Filter im Überblick.

## Verhalten

- Ort: Projekt-Tab **Überblick**, Abschnitt "Überblick" (Kanban und Liste). Nicht in Updates, Fragen und der Konto-Steuerzentrale.
- Leiste: Suchfeld, darunter je ein Auswahlmenü **Zuständig, Status, Label, Meilenstein, Frist, Gespeichert**. Je Menü eine Wahl
  ("Alle" = aus), alle Wahlen gelten zusammen (UND). Bei aktivem Filter: "n Treffer" und **Alle zurücksetzen**.
- Zuständig: **Mir** (`assigneeID` = ich), **Niemandem** (keine Person und kein Agent), je **Person** (zuweisbare Personen und
  auf Karten genannte), je **Agent** (`agent.claimedLabel` der Karte).
- Status: Status der Karte (Offen, In Arbeit, In Review, Erledigt).
- Label: nur Labels, die an den geladenen Karten vorkommen. Meilenstein: `GET /v1/planning/milestones?projectID=`.
- Frist (`nextDue` der Karte): Überfällig (vor jetzt), Heute fällig, Nächste 7 Tage (ab heute 0 Uhr), Ohne Frist.
- Text: ein wörtlicher Teilstring in Titel, Beschreibung oder Projektname, ohne Groß/Klein und Akzente.
- Gefiltert wird nur Geladenes: ein Filterwechsel lädt nichts. Der Überblick eines Projekts fragt dafür `laneLimit=200`
  bzw. `limit=200` an (Servermaximum); ist mehr da, steht ein Hinweis unter der Leiste.
- Kanban mit Filter zeigt nur Spalten mit Treffern; die Zähler zählen Treffer.
- Leer: "Keine Karte passt" mit Erklärung und **Alle zurücksetzen**. Laden der Karten: vorhandenes Gerüst.
- Filterzubehör vom Server (Meilensteine, gespeicherte Filter, Personen) lädt oder scheitert: Es gilt eine Regel.
  Sein Menü sagt "… werden geladen" bzw. "… konnten nicht geladen werden", bei einem Fehler mit **Erneut versuchen**
  (gespeicherte Filter und Personen im Menü selbst). Eine leere Liste ("Noch keine gespeicherten Filter") heißt nur: erfolgreich
  geladen und leer. Eine schon geladene Liste bleibt stehen, wenn ein späteres Nachladen scheitert. Die Karten bleiben stehen,
  solange der Filter die fehlenden Daten nicht braucht. Braucht er sie, also ist ein Meilenstein gewählt, dessen Daten
  fehlen, lässt sich keine Karte zuordnen: statt Karten oder "Keine Karte passt" steht "Meilensteine werden geladen" bzw.
  "Meilensteine konnten nicht geladen werden" mit **Erneut versuchen**; so lange gibt es keine Trefferzahl.
- Personen: Auf Karten genannte stehen sofort im Menü. Wer nicht zuweisen darf (Rolle unter "Bearbeiten"), bekommt keine
  Liste vom Server und auch keine Lade- oder Fehlerzeile. Labels und Agenten kommen aus den geladenen Daten, nichts lädt nach.
- Handy (kompakte Breite): Suchfeld und Knopf **Filter** mit der Zahl gesetzter Menüs (Zuständig, Status, Label, Meilenstein, Frist; Text zählt nicht); die Menüs stehen erst nach dem Aufklappen da (umgebrochen, nichts abgeschnitten); Trefferzahl, „Alle zurücksetzen“ und „Gespeichert“ bleiben sichtbar.
- Nennt der Filter ein Label oder einen Meilenstein, den es nicht mehr gibt, steht „… gibt es nicht mehr.“ mit „Filter entfernen“ (wie in der PWA). iPad und Mac zeigen die Menüs immer.
- Wenig Platz (Tastatur offen, kleiner Bildschirm): der Zustand steht ohne Symbol und ohne zweiten Zurücksetzen-Knopf, damit
  nichts verdeckt ist. **Alle zurücksetzen** in der Leiste schließt die Tastatur.
- Der Filter gilt je Projekt, solange die App läuft (PWA: je Browsersitzung); Abmelden verwirft ihn.

## Gespeicherte Filter

- Es sind die Filter des Kontos auf dem Server (dieselben wie in der PWA-Suche). Das Menü zeigt die dieses Projekts und die ohne
  Projekt. Wählen ersetzt den ganzen Filter. Speichern legt alles ab (`q`, `projectID`, `labelID`, `status`, `assignee`, `milestoneID`, `due`, gleiche Werte wie die PWA); Löschen über das Untermenü.
  Wird gespeichert, bevor die Liste da ist, lädt die App die Liste neu.
- Zuständigkeit, Meilenstein und Frist kann der Server noch nicht speichern; der Speichern-Dialog sagt das. Ist nur so etwas
  gewählt, ist Speichern aus. Nachziehen: Server-Karte (unten), danach App und PWA ergänzen.

## Offen / Karten

- **Server:** `DiscoveryCriteria` um `assignee` (me | none | Konto-ID | Agentenname), `milestoneID`, `due`
  (overdue | today | week | none) erweitern (REST, Vertrag, MCP `run_filter`). Heute werden unbekannte Schlüssel still verworfen.
- **PWA:** dieses Verhalten im Überblick (`CommandCenter.svelte`, Projekt-Umfang) bauen.

## Gemessen

- 5000 Karten: Filtern 2 ms (`OverviewFilterTests.testLargeProjectFiltersFast`).
- Echtes Backend, Projekt mit 160 Karten: bei allen Filterwechseln kein `GET /v1/command-center`
  (`OverviewFilterUITests`, Protokoll des Loopback-Proxys).
