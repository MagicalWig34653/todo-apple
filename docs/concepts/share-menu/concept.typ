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
Du bist in Safari, Mail, Fotos oder Dateien, tippst auf *Teilen → Todolino → Speichern* und die Aufgabe ist da, mit Link, Text, Fotos und Dateien. iPhone, iPad und Mac.

#grid(columns: (1.35fr, 1fr), column-gutter: 14pt)[
  == Deine Entscheidung
  *Soll das Teilen-Menü so gebaut werden?* Dazu drei Punkte, empfohlen ist jeweils A.

  *Frage 1 – Welche Dateien?*
  - *A (Empfehlung):* alle Dateien, auch Word, Excel oder ZIP. Du hast „Fotos und Dateien“ gesagt. Braucht eine Änderung am Server; solche Dateien kann man laden und öffnen, aber nicht in der Aufgabe ansehen.
  - *B:* nur Fotos und PDF wie heute. Schneller fertig; bei anderen Dateien steht „Diese Dateiart geht nicht“.

  *Frage 2 – Wie speichern?*
  - *A (Empfehlung):* kurzes Formular, alles vorausgefüllt, ein Tipp auf „Speichern“.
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
  - Projekt ist „Eingang“, wie beim schnellen Anlegen in der App.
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
  [Projekt, Datum, Notiz], [gleich beim Teilen], [erst später in der App],
  [Versehentlich geteilt], [„Abbrechen“], [„Rückgängig“, nur wenige Sekunden])
#check[Willst du beim Teilen noch etwas einstellen (A) oder nur schnell ablegen (B)?]

#pagebreak()
#page-title[Fotos, Dateien und Größenlimit][iPhone · aus Fotos, Dateien oder einem Mail-Anhang]
#row(shot("files-light", "2 Fotos und 1 PDF, hell"), shot("files-dark", "dunkel"), shot("toolarge-light", "Eine Datei ist zu groß, hell"), shot("toolarge-dark", "dunkel"))
#v(4pt)
- Das Kreuz am Bild nimmt eine Datei wieder heraus. Höchstens 10 Dateien auf einmal, je Datei höchstens 10 MB (Frage 3).
- Zu große Fotos werden still verkleinert. Zu große Dateien werden benannt; die Aufgabe und alles andere wird trotzdem gespeichert.
- Videos sind fast immer zu groß und bekommen dieselbe Meldung. Bei Frage 1 = B steht dort bei Word und Co. „Diese Dateiart geht nicht“.
#check[Ist klar, was gespeichert wird und was nicht?]

#pagebreak()
#page-title[Senden und Fehler][iPhone · oben hell, unten dunkel]
#for mode in ("light", "dark") {
  row(..(("reading", "Inhalt wird gelesen"), ("empty", "Nichts Verwertbares"), ("sending", "Große Dateien"), ("norights", "Kein Schreibrecht"), ("failed", "Eine Datei kam nicht an"), ("login", "Nicht angemeldet")).map(x => shot(x.at(0) + "-" + mode, x.at(1) + if mode == "dark" { ", dunkel" } else { "" }, height: 65mm)))
}
#check[Verstehst du jede Meldung und weißt, was zu tun ist?]

#pagebreak()
#page-title[Ohne Netz][iPhone · beim Teilen und später in Todolino]
#row(shot("offline-light", "Beim Teilen, hell"), shot("offline-dark", "dunkel"), shot("waiting-light", "In Todolino unter „Heute“, hell"), shot("waiting-dark", "dunkel"))
#v(4pt)
Die Aufgabe wird auf dem Gerät aufgehoben, auch mit Fotos und Dateien. Gesendet wird, *sobald du Todolino das nächste Mal mit Netz öffnest* – nicht von allein im Hintergrund, das erlaubt iOS nicht zuverlässig. „Verwerfen“ fragt einmal nach. Ohne Netz und zu große Datei: gleiche Meldung wie mit Netz.
#check[Reicht dir „wird beim nächsten Öffnen gesendet“?]

#pagebreak()
#page-title[iPad][iPad · Beispiel Mail-Anhang · Formular als Fenster in der Mitte]
#row(shot("ipad-light", "hell", height: 92mm), shot("ipad-dark", "dunkel", height: 92mm))
#v(6pt)
#check[Passt das mittige Fenster? Fehler, Größenlimit und „ohne Netz“ verhalten sich wie auf dem iPhone.]

== Was Mail hergibt
Die Mail-App auf iPhone und iPad hat für eine *ganze* Nachricht keinen „Teilen“-Knopf (Stand unserer Recherche, am Gerät noch nicht nachgeprüft). Es geht: markierten Text teilen, oder einen Anhang gedrückt halten und teilen. Todolino kann daran nichts ändern.

#pagebreak()
#page-title[Mac][Mac · Beispiel Safari · Teilen-Knopf in der Werkzeugleiste]
#row(shot("mac-menu-light", "1. Teilen → Todolino, hell", height: 68mm), shot("mac-form-light", "2. Prüfen, Speichern (Befehl + Eingabe), hell", height: 68mm))
#v(4pt)
#row(shot("mac-menu-dark", "1. dunkel", height: 68mm), shot("mac-form-dark", "2. dunkel", height: 68mm))
#check[Ist der Weg am Mac so, wie du ihn erwartest? Fotos und Dateien teilst du auch aus dem Finder (Rechtsklick → Teilen).]

#pagebreak()
= Was aus welcher App ankommt
#table(columns: (auto, 1fr, 1fr),
  [*Du teilst aus*], [*Titel*], [*In der Aufgabe*],
  [Safari: Seite], [Titel der Seite], [Link; vorher markierter Text darunter],
  [Markierter Text (jede App)], [erste Zeile], [ganzer Text],
  [Nur ein Link], [Name der Website], [Link],
  [Fotos], [„Foto vom 22.12.“ bzw. „3 Fotos vom 22.12.“], [Fotos als Anhänge (HEIC wird zu JPEG)],
  [Dateien, Finder, Mail-Anhang], [Dateiname], [Datei als Anhang],
)
Jeden Titel kann man vor dem Speichern ändern. Der Link steht in der Beschreibung und ist antippbar.

== Alle Zustände auf einen Blick
#table(columns: (auto, 1fr),
  [Inhalt wird gelesen], [Platzhalterzeilen in Form des Formulars, „Speichern“ noch grau],
  [Leer (nichts Verwertbares)], [„Das kann Todolino nicht übernehmen.“ + „Schließen“],
  [Titel gelöscht], [„Speichern“ grau],
  [Kein Schreibrecht im gewählten Projekt], [„In diesem Projekt darfst du nichts anlegen. Wähle ein anderes.“],
  [Server lehnt ab / nicht erreichbar], [wie „ohne Netz“: aufgehoben, später gesendet; bei Ablehnung mit Grund unter „wartet“],
  [Anmeldung abgelaufen], [aufgehoben, „Bitte in Todolino neu anmelden“],
)

== Nicht enthalten
Ganze E-Mails weiterleiten (eigenes Thema), Teilen auf Android oder in der Web-App, Aufgaben an bestehende Aufgaben anhängen, Uhr.

#pagebreak()
= Für die Umsetzung (Agenten)
== Bausteine
- Zwei Share-Extensions (iOS/iPadOS, macOS) in `project.yml`; eine gemeinsame SwiftUI-Ansicht, Felder und Chips aus `QuickAddSheet`. `NSExtensionActivationRule`: Text, URL, Bilder, Dateien (max. 10). Safari: JavaScript-Vorverarbeitung für Titel und Markierung.
- App Group (iOS neu; macOS zusätzlich zur Watchdog-Gruppe) für Postfach und Projektliste; Keychain-Zugriffsgruppe, bestehendes Token einmalig umziehen. Profile neu erzeugen.
- *Postfach zuerst:* Die Extension schreibt jedes Teilen als Paket (JSON + Dateien, Server und Konto) in die App Group und sendet erst dann. Erfolg löscht das Paket; sonst sendet die App beim Start/Vordergrund. Abmelden bzw. Kontowechsel: Pakete nur an ihr Konto, beim Abmelden nach Rückfrage löschen.
- *Keine Dopplungen:* Aufgaben-ID vom Client (`SyncEngine.createTask(id:)`). Vor jedem erneuten Upload Anhangsliste der Aufgabe per Prüfsumme abgleichen. App und Extension senden nie gleichzeitig dasselbe Paket (Datei-Sperre).
- Speicher: Extensions haben wenig RAM; Bilder einzeln mit ImageIO verkleinern, Dateien nicht komplett doppelt halten.
== Server (nur bei Frage 1 = A)
`AttachmentService.begin` und `contracts/attachments.yaml`: weitere Medientypen (`application/octet-stream` u. a.), Auslieferung immer als Download (`Content-Disposition: attachment`, `nosniff`), nie Vorschau; MCP-Werkzeuge und Web-App ziehen mit. Bei Frage 3 = B: `ATTACHMENT_MAX_BYTES` (Betreiber) und `AttachmentRules.maxSize`; MCP-Inline-Upload bleibt 5 MB.
== Unabhängig von den Antworten
App Group und Keychain-Umzug; Postfach mit Senden, Wiederholen und Dopplungsschutz in TodoCore (testbar ohne Oberfläche).
== Abnahme beim Bau
Tests rot → grün für Postfach (offline, Abbruch mitten im Upload, Kontowechsel, zu groß). Am echten Gerät: Safari, Mail, Fotos, Dateien, Finder; hell/dunkel; größte Schrift; VoiceOver.
