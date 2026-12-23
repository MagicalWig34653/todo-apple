#set document(title: "Todolino: Aufgabe über „Teilen“ anlegen")
#set page(paper: "a4", flipped: true, margin: (x: 14mm, y: 12mm), numbering: "1 / 1")
#set text(font: ("Helvetica Neue", "Arial"), size: 10pt, lang: "de")
#set par(leading: 0.55em)
#show raw: set text(font: "Menlo", size: 8.5pt)
#show heading.where(level: 1): it => block(below: 8pt, text(17pt, it.body))
#show heading.where(level: 2): it => block(above: 10pt, below: 6pt, text(11.5pt, it.body))
#set table(stroke: 0.5pt + luma(200), inset: 5pt)

#let brand = rgb("#bd3529")
#let check(body) = block(above: 6pt, below: 6pt, text(10pt)[#text(brand, weight: "bold")[Hier prüfen:] #body])
#let shot(name, caption, height: 118mm) = align(center)[
  #image("mockups/png/" + name + ".png", height: height) \
  #text(9pt, weight: "medium", caption)
]
#let row(..items) = grid(columns: items.pos().len() * (1fr,), column-gutter: 6pt, ..items.pos())
#let page-title(title, where) = [
  = #title
  #text(9pt, fill: luma(90))[#where · Entwurfszeichnung, noch nicht gebaut]
]

= Todolino: Aufgabe über „Teilen“ anlegen
Du bist in Safari, Fotos, Dateien oder bei einem Mail-Anhang, tippst auf *Teilen → Todolino → Speichern* und die Aufgabe ist da, mit Link, Text, Fotos und Dateien. iPhone, iPad und Mac.

#block(width: 100%, fill: rgb("#fff2da"), inset: 8pt, radius: 4pt)[*Wichtig bei Mail:* Eine _ganze_ E-Mail lässt sich auf iPhone und iPad nach unserer Recherche *nicht* teilen (am Gerät noch nicht nachgeprüft). Es geht mit markiertem Text oder einem Anhang. Am Mac planen wir dieselben zwei Wege; ob Mail dort eine ganze Nachricht teilen lässt, ist ebenfalls nicht geprüft.]

#grid(columns: (1.35fr, 1fr), column-gutter: 14pt)[
  == Deine Entscheidung
  *Soll das Teilen-Menü so gebaut werden?* Dazu drei Punkte, empfohlen ist jeweils A.

  *Frage 1 – Welche Dateien?*
  - *A (Empfehlung):* alle Dateien, auch Word, Excel oder ZIP. Du hast „Fotos und Dateien“ gesagt. Braucht eine Änderung am Server; solche Dateien kann man laden und öffnen, aber nicht in der Aufgabe ansehen.
  - *B:* nur Fotos und PDF wie heute. Schneller fertig; bei anderen Dateien steht „Diese Dateiart geht nicht“.

  *Frage 2 – Wie speichern?*
  - *A (Empfehlung):* kurzes Formular, Titel und Anhang schon ausgefüllt, ein Tipp auf „Speichern“.
  - *B:* sofort in den Eingang, ohne Formular (Bild auf Seite 3).

  *Frage 3 – Wie groß darf eine Datei sein?*
  - *A (Empfehlung):* 10 MB wie heute. Große Fotos werden automatisch verkleinert.
  - *B:* 25 MB. Geht über eine Einstellung am Server, braucht mehr Speicher.
][
  == So läuft es
  + In der anderen App auf „Teilen“ tippen.
  + „Todolino“ wählen.
  + Titel ist ausgefüllt; wer will, ergänzt Notiz, Datum, Priorität, Projekt.
  + „Speichern“. Fertig, du bleibst in der App, aus der du kamst.

  == Ohne Frage, so vorgesehen
  - Projekt ist „Eingang“, *kein Datum*, keine Priorität, wie beim allgemeinen Anlegen in der App (bei A änderbar, bei B erst später).
  - Die Notiz ist leer; nur markierter Text und der Link kommen von selbst mit.
  - Kein Netz: nichts geht verloren, gesendet wird später.
  - Beim ersten Mal muss man Todolino im Teilen-Menü eventuell unter „Mehr“ (iPhone, iPad) oder in den Systemeinstellungen (Mac) einschalten.
]

#pagebreak()
#page-title[Der Weg auf dem iPhone][iPhone · Beispiel Safari · oben hell, unten dunkel]
#for mode in ("light", "dark") {
  row(..(("1-safari", "1. Seite in Safari, „Teilen“"), ("2-share", "2. „Todolino“ wählen"), ("3-form", "3. Prüfen, „Speichern“"), ("4-saved", "4. Bestätigung, schließt sich")).map(x => shot(x.at(0) + "-" + mode, x.at(1), height: 69mm)))
}
#check[Sind das für dich wenige genug Schritte, und fehlt im Formular (Bild 3) etwas?]

#pagebreak()
#page-title[Formular (A) oder sofort speichern (B)][iPhone · Frage 2]
#row(shot("3-form-light", "A · Formular (Empfehlung), hell"), shot("3-form-dark", "A · dunkel"), shot("b-quick-light", "B · sofort gespeichert, hell"), shot("b-quick-dark", "B · dunkel"))
#v(4pt)
#table(columns: (auto, 1fr, 1fr),
  [], [*A · Formular*], [*B · sofort*],
  [Tipps], [drei (Teilen, Todolino, Speichern)], [zwei (Teilen, Todolino)],
  [Projekt, Datum, Notiz], [gleich beim Teilen], [erst später in der App (ohne Datum)],
  [Versehentlich geteilt], [„Abbrechen“], [„Rückgängig“, nur wenige Sekunden])
#check[Willst du beim Teilen noch etwas einstellen (A) oder nur schnell ablegen (B)?]

#pagebreak()
#page-title[Fotos, Dateien und Größenlimit][iPhone · aus Fotos, Dateien oder einem Mail-Anhang]
#row(shot("files-light", "Aus Dateien: 2 Fotos und 1 PDF, hell"), shot("files-dark", "dunkel"), shot("toolarge-light", "Eine Datei ist zu groß, hell"), shot("toolarge-dark", "dunkel"))
#v(4pt)
- Das Kreuz an jedem Bild und jeder Datei nimmt sie wieder heraus. Höchstens 10 Dateien auf einmal, je Datei höchstens 10 MB (Frage 3).
- Zu große Fotos werden still verkleinert. Zu große Dateien werden benannt; die Aufgabe und alles andere wird trotzdem gespeichert.
- Videos sind fast immer zu groß und bekommen dieselbe Meldung. Bei Frage 1 = B steht dort bei Word und Co. „Diese Dateiart geht nicht“.
#check[Ist klar, was gespeichert wird und was nicht?]

#pagebreak()
#page-title[Senden, Fehler und ohne Netz (hell)][iPhone · das Teilen-Fenster, groß ausgeschnitten · „In Todolino“ zeigt die App]
#let states = (("reading", "Inhalt wird gelesen"), ("empty", "Nichts zum Übernehmen"), ("sending", "Dateien werden gesendet"), ("norights", "Kein Schreibrecht"), ("failed", "Eine Datei kam nicht an"), ("login", "Nicht oder nicht mehr angemeldet"), ("offline", "Ohne Netz"), ("waiting", "In Todolino: wartet auf Netz"), ("rejected", "In Todolino: vom Server abgelehnt"))
#grid(columns: 5 * (1fr,), column-gutter: 5pt, row-gutter: 8pt, ..states.map(x => shot(x.at(0) + "-light", x.at(1), height: 64mm)))
Ohne Netz wird alles auf dem Gerät aufgehoben und gesendet, *sobald du Todolino das nächste Mal mit Netz öffnest*, nicht von allein im Hintergrund. „Verwerfen“ fragt einmal nach.
#check[Verstehst du jede Meldung und weißt, was zu tun ist? Reicht dir „wird beim nächsten Öffnen gesendet“?]

#pagebreak()
#page-title[Senden, Fehler und ohne Netz (dunkel)][iPhone · das Teilen-Fenster, groß ausgeschnitten · „In Todolino“ zeigt die App]
#let states = (("reading", "Inhalt wird gelesen"), ("empty", "Nichts zum Übernehmen"), ("sending", "Dateien werden gesendet"), ("norights", "Kein Schreibrecht"), ("failed", "Eine Datei kam nicht an"), ("login", "Nicht oder nicht mehr angemeldet"), ("offline", "Ohne Netz"), ("waiting", "In Todolino: wartet auf Netz"), ("rejected", "In Todolino: vom Server abgelehnt"))
#grid(columns: 5 * (1fr,), column-gutter: 5pt, row-gutter: 8pt, ..states.map(x => shot(x.at(0) + "-dark", x.at(1), height: 64mm)))
#check[Ist alles auch dunkel gut lesbar?]

#pagebreak()
#page-title[iPad][iPad · Beispiel Anhang in Mail · erst „Teilen“, dann das Formular in der Mitte]
#row(shot("ipad-share-light", "1. Anhang teilen, „Todolino“ wählen, hell", height: 67mm), shot("ipad-light", "2. Prüfen, „Speichern“, hell", height: 67mm))
#row(shot("ipad-share-dark", "1. dunkel", height: 67mm), shot("ipad-dark", "2. dunkel", height: 67mm))
#check[Passt der Weg am iPad? Fehler und „ohne Netz“ sehen wie auf dem iPhone aus.]

#pagebreak()
#page-title[Mac][Mac · Beispiel Safari · Teilen-Knopf in der Werkzeugleiste]
#row(shot("mac-menu-light", "1. Teilen → Todolino, hell", height: 64mm), shot("mac-form-light", "2. Prüfen, Speichern (Befehl + Eingabe), hell", height: 64mm))
#v(4pt)
#row(shot("mac-menu-dark", "1. dunkel", height: 64mm), shot("mac-form-dark", "2. dunkel", height: 64mm))
#check[Ist der Weg am Mac so, wie du ihn erwartest?]

#pagebreak()
#page-title[Mac: Dateien, Fehler, ohne Netz][Mac · das Teilen-Fenster · Fotos und Dateien auch aus dem Finder (Rechtsklick → Teilen)]
#for mode in ("light", "dark") {
  row(..(("mac-files", "Fotos und Dateien, eine zu groß"), ("mac-failed", "Eine Datei kam nicht an"), ("mac-offline", "Ohne Netz")).map(x => shot(x.at(0) + "-" + mode, x.at(1) + if mode == "dark" { ", dunkel" } else { ", hell" }, height: 70mm)))
}
#check[Gleiche Meldungen wie am iPhone. Die übrigen Zustände (Seite 5) gelten am Mac wortgleich.]

#pagebreak()
= Was aus welcher App ankommt
#table(columns: (auto, 1fr, 1fr),
  [*Du teilst aus*], [*Titel*], [*In der Aufgabe*],
  [Safari: Seite], [Titel der Seite], [Link; vorher markierter Text darunter],
  [Markierter Text (jede App)], [erste Zeile], [ganzer Text],
  [Nur ein Link], [Name der Website], [Link],
  [Fotos], [„Foto vom 22.12.“ bzw. „3 Fotos vom 22.12.“], [Fotos als Anhänge (HEIC wird zu JPEG)],
  [Eine Datei oder ein Mail-Anhang], [Dateiname ohne Endung], [Datei als Anhang],
  [Mehrere Dateien oder Dateien mit Fotos], [„3 Dateien vom 22.12.“], [alle als Anhänge],
)
Jeden Titel kann man vor dem Speichern ändern. Der Link steht in der Beschreibung und ist antippbar.

== Alle Zustände auf einen Blick
#table(columns: (auto, 1fr),
  [Inhalt wird gelesen], [Platzhalterzeilen in Form des Formulars, „Speichern“ noch grau],
  [Leer (nichts Verwertbares)], [„Nichts zum Übernehmen“: sagt, was fehlt und was geht (markieren oder Datei selbst teilen)],
  [Titel gelöscht], [„Speichern“ grau],
  [Kein Schreibrecht im gewählten Projekt], [„In „Verein“ darfst du nichts anlegen. Wähle ein anderes Projekt.“],
  [Server lehnt ab / nicht erreichbar], [nicht erreichbar: wie „ohne Netz“. Abgelehnt: bleibt in Todolino mit Grund, „In anderes Projekt legen“ oder „Verwerfen“],
  [Nicht oder nicht mehr angemeldet], [aufgehoben, „Gemerkt, bitte anmelden“; nach der Anmeldung gesendet],
)

== Nicht enthalten
Ganze E-Mails weiterleiten (eigenes Thema), Teilen auf Android oder in der Web-App, Aufgaben an bestehende Aufgaben anhängen, Uhr.

#pagebreak()
= Für die Umsetzung (Agenten)
== Bausteine
- Zwei Share-Extensions (iOS/iPadOS, macOS) in `project.yml`; eine gemeinsame SwiftUI-Ansicht, Felder und Chips aus `QuickAddSheet`. `NSExtensionActivationRule`: Text, URL, Bilder, Dateien (max. 10). Safari: JavaScript-Vorverarbeitung für Titel und Markierung.
- App Group (iOS neu; macOS zusätzlich zur Watchdog-Gruppe) für Postfach und Projektliste; Keychain-Zugriffsgruppe, bestehendes Token einmalig umziehen. Profile neu erzeugen.
- *Postfach zuerst:* Die Extension schreibt jedes Teilen als Paket (JSON + Dateien, Server und Konto) in die App Group und sendet erst dann. Erfolg löscht das Paket; sonst sendet die App beim Start/Vordergrund. Abmelden bzw. Kontowechsel: Pakete nur an ihr Konto, beim Abmelden nach Rückfrage löschen. Ohne Anmeldung angelegte Pakete haben noch kein Konto: nach der Anmeldung in der Warteliste zeigen und vor dem Senden bestätigen lassen; Projekt „Eingang“.
- *Keine Dopplungen:* Aufgaben-ID vom Client (`SyncEngine.createTask(id:)`). Vor jedem erneuten Upload Anhangsliste der Aufgabe per Prüfsumme abgleichen. App und Extension senden nie gleichzeitig dasselbe Paket (Datei-Sperre).
- Speicher: Extensions haben wenig RAM; Bilder einzeln mit ImageIO verkleinern, Dateien nicht komplett doppelt halten.
== Server (nur bei Frage 1 = A)
`AttachmentService.begin` und `contracts/attachments.yaml`: weitere Medientypen (`application/octet-stream` u. a.), Auslieferung immer als Download (`Content-Disposition: attachment`, `nosniff`), nie Vorschau; MCP-Werkzeuge und Web-App ziehen mit. Bei Frage 3 = B: `ATTACHMENT_MAX_BYTES` (Betreiber) und `AttachmentRules.maxSize`; MCP-Inline-Upload bleibt 5 MB.
== Unabhängig von den Antworten
App Group und Keychain-Umzug; Postfach mit Senden, Wiederholen und Dopplungsschutz in TodoCore (testbar ohne Oberfläche).
== Abnahme beim Bau
Tests rot → grün für Postfach (offline, Abbruch mitten im Upload, Kontowechsel, zu groß). Am echten Gerät: Safari, Mail, Fotos, Dateien, Finder; hell/dunkel; größte Schrift; VoiceOver.
