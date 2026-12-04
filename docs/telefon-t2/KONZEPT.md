# Telefon T2: Echtzeit-Gespräch

- **Stand:** 4.12.2026
- **Karte:** 046BF783 (Todolino)
- **Status:** Konzept zur Prüfung durch Lino, keine Umsetzung. Fragen 1 bis 4 und die Kostenfrage 7C8589C6 hat Lino am 4.12.2026 beantwortet (Kapitel 6). Offen ist nur noch die Variantenwahl (Frage 5).

## Kurzfassung

1. Ein Gespräch ist eine Folge von zwölf Zuständen. Die Person hört nach jeder Sprechpause zuerst einen kurzen Satz, danach die volle Antwort.
2. Dazwischenreden stoppt die Stimme sofort. Die laufende Frage läuft weiter und wird eingereiht. Nur ein Stoppwort bricht sie ab (entschieden, Frage 1).
3. Fällt der Mac aus, fragt das Gespräch: „Dein Mac ist weg. Über OpenAI weiter?“ Bei „Ja“ geht es über OpenAI weiter, sonst mit Text (entschieden, Frage 3). Zurück auf den Mac wechselt es im selben Gespräch nicht.
4. Im Kanal #brain bleibt der Wortlaut als Text, eingeklappt unter einer Kopfzeile je Gespräch. Ton wird von Gesprächen nicht gespeichert (Form entschieden, Frage 2; Ton: Vorschlag, 2.1).
5. Die App zeigt oben immer eine Plakette mit dem Weg. Beim Weg OpenAI steht der Verbrauch dabei, z. B. „1,20 € von 5 €“.
6. Ab 80 % der Monatsgrenze warnt die App. Ist die Grenze erreicht, sagt die Stimme das, nennt, wer sie anhebt, und es geht mit Text weiter.
7. Das Messprotokoll hält je Gespräch und je Wortwechsel Zeiten, Weg und Kosten fest, ohne Inhalte. Die Probewoche wertet daraus Median und 90. Perzentil aus.
8. Vier Fragen hat Lino beantwortet (Kapitel 6); ein Kubus-Thema läuft auch über OpenAI normal weiter. Die Kostenfrage 7C8589C6 ist ebenfalls entschieden: Der Server spricht OpenAI selbst an und zählt die Kosten pro Nutzer, der Mac zählt nichts (4.4). Offen ist nur noch die Variantenwahl der Anzeige (Frage 5, 3.11).

## Vorgaben (entschieden, nicht Teil dieses Konzepts)

- **Ziel:** Vom Ende des Sprechens bis zum ersten gehörten Wort höchstens 2–3 s bei einer reinen Lagefrage (Karte 3906D275, Kommentar 1).
- **Sprach-Session:** Eine eigene, abgeschottete Session nimmt die Sprache an. Sie programmiert nie und gibt Aufträge ans Brain weiter. Mehrere Wünsche reiht sie ein (Nachtrag 2).
- **Sofort-Antwort:** Ein kurzer Satz in unter 1–2 s, die volle Antwort kommt nach (Nachtrag 2). Die volle Antwort steht auch als Text im Kanal #brain (Nachtrag 2).
- **Echtzeit:** Vollduplex, Sprechpausen werden erkannt, Dazwischenreden ist möglich (Nachtrag 3).
- **Weg:** Die Sprech-Seite ist austauschbar. Der Server wählt pro Gespräch: lokal, wenn ein Mac frisch erreichbar ist, sonst OpenAI. Die App zeigt den Weg. Ist die Monatsgrenze erreicht, gibt es keinen Rückfall mehr, nur Text (Nachtrag 6). Fällt der Mac mitten im Gespräch aus, fragt das Gespräch vor dem Wechsel auf OpenAI nach (Lino, Frage 3).
- **Mac-Seite:** Die lokale Sprech-Seite läuft in der Menüleisten-App. Die Mac-App aus TestFlight bekommt nur die Oberfläche zum Sprechen, wie das iPhone (Nachtrag 7).
- **Mehrere Nutzer und Macs:** Recht „Sprache nutzen“ pro Person oder Team. Weg pro Nutzer: OpenAI, ein bestimmter Mac oder automatisch. Der Besitzer legt fest, wer seinen Mac nutzen darf. Kosten werden pro Nutzer gezählt. Der Verlauf ist privat, auch für Lino nicht sichtbar, außer die Person teilt ihn (Nachtrag 8, Berechtigungskonzept 6.3).
- **Kosten:** Ein Schlüssel des Servers, Grenze je Nutzer 5 € im Monat, je Person änderbar (S1). Für Team LAB ist die Sprache zuerst aus und mit einem Klick einschaltbar (S2).
- **OpenAI nur vom Server:** Lino (4.12.2026, Frage 7C8589C6 auf Karte 044F3620): „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen.“ Der Weg OpenAI läuft im Gespräch deshalb nie über einen Mac, und der Server zählt die Kosten pro Nutzer. **Annahme (A17):** Auch die App spricht nicht selbst mit OpenAI, der Server hält die Verbindung zu OpenAI Realtime (4.4).
- **Ansage der Grenze:** Ist die Grenze erreicht, sagt die Sprache das und nennt, wer sie anhebt (6.3).
- **Riskante Befehle (Klasse C):** per Sprache nie, auch keine Rückfrage zur Bestätigung. Satz: „Das mache ich nicht per Sprache. Du findest es in der Karte.“ (6.3, ADR 0030).
- **Kubus:** Patientendaten gehen nie an OpenAI (Nachtrag 6). Präzisiert von Lino (4.12.2026, Frage E34C6945): „Patientendaten liegen ja nicht in Todolino. Kann also normal weiter laufen.“ Ein Kubus-Thema läuft im Gespräch über OpenAI deshalb ohne Sonderregel weiter.
- **Kanal #brain:** je Konto, nur der Besitzer liest und schreibt. Nachrichtenarten text, voice_in, voice_out, status. Fristen: Eingangsaudio 24 h, Antwortaudio 7 Tage, „Audio behalten“ bis 30 Tage, Transkripte bis „Sprachverlauf löschen“. Keine Transkripte in Logs (ADR 0030).
- **Warnschwelle:** 80 %, wie beim Verbrauch der Server-Anbindung (Karte A3402FAD).

## 1. Gesprächsablauf und Dazwischenreden

### 1.1 Wörter

| Wort | Bedeutung |
|---|---|
| Gespräch | Eine Verbindung vom Beginnen bis zum Beenden (T2). |
| Sprachnachricht | Halten und Sprechen wie heute (T1). |
| Anruf | Das Brain klingelt bei der Person (T3, nicht hier). |
| Wortwechsel | Ein Satz der Person und alles, was darauf geantwortet wird. |
| Weg | Wer spricht: ein Mac oder OpenAI. |
| Monatsgrenze | Der Kostendeckel je Person für OpenAI. In der Oberfläche heißt er immer so. |
| Sofort-Antwort | Der kurze erste Satz, z. B. „Moment, ich schaue nach.“ |

### 1.2 Zustände

| Nr. | Zustand | Was die Person hört und sieht | Auslöser → nächster Zustand |
|---|---|---|---|
| Z0 | Bereit | Brain-Bildschirm wie heute, oben rechts der Knopf „Gespräch“ (VoiceOver „Gespräch beginnen“). | Tippen auf den Knopf → Z1. Kein Recht, kein Weg → Hinweis (Kapitel 3, Szene 06), bleibt Z0. |
| Z1 | Verbinden | Sieht „Verbinde …“ und „Weg wird gewählt …“. Hört nichts. | Server hat den Weg gewählt → kurzer Ton, Plakette zeigt den Weg → Z2. Nach 8 s ohne Erfolg → Hinweis, Z0. |
| Z2 | Zuhören | Sieht „Ich höre zu“, die Wellenform folgt der eigenen Stimme. | Sprechpause erkannt → Z3. 20 s still → Z9. „Beenden“ → Z11. |
| Z3 | Sofort-Antwort | Hört einen kurzen Satz. Sieht „Brain spricht“. | Satz fertig, Antwort steht aus → Z4. Antwort schon da → Z5. Abgelehnt (Klasse C) oder nur weitergegeben → Z2. Person redet dazwischen → Z6. |
| Z4 | Warten | Sieht „Moment …“. Nach 8 s hört sie „Ich bin noch dran.“ | Antwort da → Z5. Person spricht → Z2, die Frage läuft weiter (1.4). Nach 60 s → Satz „Das dauert länger. Die Antwort steht gleich im Brain.“ → Z2. |
| Z5 | Antwort sprechen | Hört die volle Antwort. Sieht „Brain spricht“ und den Text der Antwort. | Fertig, nichts eingereiht → Z2. Fertig, noch eine Antwort eingereiht → Z5. Person redet dazwischen → Z6. |
| Z6 | Unterbrochen | Die Stimme verstummt sofort. Sieht „Ich höre zu“. | Sofort → Z2. Vermerk am Wortwechsel (1.4). |
| Z7 | Rückfrage Weg | Hört „Dein Mac ist weg. Über OpenAI weiter?“ Sieht die Frage mit den Knöpfen „Über OpenAI weiter“ und „Mit Text weiter“. | „Ja“ oder Knopf → kurzer Ton, Plakette OpenAI, zurück in den Zustand davor (Z2 oder Z4). „Nein“, Knopf „Mit Text weiter“ oder 10 s keine Antwort → Z8. OpenAI nicht möglich (Grenze erreicht) → ohne Frage Z8. |
| Z8 | Nur Text | Hört einen Schlusssatz mit Grund. Das Gespräch endet. Sieht den Brain-Bildschirm mit Hinweis über dem Textfeld. | Person schreibt weiter. Neuer Versuch später → Z0. |
| Z9 | Stille | Hört „Bist du noch da?“ | Person spricht → Z2. Weitere 20 s still → „Ich lege auf. Bis später.“ → Z11. |
| Z10 | Verbindung unterbrochen | Sieht „Verbindung unterbrochen. Ich versuche es wieder …“. Hört nichts. | Innerhalb 10 s wieder da → Zustand davor. Sonst → Z11 mit Hinweis. |
| Z11 | Beendet | Kurzer Ton. Sieht den Brain-Bildschirm, das Gespräch steht als Eintrag im Verlauf. | Offene Antworten kommen als Text nach. → Z0. |

Zeiten in der Tabelle (8 s, 20 s, 60 s, 10 s) sind **Annahmen** und werden in der Probewoche nachgestellt.

**Wer spricht die Sofort-Antwort?** Auf dem Weg Mac kommt der Satz vom kleinen Modell des Servers (Haiku, Karte A3402FAD) und wird vom Mac gesprochen. Auf dem Weg OpenAI spricht die Sprech-Seite den Satz selbst. **Annahme** aus der Recherche in Nachtrag 4, nicht entschieden.

**Drei Arten der Sofort-Antwort** (wie die Antwortarten aus ADR 0030):

| Art | Beispielsatz | Danach |
|---|---|---|
| Lagefrage | „Moment, ich schaue nach.“ | Z4, volle Antwort folgt. |
| Auftrag ans Brain | „Verstanden, ich gebe das ans Brain.“ | Z2. Der Satz ist die Antwort. |
| Abgelehnt (Klasse C) | „Das mache ich nicht per Sprache. Du findest es in der Karte.“ | Z2. Nichts wird weitergegeben, keine Rückfrage. |

Ist die Antwort auf eine Lagefrage schon nach unter 1 s da, entfällt die Sofort-Antwort und es geht gleich nach Z5. **Annahme.**

<!-- seitenumbruch -->

### 1.3 Zustandsdiagramm

Zwei Bilder statt eines großen: zuerst der normale Ablauf, dann die Störungen. „Beenden“ führt aus jedem Zustand nach Z11; eingezeichnet ist es nur einmal, ab Z2.

**Normaler Ablauf (Z0 bis Z6, Z11)**

```mermaid
stateDiagram-v2
    direction TB
    state "Z0 Bereit" as Bereit
    state "Z1 Verbinden" as Verbinden
    state "Z2 Zuhören" as Zuhoeren
    state "Z3 Sofort-Antwort" as Sofort
    state "Z4 Warten" as Warten
    state "Z5 Antwort sprechen" as Antwort
    state "Z6 Unterbrochen" as Unterbrochen
    state "Z11 Beendet" as Beendet
    [*] --> Bereit
    Bereit --> Verbinden: Gespräch
    Verbinden --> Zuhoeren: Weg gewählt
    Verbinden --> Bereit: kein Weg
    Zuhoeren --> Sofort: Sprechpause
    Sofort --> Warten: Antwort steht aus
    Sofort --> Antwort: Antwort da
    Sofort --> Zuhoeren: weitergegeben
    Warten --> Antwort: Antwort da
    Warten --> Zuhoeren: spricht / 60 s
    Antwort --> Zuhoeren: fertig
    Sofort --> Unterbrochen: dazwischen
    Antwort --> Unterbrochen: dazwischen
    Unterbrochen --> Zuhoeren: Stimme aus
    Zuhoeren --> Beendet: Beenden
    Beendet --> Bereit
```

<!-- seitenumbruch -->

**Störungen (Z7 bis Z10).** „Läuft“ steht für Z2, Z4 oder Z5; zurück geht es in den Zustand davor.

```mermaid
stateDiagram-v2
    direction LR
    state "Läuft (Z2, Z4, Z5)" as Laeuft
    state "Z9 Stille" as Stille
    state "Z7 Rückfrage Weg" as Wechsel
    state "Z8 Nur Text" as NurText
    state "Z10 Verbindung weg" as Netz
    state "Z11 Beendet" as Beendet
    Laeuft --> Stille: 20 s still
    Stille --> Laeuft: spricht
    Stille --> Beendet: weitere 20 s
    Laeuft --> Wechsel: Mac fällt aus
    Wechsel --> Laeuft: „Ja“
    Wechsel --> NurText: „Nein“ / 10 s
    Laeuft --> Netz: Netz weg
    Netz --> Laeuft: in 10 s zurück
    Netz --> Beendet: nicht zurück
```

### 1.4 Dazwischenreden

Grundregel (entschieden, Frage 1): **Dazwischenreden stoppt die Stimme, nicht die Arbeit.**

| Die Person redet dazwischen … | Laufende Ausgabe | Laufende Anfrage an die Sprach-Session | Vermerk |
|---|---|---|---|
| während der Sofort-Antwort | stoppt sofort | läuft weiter | keiner. Sofort-Antworten werden nicht gespeichert. |
| während des Wartens | es läuft keine | läuft weiter. Der neue Satz wird als weiterer Wunsch eingereiht (Nachtrag 2). | keiner |
| während der vollen Antwort | stoppt sofort. Der Rest wird nicht mehr gesprochen. | ist schon fertig | „Unterbrochen“ an der Antwort. Der ganze Text bleibt lesbar. |
| mit einem Stoppwort („Stopp“, „Vergiss das“, „Abbrechen“) | stoppt sofort | Lagefrage: wird abgebrochen. Auftrag, der schon beim Brain liegt: bleibt dort. | „Abgebrochen“ an der Frage |

Einzelheiten:

- **Als Dazwischenreden zählt** Sprache ab etwa 0,3 s Dauer. Ein kurzes „mhm“ stoppt die Stimme nicht. **Annahme**, in der Probewoche prüfen.
- **Die Stimme stoppt** höchstens 0,3 s nach Erkennen. Das wird gemessen (Kapitel 4).
- **Reihenfolge:** Eingereihte Antworten werden in der Reihenfolge der Fragen gesprochen. Liegt eine Antwort zu einer älteren Frage vor, beginnt sie mit einem Bezug, z. B. „Zu deiner Frage nach dem Build: …“.
- **Auftrag beim Brain:** Sagt die Person „Stopp“ zu einem schon weitergegebenen Auftrag, antwortet die Stimme: „Der Auftrag liegt schon beim Brain. Zurücknehmen kannst du ihn in der Karte.“ Per Sprache wird nichts zurückgezogen.
- **Grenze der Warteschlange:** wie bei T1 (offene Aufträge). Ist sie voll: „Das ist gerade zu viel auf einmal. Warte kurz auf die Antworten.“
- **Stumm:** Bei „Stumm“ hört das Brain nichts. Antworten werden weiter gesprochen. Die Stille-Zeit läuft nicht.

### 1.5 Weg-Wechsel, Abbruch und Ende

| Fall | Was passiert | Was die Person hört |
|---|---|---|
| Mac fällt aus, Weg „Automatisch“, Grenze nicht erreicht | Rückfrage (Z7, Lino, Frage 3). Offene Fragen bleiben erhalten. Nach „Ja“ werden sie über OpenAI gesprochen, nach „Nein“ kommen sie als Text. | „Dein Mac ist weg. Über OpenAI weiter?“ Nach „Ja“: „Gut, ich spreche über OpenAI weiter.“ Nach „Nein“: „Dann schreib mir weiter.“ |
| Mac fällt aus, Weg fest auf diesen Mac | Kein Wechsel. Gespräch endet (Z8). | „Dein Mac ist nicht mehr erreichbar. Schreib mir weiter.“ |
| Mac fällt aus, Grenze erreicht | Gespräch endet (Z8). | „Dein Mac ist nicht erreichbar, und die Monatsgrenze für OpenAI ist erreicht. Schreib mir weiter.“ |
| Grenze wird im Gespräch erreicht, ein Mac ist frei | Die laufende Antwort wird zu Ende gesprochen. Dann Wechsel auf den Mac, ohne Rückfrage, weil er nichts kostet (**Annahme**, Linos Antwort betrifft nur den Wechsel zu OpenAI). | „Die Monatsgrenze für OpenAI ist erreicht. Ich spreche über Linos MacBook Pro weiter.“ |
| Grenze wird im Gespräch erreicht, kein Mac frei | Die laufende Antwort wird zu Ende gesprochen. Dann Z8. | „Deine Monatsgrenze für OpenAI ist erreicht. Lino kann sie anheben. Schreib mir bis dahin.“ |
| Mac kommt im Gespräch zurück | Kein Wechsel zurück. Das nächste Gespräch wählt neu. | nichts |
| Kubus-Thema auf dem Weg OpenAI | Keine Sonderregel, das Gespräch läuft normal weiter. Patientendaten liegen nicht in Todolino (Lino, Frage 4). | nichts Besonderes |
| Sprach-Session nicht erreichbar | Die Frage bleibt als offen im Kanal stehen, wie heute bei T1. | „Das Brain ist gerade nicht erreichbar. Deine Frage ist notiert.“ |
| Netz weg | Z10, 10 s neuer Versuch. Offene Fragen laufen auf dem Server weiter. | nichts, danach kurzer Ton beim Wiederverbinden |
| Netz bleibt weg | Z11. Hinweis im Brain-Bildschirm: „Das Gespräch wurde unterbrochen. Offene Antworten erscheinen hier.“ | nichts |
| Person beendet | Z11. Offene Antworten kommen als Text in den Kanal. | kurzer Ton |
| Gespräch dauert 30 Minuten | Nach 25 Minuten ein Hinweis, nach 30 Minuten Ende. **Annahme**, schützt die Monatsgrenze. | „Wir sprechen schon lange. In fünf Minuten lege ich auf.“ |

Hinweise:

- **Kleine Überschreitung:** Eine Antwort wird nie mitten im Satz abgeschnitten, weil die Grenze erreicht ist. Die Grenze kann dadurch um wenige Cent überschritten werden. **Annahme:** höchstens die laufende Antwort, höchstens 30 s.
- **Wer hebt die Grenze?** Der Satz nennt die Person, die die Freigabe verwaltet. Ist die sprechende Person das selbst, lautet er: „Deine Monatsgrenze für OpenAI ist erreicht. Du kannst sie in den Einstellungen anheben.“
- **Ehrlich zu Kubus:** Auf dem Weg OpenAI hört OpenAI alles, was die Person sagt. Aus Todolino kommen keine Patientendaten, aber die Person könnte welche aussprechen. Deshalb bleibt für Personen mit Kubus-Projekten der feste Hinweis „Über OpenAI bitte keine Patientendaten nennen.“ (Szene 02). Er unterbricht nichts. **Vorschlag**, Lino kann ihn streichen.
- **Wer spricht die Rückfrage?** Der Mac ist weg und OpenAI noch nicht gewählt. Die Rückfrage spricht deshalb die Systemstimme des Geräts, wie die lokale Stimme aus T1. **Annahme.** Antworten kann man mit „Ja“/„Nein“ oder mit den Knöpfen.
- **Gesendet, aber kein Stand:** Kam ein Satz beim Server an, aber keine Rückmeldung, zeigt der Verlauf „Antwort steht aus“. Die App rät weder Erfolg noch Fehler.

### 1.6 Beispielgespräche

Zeiten sind Zielwerte und **Annahmen**, keine Messungen.

**Beispiel 1: Lagefrage über den Mac**

| Zeit (s) | Wer | Was |
|---|---|---|
| 0,0 | Person | tippt „Gespräch beginnen“ |
| 1,2 | App | kurzer Ton, Plakette „Lokal · Linos MacBook Pro“ |
| 2,0–4,5 | Person | „Wie steht es um den Build von Todolino?“ |
| 5,1 | Server | Sprechpause erkannt |
| 6,0 | Brain | „Moment, ich schaue nach.“ |
| 8,4 | Brain | „Der Build von heute Mittag ist grün. Er liegt seit 13 Uhr in TestFlight.“ |
| 13,0 | App | „Ich höre zu“ |

**Beispiel 2: Dazwischenreden während der Antwort**

| Zeit (s) | Wer | Was |
|---|---|---|
| 0,0–3,0 | Person | „Welche Karten warten auf mich?“ |
| 4,4 | Brain | „Moment, ich schaue nach.“ |
| 7,0 | Brain | „Auf dich warten fünf Karten. Erstens die Abnahme für …“ |
| 10,5 | Person | redet dazwischen: „Nur die von heute.“ |
| 10,8 | App | Stimme verstummt. Vermerk „Unterbrochen“ an der Antwort. |
| 12,4 | Brain | „Moment.“ |
| 14,0 | Brain | „Von heute sind es zwei: …“ |

**Beispiel 3: Der Mac fällt aus, Rückfrage, weiter über OpenAI**

| Zeit (s) | Wer | Was |
|---|---|---|
| 0,0–2,5 | Person | „Leg eine Karte an: Impressum prüfen.“ |
| 3,6 | Brain (Mac) | „Verstanden, ich gebe das ans Brain.“ |
| 20,0 | Server | Mac meldet sich nicht mehr |
| 21,0 | App | kurzer Ton, Rückfrage mit zwei Knöpfen (Szene 03) |
| 21,3 | App (Systemstimme) | „Dein Mac ist weg. Über OpenAI weiter?“ |
| 23,0 | Person | „Ja.“ |
| 24,0 | App | Plakette „OpenAI · 1,20 € von 5 €“ |
| 24,4 | Brain (OpenAI) | „Gut, ich spreche über OpenAI weiter.“ |
| 26,0–28,0 | Person | „Ist die Karte angelegt?“ |
| 29,2 | Brain (OpenAI) | „Moment, ich schaue nach.“ |
| 31,5 | Brain (OpenAI) | „Ja, die Karte ‚Impressum prüfen‘ steht in der Spalte Offen.“ |

## 2. #brain-Sichtbarkeit

### 2.1 Was nach einem Gespräch im Kanal bleibt

| Element | Bleibt im Kanal? | Form | Frist | Begründung |
|---|---|---|---|---|
| Kopfzeile des Gesprächs | ja | Statuszeile: „Gespräch · heute, 14:32 · 6 Min. · Lokal · Linos MacBook Pro“ (ältere Tage mit Datum, z. B. „4.12.2026, 14:32“). Antippen klappt den Wortlaut auf. | wie Transkripte | Der Verlauf bleibt kurz. Man findet das Gespräch wieder. |
| Sätze der Person | ja | Text je Wortwechsel, mit Symbol „gesprochen“ | bis „Sprachverlauf löschen“ (ADR 0030) | Die Person sieht, was verstanden wurde. Die Sprach-Session braucht den Zusammenhang. |
| Volle Antworten | ja | ganzer Text, auch wenn die Stimme unterbrochen wurde | bis „Sprachverlauf löschen“ | Entschieden in Nachtrag 2. Wer unterbricht, kann den Rest nachlesen. |
| Vermerk „Unterbrochen“ | ja | kleine Zeile unter der Antwort: „Du hast hier unterbrochen.“ | wie die Antwort | Erklärt, warum man den Rest nicht gehört hat. |
| Vermerk „Abgebrochen“ | ja | kleine Zeile unter der Frage: „Abgebrochen.“ | wie die Frage | Sonst sieht eine Frage ohne Antwort wie ein Fehler aus. |
| Sofort-Antwort „Moment, ich schaue nach.“ | nein | – | – | Füllsatz ohne Inhalt. Er würde den Verlauf verdoppeln. |
| Sofort-Antwort als Ergebnis (weitergegeben, abgelehnt) | ja | Text. Bei einem Auftrag mit Verweis auf die Karte, sobald es sie gibt. | wie Antworten | Hier ist der kurze Satz die Antwort (ADR 0030, Antwortarten). |
| Zwischensätze („Ich bin noch dran.“, „Bist du noch da?“) | nein | – | – | Kein Inhalt. |
| Weg-Wechsel | ja | Statuszeile nach „Ja“: „Ab 14:35 über OpenAI. Dein Mac war nicht erreichbar.“ Nach „Nein“: „Gespräch beendet. Dein Mac war nicht erreichbar.“ | wie Transkripte | Erklärt Stimme, Kosten oder das Ende des Gesprächs. |
| Monatsgrenze erreicht | ja | Statuszeile: „Monatsgrenze für OpenAI erreicht. Weiter mit Text.“ | wie Transkripte | Erklärt das Ende des Gesprächs. |
| Kosten des Gesprächs | ja, nur beim Weg OpenAI | Teil der Kopfzeile: „Gespräch · heute, 14:32 · 6 Min. · OpenAI · 0,14 €“ (wie Szene 05) | wie Transkripte | 6.3 verlangt sichtbaren Verbrauch. Quelle des Betrags: siehe 4.4. |
| Offene Antwort nach Gesprächsende | ja | normale Textnachricht des Brains, wie T1 | wie Antworten | Nichts geht verloren, wenn man auflegt. |
| Ton der Person | nein | – | – | Der Ton läuft als Strom durch und wird nicht abgelegt. Der Text reicht. Weniger Daten. |
| Ton der Antworten | nein | – | – | Die Stimme lässt sich aus dem Text neu erzeugen. „Audio behalten“ gibt es für Gespräche nicht. |
| Automatische Zusammenfassung | nein (entschieden, Frage 2) | – | – | Eine Zusammenfassung kann falsch sein. Der Wortlaut ist schon da und eingeklappt kurz genug. |

Die Fristen aus ADR 0030 für Ton gelten unverändert für Sprachnachrichten (T1). Für Gespräche entsteht kein gespeicherter Ton, also auch keine neue Frist.

**Welcher Text wird gespeichert?**

- Sätze der Person: der erkannte Text. **Annahme:** Er kommt auf beiden Wegen aus derselben Erkennung, damit der Verlauf gleich aussieht.
- Antworten: der Text der Sprach-Session, nicht eine Mitschrift der Stimme. Auf dem Weg OpenAI formuliert die Sprech-Seite beim Sprechen leicht um. Maßgeblich bleibt der Text der Sprach-Session.
- Was OpenAI selbst wie lange aufbewahrt, ist **ungeprüft** und vor der Probewoche zu klären.

### 2.2 Wer es sieht

- Nur die Person selbst. Der Kanal #brain gehört zum Konto (ADR 0030).
- Lino sieht den Verlauf anderer nicht, auch nicht als Verwalter (Nachtrag 8). Er sieht nur Zahlen: Anzahl, Dauer, Weg und Kosten je Person (Kapitel 4). **Annahme:** Diese Zahlen darf sehen, wer die Kosten trägt.
- Der Besitzer eines Macs sieht nicht, was über seinen Mac gesprochen wurde. Auf dem Mac wird vom Gespräch nichts abgelegt.
- Teilen: Nachtrag 8 erlaubt es der Person. Wie das Teilen aussieht, gehört zum Chat-Konzept (8085EBED) und ist nicht Teil von T2.

### 2.3 Was Sprach-Session und Brain lesen

| Wer | Liest | Liest nicht |
|---|---|---|
| Sprach-Session | den Kanal der sprechenden Person (Recht channels:read, nur dieses Konto), die letzten Nachrichten als Zusammenhang | Kanäle anderer Personen |
| Brain | nur die Übergabe, die die Sprach-Session schreibt (Auftrag mit dem nötigen Zusammenhang) | den Wortlaut des Gesprächs |
| Sprech-Seite OpenAI | das laufende Gespräch und die Antworten der Sprach-Session | den Verlauf im Kanal |
| Sprech-Seite Mac | das laufende Gespräch und die Antworten der Sprach-Session | den Verlauf im Kanal. Sie speichert nichts. |

Die Sprach-Session spricht nur über Projekte, die die Person sehen darf, und handelt mit deren Rechten (Nachtrag 8).

### 2.4 Kubus

- Entschieden von Lino (4.12.2026, Frage 4): „Patientendaten liegen ja nicht in Todolino. Kann also normal weiter laufen.“
- Kubus-Themen laufen auf beiden Wegen wie jedes andere Thema. Der Text bleibt im privaten Kanal wie bei T1.
- Für Personen mit Kubus-Projekten bleibt beim Weg OpenAI der feste Hinweis aus Szene 02 (Vorschlag, siehe 1.5).

## 3. Anzeige von Weg und Monatsgrenze in der App

### 3.1 Einstieg aus dem Brain-Bildschirm

- Der Brain-Bildschirm bleibt, wie er ist: Titel „Brain“, Verlauf, Textfeld „Nachricht an das Brain“, roter Mikrofonknopf.
- **Neu:** oben rechts in der Titelzeile ein Knopf mit Hörer-Symbol und dem Text „Gespräch“. VoiceOver: „Gespräch beginnen“.
- **Abgrenzung zu T1:** Mikrofon halten = eine Sprachnachricht schicken. Der Knopf oben = ein Gespräch führen. Zwei Knöpfe, zwei Orte, zwei Symbole. Der Mikrofonknopf ändert sein Verhalten nicht.
- Leerzustand, zweiter Satz neu: „Halte das Mikrofon gedrückt und sprich mit dem Brain, oder schreibe eine Nachricht. Für ein Gespräch tippe oben auf ‚Gespräch‘.“
- Der Knopf ist immer sichtbar und nie tot. Geht gerade kein Gespräch, erklärt ein Antippen warum (Szene 06).
- Beim ersten Gespräch erscheint die vorhandene Einwilligung zur Sprache aus T1, falls sie noch fehlt.

### 3.2 Aufbau des Gesprächsbildschirms

Gilt für alle Szenen 01 bis 04.

| Bereich | iPhone | Mac-App |
|---|---|---|
| Rahmen | füllt den ganzen Bildschirm, liegt über dem Brain-Bildschirm | füllt das Brain-Fenster, mindestens 480 pt breit |
| Oben | Titel „Gespräch“, rechts die Dauer „02:14“ | gleich |
| Darunter | Weg-Plakette, mittig. Antippen öffnet „Weg und Verbrauch“ (Szene 07). | gleich |
| Darunter | Platz für einen Hinweis (nur wenn nötig) | gleich |
| Mitte | Wellenform in Lila, der Farbe des Gesprächs (wie der Leerzustand), darunter die Statuszeile, darunter zwei Zeilen Text des letzten Satzes | gleich, Text bis vier Zeilen |
| Unten | drei runde Knöpfe mit Beschriftung: „Stumm“, „Tastatur“, „Beenden“ | gleich, mittig |

Knöpfe:

| Knopf | Symbol | Farbe | VoiceOver |
|---|---|---|---|
| Stumm | durchgestrichenes Mikrofon | grau, aktiv gefüllt | „Stumm schalten“ / „Stumm aus“ |
| Tastatur | Tastatur | grau | „Tastatur. Nachricht schreiben, das Gespräch läuft weiter.“ |
| Beenden | aufgelegter Hörer | rot, Hauptknopf | „Gespräch beenden“ |

„Tastatur“ blendet über den Knöpfen das Textfeld „Nachricht an das Brain“ ein. Das Gespräch läuft weiter.

Statuszeilen in der Mitte (immer mit Symbol, nie nur Farbe):

| Zustand | Wortlaut | Symbol |
|---|---|---|
| Z1 | „Verbinde …“ | drei Punkte |
| Z2 | „Ich höre zu“ | Wellenform |
| Z3, Z5 | „Brain spricht“ | Lautsprecher |
| Z4 | „Moment …“ | drei Punkte |
| Stumm | „Stumm. Das Brain hört dich nicht.“ | durchgestrichenes Mikrofon |
| Z10 | „Verbindung unterbrochen. Ich versuche es wieder …“ | WLAN mit Ausrufezeichen |

Ladezustand (Z1): Die Plakette zeigt „Weg wird gewählt …“ mit drehendem Kreis. Die Knöpfe „Stumm“ und „Tastatur“ sind ausgegraut und reagieren wirklich nicht; „Beenden“ geht. Die Gesprächszeit beginnt erst mit Z2.

![Zustand Laden (Z1) – iPhone hell und dunkel](skizzen/10-verbinden-iphone.png)

![Zustand Laden (Z1) – Mac hell und dunkel](skizzen/10-verbinden-mac.png)

Fehlerzustand (Z10): Die Plakette bleibt, die Mitte zeigt das Symbol WLAN mit Ausrufezeichen und „Verbindung unterbrochen“, darunter „Ich versuche es wieder …“. Nach 10 s ohne Verbindung endet das Gespräch (Z11) mit dem Hinweis „Das Gespräch wurde getrennt. Offene Antworten kommen als Text.“ **Annahme** für diesen Wortlaut.

![Zustand Fehler (Z10) – iPhone hell und dunkel](skizzen/11-verbindung-unterbrochen-iphone.png)

![Zustand Fehler (Z10) – Mac hell und dunkel](skizzen/11-verbindung-unterbrochen-mac.png)

### 3.3 Szene 01: Gespräch läuft, Weg Mac

- **Name:** Gespräch über den Mac
- **Ort:** Gesprächsbildschirm, Plakette oben
- **Plakette:** Symbol Laptop (bei einem Standgerät Bildschirm), Wortlaut „Lokal · Linos MacBook Pro“, rechts Pfeil nach rechts
- **Farbe:** neutrale graue Kapsel, Symbol und Pfeil in Lila (Farbe des Gesprächs, nicht das Rot der Marke)
- **Mitte:** „Ich höre zu“
- **Unten:** „Stumm“, „Tastatur“, „Beenden“
- **VoiceOver Plakette:** „Weg: lokal über Linos MacBook Pro. Kostet nichts. Doppeltippen für Weg und Verbrauch.“
- **Skizze:** iphone-/mac- `01-gespraech-lokal`

![Gespräch über den Mac – iPhone hell und dunkel](skizzen/01-gespraech-lokal-iphone.png)

![Gespräch über den Mac – Mac hell und dunkel](skizzen/01-gespraech-lokal-mac.png)

### 3.4 Szene 02: Gespräch läuft, Weg OpenAI mit Verbrauch

- **Name:** Gespräch über OpenAI
- **Ort:** Gesprächsbildschirm, Plakette oben
- **Plakette:** Symbol Wolke, Wortlaut „OpenAI · 1,20 € von 5 €“, rechts Pfeil nach rechts
- **Farbe:** neutrale graue Kapsel, Symbol und Pfeil in Lila (Farbe des Gesprächs, nicht das Rot der Marke)
- **Mitte:** „Brain spricht“, darunter der Text der Antwort, z. B. „Der Build von heute Mittag ist grün.“
- **Unten:** „Stumm“, „Tastatur“, „Beenden“
- **Fester Hinweis unter der Plakette, nur für Personen mit Kubus-Projekten:** Symbol Schloss, Wortlaut „Über OpenAI bitte keine Patientendaten nennen.“ (**Vorschlag**, siehe 1.5; Kubus-Themen selbst laufen normal weiter)
- **VoiceOver Plakette:** „Weg: OpenAI. Diesen Monat 1,20 Euro von 5 Euro verbraucht. Doppeltippen für Weg und Verbrauch.“
- Der Betrag zeigt den Monat einschließlich des laufenden Gesprächs und wird nach jedem Wortwechsel erneuert. **Annahme.** Die Quelle ist der Zähler pro Nutzer auf dem Server (entschieden, Frage 7C8589C6, 4.4).
- Ist der Betrag gerade nicht bekannt, steht nur „OpenAI“. Es steht nie „? €“.
- **Skizze:** iphone-/mac- `02-gespraech-openai`

![Gespräch über OpenAI – iPhone hell und dunkel](skizzen/02-gespraech-openai-iphone.png)

![Gespräch über OpenAI – Mac hell und dunkel](skizzen/02-gespraech-openai-mac.png)

### 3.5 Szene 03: Mac fällt aus, Rückfrage

Entschieden von Lino (4.12.2026, Frage 3): „Nachfragen: ‚Dein Mac ist weg. Über OpenAI weiter?‘“

- **Name:** Rückfrage Weg
- **Ort:** Gesprächsbildschirm. Die Frage steht direkt unter der Plakette, bis die Person antwortet, höchstens 10 s (**Annahme**).
- **Plakette:** Symbol durchgestrichener Laptop, Wortlaut „Mac nicht erreichbar“, Symbol und Text grau
- **Frage:** Symbol zwei Pfeile, Wortlaut „Dein Mac ist weg. Über OpenAI weiter?“, darunter klein „Kostet Geld. Diesen Monat 1,20 € von 5 €.“
- **Knöpfe in der Frage:** „Über OpenAI weiter“ (Hauptknopf), „Mit Text weiter“
- **Mitte:** „Brain fragt“, darunter „Sag „Ja“ oder „Nein“.“
- **Zu hören:** kurzer Ton, dann die Frage mit der Systemstimme des Geräts (1.5)
- **Nach „Ja“:** Die Frage verschwindet, die Plakette zeigt „OpenAI · 1,20 € von 5 €“ wie in Szene 02, die neue Stimme sagt „Gut, ich spreche über OpenAI weiter.“
- **Nach „Nein“, „Mit Text weiter“ oder 10 s ohne Antwort:** Das Gespräch endet (Z8) mit „Dann schreib mir weiter.“ Offene Antworten kommen als Text.
- **Farbe:** Frage in neutralem Blau (Information, keine Warnung)
- **Wechsel auf den Mac** (Grenze erreicht, ein Mac ist frei) kostet nichts und läuft ohne Frage mit Ansage: „Die Monatsgrenze für OpenAI ist erreicht. Ich spreche über Linos MacBook Pro weiter.“ (**Annahme**)
- **VoiceOver:** liest die Frage nicht zusätzlich vor, weil die Stimme sie spricht; der Fokus springt auf „Über OpenAI weiter“.
- **Skizze:** iphone-/mac- `03-weg-wechsel`

![Rückfrage Weg – iPhone hell und dunkel](skizzen/03-weg-wechsel-iphone.png)

![Rückfrage Weg – Mac hell und dunkel](skizzen/03-weg-wechsel-mac.png)

### 3.6 Szene 04: Monatsgrenze bald erreicht

- **Name:** Monatsgrenze fast erreicht
- **Auslöser:** Verbrauch ab 80 % der Monatsgrenze (wie A3402FAD), beim Weg OpenAI
- **Plakette:** Symbol Warndreieck, Wortlaut „OpenAI · 4,10 € von 5 €“, rechts Pfeil nach rechts
- **Farbe:** Kapsel orange getönt, Symbol orange
- **Hinweis unter der Plakette, bleibt bis zum Antippen:** „Noch 0,90 € für diesen Monat. Danach geht es mit Text weiter.“
- **Mitte:** „Ich höre zu“
- **Zu hören:** einmal je Gespräch, am Anfang oder nach der laufenden Antwort: „Kurzer Hinweis: Deine Monatsgrenze für OpenAI ist fast erreicht.“
- **VoiceOver Plakette:** „Weg: OpenAI. Achtung, 4,10 Euro von 5 Euro verbraucht. Noch 90 Cent für diesen Monat.“
- **Skizze:** iphone-/mac- `04-deckel-bald`

![Monatsgrenze fast erreicht – iPhone hell und dunkel](skizzen/04-deckel-bald-iphone.png)

![Monatsgrenze fast erreicht – Mac hell und dunkel](skizzen/04-deckel-bald-mac.png)

### 3.7 Szene 05: Monatsgrenze erreicht, nur Text

- **Name:** Monatsgrenze erreicht
- **Zu hören (letzter Satz des Gesprächs):** „Deine Monatsgrenze für OpenAI ist erreicht. Lino kann sie anheben. Schreib mir bis dahin.“
- **Ort danach:** Brain-Bildschirm mit dem Verlauf. Über dem Textfeld ein Hinweiskasten.
- **Statuszeile im Verlauf:** „Monatsgrenze für OpenAI erreicht. Weiter mit Text.“
- **Hinweiskasten:** Symbol Achteck mit Ausrufezeichen, rot
  - Überschrift: „Monatsgrenze erreicht“
  - Text: „5 € von 5 € für OpenAI sind verbraucht. Lino kann die Grenze anheben. Bis dahin kannst du schreiben.“
  - Zusatzzeile, wenn ein Mac freigegeben ist: „Über Linos MacBook Pro geht es weiter, sobald der Mac an ist.“
- **Für die Person, die die Grenze selbst verwaltet:** Text „5 € von 5 € für OpenAI sind verbraucht. Bis du die Grenze anhebst, kannst du schreiben.“ und Knopf „Grenze anheben“ (führt zu Szene 07).
- **Knopf „Gespräch“ oben rechts:** bleibt sichtbar und sieht aus wie immer (rot, nicht ausgegraut), so wie in Szene 06 und 12. Antippen öffnet das Blatt mit dem Grund (Szene 06, Fall a, wenn auch kein Mac erreichbar ist). Ist ein Mac erreichbar, beginnt das Gespräch dort. Regel: Ein Knopf, der reagiert, sieht nie gesperrt aus.
- **Textfeld und Mikrofonknopf:** bleiben wie heute. Sprachnachrichten (T1) gehen weiter; ihre Antwort spricht dann die lokale Stimme statt OpenAI (Kommentar 1). **Annahme:** gilt mit derselben Monatsgrenze.
- **VoiceOver Kasten:** „Monatsgrenze erreicht. 5 Euro von 5 Euro für OpenAI sind verbraucht. Lino kann die Grenze anheben. Bis dahin kannst du schreiben.“
- **Skizze:** iphone-/mac- `05-deckel-erreicht`

![Monatsgrenze erreicht – iPhone hell und dunkel](skizzen/05-deckel-erreicht-iphone.png)

![Monatsgrenze erreicht – Mac hell und dunkel](skizzen/05-deckel-erreicht-mac.png)

### 3.8 Szene 06: Kein Weg verfügbar

- **Name:** Gerade kein Gespräch möglich
- **Ort:** Brain-Bildschirm. Nach Antippen von „Gespräch“ erscheint ein Blatt von unten (iPhone) oder ein Blatt am Fenster (Mac).
- **Gezeichnet wird Fall a.** Die anderen Fälle haben denselben Aufbau mit anderem Wortlaut.

| Fall | Symbol | Überschrift | Text | Knöpfe |
|---|---|---|---|---|
| a) Mac aus und Monatsgrenze erreicht | aufgelegter Hörer im Kreis, grau | „Gerade kein Gespräch möglich“ | „Linos MacBook Pro ist nicht erreichbar, und die Monatsgrenze für OpenAI ist erreicht. Schalte den Mac ein oder schreib dem Brain.“ | „Erneut versuchen“ (Hauptknopf), „Nachricht schreiben“ |
| b) Weg fest auf einen Mac, Mac aus | durchgestrichener Laptop, grau | „Linos MacBook Pro ist nicht erreichbar“ | „Schalte den Mac ein oder wähle einen anderen Weg.“ | „Erneut versuchen“ (Hauptknopf), „Weg ändern“ |
| c) Alle freigegebenen Macs belegt, Monatsgrenze erreicht | Sanduhr, grau | „Gerade kein Gespräch möglich“ | „Alle Macs sind beschäftigt, und die Monatsgrenze für OpenAI ist erreicht. Versuch es gleich noch einmal oder schreib dem Brain.“ | „Erneut versuchen“ (Hauptknopf), „Nachricht schreiben“ |
| d) Ohne Recht „Sprache nutzen“ | Schloss, grau | „Gespräche sind für dich nicht freigeschaltet“ | „Lino kann das in den Freigaben einschalten. Schreiben kannst du dem Brain jederzeit.“ | „Nachricht schreiben“ |
| e) Kein Netz oder Server-Fehler | WLAN mit Ausrufezeichen, grau | „Keine Verbindung“ | „Das Gespräch konnte nicht beginnen. Prüfe dein Netz und versuch es noch einmal.“ | „Erneut versuchen“ (Hauptknopf) |
| f) Mikrofon nicht erlaubt | wie T1 | vorhandene Texte aus T1 (`brain.permission.*`) | – | wie T1 |

- **VoiceOver:** Überschrift und Text werden beim Erscheinen vorgelesen, danach die Knöpfe.
- **Skizze:** iphone-/mac- `06-kein-weg`

![Gerade kein Gespräch möglich – iPhone hell und dunkel](skizzen/06-kein-weg-iphone.png)

![Gerade kein Gespräch möglich – Mac hell und dunkel](skizzen/06-kein-weg-mac.png)

Fall d (ohne Recht „Sprache nutzen“) gezeichnet: Der Knopf „Gespräch“ bleibt sichtbar, das Blatt erklärt, wer freischaltet, und bietet nur „Nachricht schreiben“.

![Ohne Recht – iPhone hell und dunkel](skizzen/12-ohne-recht-iphone.png)

![Ohne Recht – Mac hell und dunkel](skizzen/12-ohne-recht-mac.png)

Fälle b, c und e als Ausschnitt (gleicher Aufbau, Mac mit denselben Texten im Blatt am Fenster):

![Fälle b, c und e – Ausschnitt iPhone hell und dunkel](skizzen/14-kein-weg-faelle-ausschnitt.png)

### 3.9 Szene 07: Einstellungen „Weg und Verbrauch“

- **Name:** Weg und Verbrauch
- **Ort:** Einstellungen, Abschnitt „Sprache“, neuer Unterpunkt „Gespräch“. Erreichbar auch über die Plakette. Mac-App: Einstellungen-Fenster, Reiter „Sprache“.
- **Titel:** „Gespräch“

Abschnitt „Weg“ (eine Auswahl, Häkchen an der gewählten Zeile):

| Zeile | Symbol | Wortlaut | Unterzeile |
|---|---|---|---|
| 1 | Verzweigung | „Automatisch“ | „Über deinen Mac, wenn er an ist. Sonst über OpenAI.“ |
| 2 | Laptop | „Linos MacBook Pro“ | „Kostet nichts. Erreichbar.“ |
| 3 | Bildschirm | „Mac mini Büro“ | „Kostet nichts. Nicht erreichbar, zuletzt vor 2 Stunden.“ |
| 4 | Wolke | „OpenAI“ | „Geht immer. Kostet Geld, siehe Verbrauch.“ |

- Erreichbar: grüner Punkt und das Wort „Erreichbar“. Nicht erreichbar: grauer Punkt und das Wort. Nie nur die Farbe.
- Es stehen nur Macs in der Liste, die für die Person freigegeben sind (6.3, 6.4).
- Fußzeile des Abschnitts: „Der Weg gilt für deine Gespräche auf allen Geräten.“

Abschnitt „Verbrauch in diesem Monat“:

- Balken, gefüllt zu 24 %, darüber groß „1,20 € von 5 €“
- Zeile: „Dezember 2026 · 14 Gespräche · 38 Minuten über OpenAI“
- Zeile: „Ab dem 1.1.2027 zählt der Verbrauch neu.“
- Zeile für alle ohne Verwaltungsrecht: „Die Monatsgrenze legt Lino fest.“
- Zeile für die verwaltende Person statt dessen: „Monatsgrenze“, Wert „5 €“, antippbar. Knopf im Folgebild: „Grenze speichern“.
- Balkenfarbe: Lila wie die Plakette (Normalzustand, deutlich anders als das Fehlerrot), ab 80 % orange mit Warndreieck, bei 100 % rot mit Achteck mit Ausrufezeichen und dem Text „Monatsgrenze erreicht“.

Weitere Zustände dieser Ansicht:

| Zustand | Wortlaut |
|---|---|
| Leer | „Noch kein Verbrauch in diesem Monat.“ Der Balken ist leer, darüber „0,00 € von 5 €“. |
| Laden | „Verbrauch wird geladen …“ mit drehendem Kreis. Der Abschnitt „Weg“ ist schon sichtbar. |
| Fehler | „Der Verbrauch lässt sich gerade nicht laden.“ Knopf „Erneut laden“. |
| Kein Mac freigegeben | Unter „Weg“ steht nur „OpenAI“. Fußzeile: „Für dich ist kein Mac freigegeben. Deine Gespräche laufen über OpenAI.“ |
| Ohne Recht | Statt beider Abschnitte: Symbol Schloss, „Gespräche sind für dich nicht freigeschaltet. Lino kann das in den Freigaben einschalten.“ |
| Speichern des Wegs schlägt fehl | „Der Weg wurde nicht gespeichert. Versuch es noch einmal.“ Die alte Auswahl bleibt markiert. |

- **VoiceOver Zeile 2:** „Linos MacBook Pro. Kostet nichts. Erreichbar. Ausgewählt.“
- **VoiceOver Balken:** „Verbrauch in diesem Monat: 1,20 Euro von 5 Euro.“
- **Skizze:** iphone-/mac- `07-einstellungen-weg`

![Weg und Verbrauch – iPhone hell und dunkel](skizzen/07-einstellungen-weg-iphone.png)

![Weg und Verbrauch – Mac hell und dunkel](skizzen/07-einstellungen-weg-mac.png)

Leer, Laden und Fehler des Verbrauchs als Ausschnitt:

![Verbrauch leer, Laden, Fehler – Ausschnitt iPhone hell und dunkel](skizzen/13-einstellungen-zustaende-ausschnitt.png)

### 3.10 Regeln für alle Szenen

- Ein Ding, ein Wort: „Gespräch“, „Weg“, „Monatsgrenze“, „Verbrauch“. Das Wort „Deckel“ kommt in der Oberfläche nicht vor.
- Der Weg heißt in der Oberfläche wie in Nachtrag 6 „Lokal“ oder „OpenAI“. Beim Weg lokal steht der Name des Macs dabei („Lokal · Linos MacBook Pro“), weil mehrere Macs möglich sind (Nachtrag 8).
- Beträge in Euro mit Komma und geschütztem Leerzeichen: „1,20 €“.
- Zustand immer aus Symbol und Text, nie nur aus Farbe.
- Farben haben je eine Bedeutung: Rot der Marke für Knöpfe und Auswahl (Gespräch, Mikrofon, Häkchen), Lila für das Gespräch selbst (Wellenform, Plakette, Verbrauchsbalken), Orange für die Warnung ab 80 %, Fehlerrot nur für „Monatsgrenze erreicht“. So sieht der Normalzustand nie aus wie der Fehler.
- Kontrast mindestens 4,5 : 1 für Text und 3 : 1 für Symbole, hell und dunkel. Gemessen mit `skizzen/kontrast.mjs` an allen 26 Skizzen: Farbe samt Deckkraft aller Ebenen, gemischt auf den echten Hintergrund. Ergebnis: 99 Stellen, keine unter der Grenze. Schwächster Text ist das Rot der Marke auf grauer Kapsel im Dunkeln mit 4,64 : 1 (Knopf „Gespräch“, „Nachricht schreiben“). Die Zusatzzeile „gesprochen“ in der Sprechblase hat jetzt volle Deckkraft (5,67 : 1 hell, 6,28 : 1 dunkel; vorher 3,83 und 4,28 durch 75 % Deckkraft). Ausgenommen nach WCAG sind nur die wirklich gesperrten Knöpfe „Stumm“ und „Tastatur“ beim Verbinden (Z1). Vollständige Liste im Anhang „Kontrast aller Stellen“.
- Die Anrede bleibt „du“, wie im heutigen Brain-Bildschirm.

### 3.11 Drei Varianten für die Anzeige von Weg und Verbrauch

Szenen 01 bis 07 zeigen Variante A. Zum Vergleich dieselbe Lage wie in Szene 02 (Weg OpenAI, 1,20 € von 5 €) in zwei anderen Formen. Die Wahl ist Frage 5 und läuft als Variantenwahl im Review.

| Variante | So sieht es aus | Vorteil | Nachteil |
|---|---|---|---|
| **A Plakette oben (Empfehlung)** | Kapsel unter dem Titel: Symbol, Weg, Betrag (Szene 02) | Weg und Kosten sind das Erste, was man sieht; eine Stelle für Wechsel und Warnung (Szenen 03, 04); antippbar | Nimmt oben eine Zeile weg |
| B Leiste über den Knöpfen | Weg und „diesen Monat 1,20 € von 5 €“ mit Balken unten | Balken zeigt den Rest auf einen Blick; nah am Daumen | Liegt beim Sprechen außer Sicht; Wechsel-Hinweis oben und Weg unten sind getrennt |
| C Nur Symbol neben der Zeit | Wolke und „OpenAI“ klein, Betrag erst nach Tippen | Ruhigster Bildschirm | Kosten sind nicht sichtbar, obwohl der Weg Geld kostet; kleines Ziel zum Tippen |

![Variante B: Leiste über den Knöpfen – iPhone hell und dunkel](skizzen/08-variante-b-fusszeile-iphone.png)

![Variante B: Leiste über den Knöpfen – Mac hell und dunkel](skizzen/08-variante-b-fusszeile-mac.png)

![Variante C: nur Symbol neben der Zeit – iPhone hell und dunkel](skizzen/09-variante-c-symbol-iphone.png)

![Variante C: nur Symbol neben der Zeit – Mac hell und dunkel](skizzen/09-variante-c-symbol-mac.png)

Begründung der Empfehlung: Nachtrag 6 verlangt, dass die App den Weg zeigt, und beim Weg OpenAI kostet jedes Gespräch Geld. Variante A zeigt beides ohne Tippen an der Stelle, auf die man beim Öffnen schaut, und ist dieselbe Stelle für den Wechsel- und Warnhinweis. Die Mac-App folgt der gewählten Variante; alle drei sind auch für den Mac gezeichnet.

## 4. Messprotokoll für die Probewoche

### 4.1 Grundsätze

- Das Protokoll enthält **keine Inhalte**: kein Wortlaut, keine Projektnamen, keine Kartentitel (ADR 0030).
- Es liegt in zwei Tabellen auf dem Todolino-Server, nicht in Log-Dateien. **Annahme:** Aufbewahrung 90 Tage.
- App, Server und Mac melden ihre Zeitpunkte an den Server. Der Server schreibt die Zeile.
- Jede Person sieht ihre eigenen Zahlen in „Weg und Verbrauch“. Die Auswertung über alle sieht, wer die Kosten trägt (siehe 2.2).

### 4.2 Felder je Gespräch

| Feld | Typ | Einheit | Bedeutung |
|---|---|---|---|
| gespraech_id | Kennung | – | eindeutig je Gespräch |
| nutzer | Kennung | – | Konto der Person |
| geraet | Text | – | iphone oder mac_app, dazu die App-Version |
| netz | Text | – | wlan oder mobil |
| weg_wahl | Text | – | Einstellung der Person: automatisch, mac oder openai |
| weg_start | Text | – | mac oder openai |
| mac | Kennung | – | welcher Mac gesprochen hat, leer bei OpenAI |
| start, ende | Zeitpunkt | – | Beginn und Ende |
| dauer_s | Zahl | s | Dauer des Gesprächs |
| verbindungsaufbau_ms | Zahl | ms | Antippen bis „Ich höre zu“ |
| dauer_mac_s, dauer_openai_s | Zahl | s | Dauer je Weg |
| wortwechsel_anzahl | Zahl | – | Anzahl Wortwechsel |
| unterbrechungen_anzahl | Zahl | – | wie oft die Person dazwischengeredet hat |
| weg_wechsel_anzahl | Zahl | – | Anzahl Wechsel |
| weg_wechsel_grund | Text | – | mac_weg, mac_belegt, grenze_erreicht |
| rueckfrage_antwort | Text | – | ja, nein, knopf_ja, knopf_text, keine (10 s), leer ohne Rückfrage |
| rueckfrage_ms | Zahl | ms | Frage gestellt bis Antwort |
| aussetzer_anzahl | Zahl | – | Lücken im Ton über 200 ms |
| aussetzer_ms | Zahl | ms | Summe der Lücken |
| neu_verbunden_anzahl | Zahl | – | wie oft die Verbindung neu aufgebaut wurde |
| ende_grund | Text | – | person, stille, verbindung, grenze, kein_weg, hoechstdauer, fehler |
| kosten_openai_cent | Zahl | Cent | Kosten des Gesprächs auf dem Weg OpenAI |
| kosten_sofort_cent | Zahl | Cent | Kosten der Sofort-Antworten über den Server (Haiku) |
| kosten_quelle | Text | – | gemessen oder geschaetzt (siehe 4.4) |
| grenze_stand_cent | Zahl | Cent | Monatsverbrauch der Person nach dem Gespräch |
| warnung_gezeigt | ja/nein | – | Warnung ab 80 % in diesem Gespräch gezeigt |

### 4.3 Felder je Wortwechsel

| Feld | Typ | Einheit | Bedeutung |
|---|---|---|---|
| gespraech_id, nr | Kennung, Zahl | – | Gespräch und laufende Nummer |
| weg | Text | – | mac oder openai |
| art | Text | – | lagefrage, auftrag, abgelehnt, abgebrochen, unverstanden |
| sprechdauer_ms | Zahl | ms | wie lange die Person gesprochen hat |
| pause_erkennung_ms | Zahl | ms | Ende des Sprechens bis „Sprechpause erkannt“ |
| sofort_ton_ms | Zahl | ms | Ende des Sprechens bis erster Ton der Sofort-Antwort. Leer, wenn es keine gab. |
| antwort_text_ms | Zahl | ms | Ende des Sprechens bis die Antwort der Sprach-Session beim Server beginnt |
| antwort_ton_ms | Zahl | ms | Ende des Sprechens bis erster Ton der vollen Antwort |
| erster_ton_ms | Zahl | ms | der kleinere Wert aus sofort_ton_ms und antwort_ton_ms |
| antwort_dauer_ms | Zahl | ms | Länge der gesprochenen Antwort |
| unterbrochen | ja/nein | – | Person hat dazwischengeredet |
| unterbrochen_in | Text | – | sofort, warten oder antwort |
| stopp_ms | Zahl | ms | Erkennen des Dazwischenredens bis Stille |
| eingereiht | ja/nein | – | Antwort wurde nach einem späteren Wortwechsel gesprochen |
| aussetzer_anzahl | Zahl | – | Lücken im Ton über 200 ms in diesem Wortwechsel |
| fehler | Text | – | fester Code aus einer Liste, kein freier Text |

Hinweise zur Messung:

- „Ende des Sprechens“ und „erster Ton“ nimmt die App auf ihrer eigenen Uhr. So stören Unterschiede zwischen den Uhren nicht. Wie die App das Ende des Sprechens bestimmt, klärt die Umsetzung.
- „Erster Ton“ ist der Moment, in dem das Gerät den Ton abspielt, nicht der Moment, in dem der Server ihn schickt.
- Der Abschnitt Brain-Antwort ist `antwort_text_ms` minus `pause_erkennung_ms`. Er ist laut Kommentar 1 voraussichtlich der größte Block.

### 4.4 Kosten pro Nutzer: entschieden (Frage 7C8589C6)

Lino (4.12.2026, 07:18, Frage 7C8589C6 auf Karte 044F3620): „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen.“ Die Antwort weicht von allen drei Optionen der Frage ab: Es gibt keinen Zähler je Mac und keine Meldung des Macs über `report_usage`.

- **Wer ruft OpenAI auf:** nur der Server, mit seinem einen Schlüssel (S1). Das gilt für die OpenAI-Stimme der Sprachnachrichten (T1). Für Gespräche über OpenAI Realtime (T2) ist es eine **Annahme (A17)**: Linos Wortlaut nennt „die openai Stimme beziehungsweise API“, nicht ausdrücklich das Gespräch. Damit fällt der Weg „WebRTC direkt von der App zu OpenAI mit kurzlebigem Schlüssel“ aus Nachtrag 4 weg; der Ton geht über den Server, was die Wartezeit etwas verlängern kann (in der Probewoche messen, 4.5).
- **Wer zählt:** der Server, pro Nutzer, aus seinen eigenen Aufrufen. `kosten_openai_cent` je Gespräch stammt aus diesem Zähler, `kosten_quelle` = gemessen. Die Summe je Person und Monat stimmt mit der Anzeige überein.
- **Was die Anzeige „1,20 € von 5 €“ zeigt:** Gespräche und OpenAI-Stimme aus T1 zusammen, eine Grenze je Person. **Annahme (A18):** S1 nennt eine Grenze je Nutzer, Linos Antwort sagt aber nicht ausdrücklich, dass T1 und T2 sich diese Grenze teilen.
- **Folge für T1-4 (044F3620):** Der Zähler je Mac in `todo-runner voice-status` wird überflüssig, weil der Mac OpenAI nicht mehr selbst aufruft. Wie T1-4 das umbaut, entscheidet diese Karte nicht.
- **Folge für T2:** Der Mac ist nur noch für den Weg lokal da. Fällt er aus, braucht der Weg OpenAI ihn nicht (Szene 03). Die Mac-Seite in Nachtrag 7 bleibt unverändert.
- **Server-Deploy** für Zähler und OpenAI-Anbindung macht Lino.

Weitere offene Punkte zu den Kosten, alle **ungeprüft**:

- Preise aus der Recherche: gpt-realtime-mini etwa 2–4 ct je Gesprächsminute, gpt-realtime 5–15 ct (Nachtrag 4). Nicht nachgemessen.
- OpenAI rechnet in Dollar ab, die Grenze steht in Euro (S1). **Annahme:** Der Server rechnet mit einem festen Kurs um, der in den Einstellungen des Servers steht.
- Der Weg Mac kostet 0 Cent. Die Sofort-Antwort über Haiku kostet auch dort Geld und steht in `kosten_sofort_cent`. **Annahme:** Sie zählt nicht auf die Monatsgrenze für OpenAI, sondern zum Verbrauch der Server-Anbindung (Karte A3402FAD). Linos Antwort zu 7C8589C6 betrifft nur OpenAI.

### 4.5 Auswertung in der Probewoche

Ablauf und Bericht stehen auf T3 (18C85554). T2 liefert die Zahlen so, dass dieser Bericht sie ohne Nacharbeit lesen kann: ein Abruf als Tabelle (CSV) je Zeitraum.

| Kennzahl | Berechnung | Ziel |
|---|---|---|
| Erster Ton, Median und 90. Perzentil | über `erster_ton_ms` aller Wortwechsel, getrennt nach Weg | Median höchstens 2 s, 90. Perzentil höchstens 3 s (**Annahme** zur Auslegung von „2–3 s“) |
| Volle Antwort bei Lagefragen, Median und 90. Perzentil | über `antwort_ton_ms`, nur `art` = lagefrage, getrennt nach Weg | wird berichtet, Zielwert legt Lino nach der Probewoche fest |
| Anteile der Abschnitte | Median von `pause_erkennung_ms`, Brain-Antwort, Rest bis zum Ton | zeigt, wo die Zeit bleibt |
| Anteil Gespräche je Weg | Gespräche und Minuten je `weg_start`, dazu Anteil mit Wechsel | Grundlage für den Standardweg |
| Kosten je Nutzer und Weg | Summe `kosten_openai_cent` und `kosten_sofort_cent` je Person, dazu Cent je Minute | gegen 5 € im Monat (S1) |
| Aussetzer je Stunde | `aussetzer_anzahl` geteilt durch Gesprächsstunden, getrennt nach Weg und Netz | wird berichtet |
| Dazwischenreden | Anteil unterbrochener Antworten, Median `stopp_ms` | Stopp höchstens 300 ms |
| Abbrüche | Anteil Gespräche mit `ende_grund` verbindung, fehler oder kein_weg | wird berichtet |
| Rückfrage Weg | Anteil `rueckfrage_antwort` ja, nein und keine; Median `rueckfrage_ms` | wird berichtet; zeigt, ob die Rückfrage stört |

**Wichtige Annahme zum Ziel:** Kommentar 1 nennt 2–3 s „bis zum ersten gehörten Wort“. Dieses Konzept zählt dafür den ersten Ton überhaupt, also auch die Sofort-Antwort. Die Zeit bis zur vollen Antwort wird getrennt berichtet. Sieht Lino das anders, ändert sich nur die Auswertung, nicht das Protokoll.

## 5. Abgrenzung

- **T1 (044F3620):** Sprachnachrichten mit Halten und Sprechen bleiben unverändert. T2 nutzt denselben Kanal, dieselbe Einwilligung und dieselben Antwortarten.
- **T3 (18C85554):** Das Brain ruft an, das iPhone klingelt, Anrufliste, Rückruf, Schwelle und Nachtruhe. Nicht hier. T3 nutzt den Gesprächsbildschirm aus T2.
- **Chat-Konzept (8085EBED):** Nennt eine gemeinsame Basis mit T2. Dieses Konzept nimmt davon nichts vorweg, auch nicht das Teilen des Verlaufs.
- **Berechtigungen (C10D41E1, Umsetzungskarte 4504D313):** Recht, Weg und Grenze werden dort umgesetzt. Hier steht nur, wie die App sie zeigt.
- **Hörtest (Nachträge 5 und 6):** Welcher Weg Standard wird, entscheidet Lino nach Gehör. Nicht hier.
- **Umsetzung danach:** Übertragung des Tons, Erkennen der Sprechpausen, Unterdrücken des eigenen Echos, Vergabe des Macs, Tests zuerst rot. Nicht hier.

## 6. Entscheidungen von Lino

Fragen 1 bis 4 hat Lino am 4.12.2026 um 07:13 beantwortet, die Kostenfrage 7C8589C6 (Karte 044F3620) um 07:18. Die Antworten sind oben eingearbeitet. Offen ist nur noch Frage 5.

| Frage | Antwort von Lino (wörtlich) | Eingearbeitet in |
|---|---|---|
| 1 Dazwischenreden (76E4FBCB) | „Einreihen, nur ein Stoppwort („Stopp“, „Vergiss das“) bricht ab (Empfehlung)“ | 1.4, Kurzfassung |
| 2 Kanal #brain (083B3FA9) | „Voller Wortlaut, eingeklappt unter einer Kopfzeile je Gespräch (Empfehlung)“ | 2.1 |
| 3 Mac fällt im Gespräch aus (1C8F7749) | „Nachfragen: „Dein Mac ist weg. Über OpenAI weiter?““ | Z7, 1.3, 1.5, 1.6, 2.1, Szene 03, 4.2 |
| 4 Kubus-Thema über OpenAI (E34C6945) | „Patientendaten liegen ja nicht in Todolino. Kann also normal weiter laufen“ | Vorgaben, 1.5, 2.3, 2.4, 4.3 |
| Kosten der OpenAI-Stimme (7C8589C6, Karte 044F3620) | „Die openai Stimme beziehungsweise API soll direkt vom Server angesprochen werden. Der Mac muss da also nichts zählen“ | Vorgaben, Kurzfassung, 3.4, 4.4 |

Auch 7C8589C6 weicht von allen Optionen ab: Der Server ruft OpenAI selbst auf, es gibt keinen Zähler je Mac. Frage 3 weicht von der Empfehlung ab (die war: von selbst mit Ansage). Nachtrag 6 („wechselt automatisch“) gilt damit für die Wahl beim Beginnen; mitten im Gespräch wird gefragt.

### Frage 5 (offen): Wie zeigt die App Weg und Verbrauch im Gespräch?

Wird im Review als Variantenwahl gestellt (Bilder in 3.11 und Szene 02).

- **A Plakette oben (Empfehlung).** Weg und Kosten sofort sichtbar, eine Stelle für Wechsel und Warnung.
- B Leiste mit Balken über den Knöpfen. Rest auf einen Blick, aber beim Sprechen außer Sicht.
- C Nur Symbol neben der Zeit, Betrag erst beim Tippen. Ruhig, aber die Kosten sind versteckt.

## Anhang: Annahmen in diesem Konzept

| Nr. | Annahme | Wo |
|---|---|---|
| A1 | Zeiten: 8 s Verbinden, 20 s Stille, 8 s Zwischensatz, 60 s Warten, 10 s Wiederverbinden, 30 Minuten Höchstdauer | 1.2, 1.5 |
| A2 | Auf dem Weg OpenAI spricht die Sprech-Seite die Sofort-Antwort selbst, auf dem Weg Mac kommt sie von Haiku | 1.2 |
| A3 | Dazwischenreden zählt ab 0,3 s Sprache. Die Stimme stoppt in höchstens 0,3 s. | 1.4 |
| A4 | Die Sprach-Session bleibt erreichbar, auch wenn der sprechende Mac ausfällt | 1.5 |
| A5 | Die Monatsgrenze darf um die laufende Antwort überschritten werden, höchstens 30 s | 1.5 |
| A6 | Der Text der Person kommt auf beiden Wegen aus derselben Erkennung | 2.1 |
| A7 | Wer die Kosten trägt, sieht Zahlen je Person, aber keine Inhalte | 2.2, 4.1 |
| A8 | Sprachnachrichten (T1) gehen nach Erreichen der Grenze weiter; ihre Antwort kommt dann mit der lokalen Stimme (Kommentar 1) | 3.7 |
| A9 | Der Verbrauch in der Plakette wird nach jedem Wortwechsel erneuert | 3.4 |
| A10 | Das Protokoll wird 90 Tage aufbewahrt | 4.1 |
| A11 | Die Sofort-Antwort über Haiku zählt nicht auf die Monatsgrenze für OpenAI | 4.4 |
| A12 | Umrechnung Dollar in Euro mit festem Kurs auf dem Server | 4.4 |
| A13 | Das Ziel 2–3 s meint den ersten Ton überhaupt, die Sofort-Antwort zählt mit | 4.5 |
| A14 | Preise und Wartezeiten aus den Nachträgen 4 und 5 sind Recherche und ungeprüft | 4.4 |
| A15 | Die Rückfrage beim Ausfall des Macs spricht die Systemstimme des Geräts; ohne Antwort endet sie nach 10 s | 1.5, 3.5 |
| A16 | Der Wechsel von OpenAI auf einen freien Mac (Grenze erreicht) läuft ohne Rückfrage, weil er nichts kostet | 1.5, 3.5 |
| A17 | Gespräche über OpenAI Realtime laufen über den Server, nicht direkt von der App (WebRTC mit kurzlebigem Schlüssel aus Nachtrag 4 entfällt) | Vorgaben, 4.4 |
| A18 | OpenAI-Stimme (T1) und Gespräche (T2) teilen sich eine Monatsgrenze je Person | 3.4, 4.4 |

## Anhang: Symbole für die Umsetzung

Im Text stehen die Symbole mit deutschem Namen. Für die Umsetzung die Namen der SF Symbols:

| Im Text | SF Symbol |
|---|---|
| Achteck mit Ausrufezeichen | `exclamationmark.octagon.fill` |
| Bildschirm | `desktopcomputer` |
| Häkchen | `checkmark` |
| Hörer | `phone.fill` |
| Laptop | `laptopcomputer` |
| Lautsprecher | `speaker.wave.2.fill` |
| Pfeil nach rechts | `chevron.right` |
| Sanduhr | `hourglass` |
| Schloss | `lock.fill` |
| Tastatur | `keyboard` |
| Verzweigung | `arrow.triangle.branch` |
| WLAN mit Ausrufezeichen | `wifi.exclamationmark` |
| Warndreieck | `exclamationmark.triangle.fill` |
| Wellenform | `waveform` |
| Wolke | `cloud` |
| aufgelegter Hörer | `phone.down.fill` |
| aufgelegter Hörer im Kreis | `phone.down.circle.fill` |
| drei Punkte | `ellipsis` |
| durchgestrichener Laptop | `laptopcomputer.slash` |
| durchgestrichenes Mikrofon | `mic.slash.fill` |
| zwei Pfeile | `arrow.triangle.swap` |

## Anhang: Kontrast aller Stellen

Gemessen mit `node docs/telefon-t2/skizzen/kontrast.mjs` an den HTML-Vorlagen aller Skizzen (Stand dieses PDFs). Je Stelle der schwächste Wert über alle Skizzen. Nötig: 4,5 : 1 für Text, 3 : 1 für Symbole und großen Text. Die Liste liegt auch als `skizzen/kontrast.md` im Repo.

<!-- einfuegen: skizzen/kontrast.md -->
