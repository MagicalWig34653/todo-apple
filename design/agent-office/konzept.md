# Agenten-Büro am Mac und in der PWA (Karte 7BBD6482)

Konzept, noch nichts gebaut. Lino 22.12.: „Mach das als Fenster auf meinem Mac. Zukünftig in die Todolino Runner App eingebaut“.
„Runner-App“ meint hier das beschlossene Paar aus CE056BDA: Menüleiste „Todolino Wächter“ und die Seite „Dieser Mac“ in der Todolino-Mac-App.
Lino 22.12., Review zum ersten Entwurf: „Agentenbüro Ansicht gefällt gefällt mir sehr gut, kann auch gerne in die Todolino PWA.“ Die Ansicht am Mac bleibt, wie sie war.

## Was du bekommst

- **Am Mac** wie im ersten Entwurf: ein Fenster „Agenten-Büro“. Jeder Agent ist eine Figur mit **Name, Projekt und Karte**, Claude und Codex gleich.
- **Neu in der PWA** (Rechner und Handy): dasselbe Büro auf der Seite **„Plätze“**, dort anstelle der Kacheln. Kontingent und Hinweis darüber bleiben.
- Genau ein Platz in der PWA: „Jetzt“ bleibt, wie es ist, kein neuer Menüpunkt. Werden „Jetzt“ und „Plätze“ später zusammengelegt (eigene Karte), zieht das Büro mit.
- Je Projekt eine Tischgruppe. Freie Agenten stehen in der Pausenecke.
- Ein Klick oder Tipp auf eine Figur zeigt, was sie tut, und öffnet die Karte oder ihren Chat.
- Nur zum Ansehen: keine Büro-Möbel zum Umbauen, kein Terminal, keine Musik.

## Deine fünf Entscheidungen

| Frage | Vorschlag (empfohlen) | Andere Möglichkeit |
| --- | --- | --- |
| **1. PWA: Büro statt Kacheln?** | „Plätze“ zeigt nur noch das Büro. Alles aus den Kacheln steht beim Tipp auf die Figur (Seiten 2 bis 4). | Umschalter „Büro / Kacheln“ auf „Plätze“: die Kacheln bleiben, dafür dieselben Angaben zweimal. |
| **2. Wo wohnt das Büro am Mac?** | Eigenes Fenster, erreichbar aus der Menüleiste und von „Dieser Mac“ (Seite 7). | Fünfter Reiter „Büro“ auf „Dieser Mac“, kein eigenes Fenster. |
| **3. Was wird aus „Plätze“ in der Mac-App?** | Die Agenten zeigt die App nur im Büro-Fenster; „Plätze“ bekommt dort keine Agentenliste, nur Sofort-Platz, Warteschlange und Aufträge ans Brain (Seite 8). | „Plätze“ in der Mac-App sieht aus wie in der PWA, mit dem Büro darin, kein eigenes Fenster. Dann entfällt Frage 2. |
| **4. Wie frisch muss es sein?** | Aus der Meldung, die Todolino schon bekommt: höchstens 10 Minuten alt, bei Start und Ende eines Auftrags sofort. Kein neuer Prozess. | Zusätzlich liest dein Mac die Mitschriften der Agenten: am Mac sekundengenau, dafür ein neuer Teil. Die PWA hätte davon nichts. |
| **5. Was ist „Thread“?** | Der Chat der Karte in Todolino, geht am Mac und am Handy. | Die Unterhaltung des Agenten in T3 Code. Dafür muss zusätzlich gemeldet werden, welche das ist, und vom Handy aus geht es meist nicht. |

## Heute und neu

| | Heute (Pixel Agents) | Neu |
| --- | --- | --- |
| Wer ist das? | Figuren ohne Projekt und Karte im Bild | Name, Projekt und Karte stehen dabei |
| Codex | nicht dabei | dabei |
| Klick auf eine Figur | führt nicht zu Todolino | öffnet Karte oder Chat |
| Läuft über | eigenen Dienst, der alle Claude-Mitschriften liest | Todolino selbst |

Dein jetziges Fenster bleibt unverändert, bis du es selbst nicht mehr brauchst.

## Woher die Angaben kommen

- **PWA:** aus derselben Meldung des Brain, aus der heute die Kacheln in „Plätze“ entstehen. Dein Browser holt sie vom Todolino-Server und lädt von selbst neu. Nur dein Konto sieht sie.
- **Mac:** dieselbe Meldung. Darum zeigen Mac und PWA dieselben Figuren.
- **Aufträge, die du aus Todolino gestartet hast:** kennt der Server schon, samt letzten Schritten.
- **Eigene Sitzungen von Hand:** erscheinen, sobald sie eine Karte übernommen haben.
- **Neu nötig:** Die Meldung sagt heute nur belegt, frei oder gesperrt. Für „wartet“ mit Grund und „Gerade: …“ muss das Brain zwei kurze Angaben mehr melden: worauf der Agent wartet und was er gerade tut.
- „hängt“ heißt: seit 20 Minuten kein Lebenszeichen (Vorschlag).
- Es werden **keine Hooks** in deine Claude-Einstellungen geschrieben, und die Statuszeile bleibt, wie sie ist.

## Lizenzen

Geprüft am 22.12.2026 an Pixel Agents 1.7.0.

| Teil | Lizenz und Herkunft | Verwenden? |
| --- | --- | --- |
| Programm von Pixel Agents | MIT, Pablo De Lucca | Wir übernehmen keinen Code. Falls doch, liegt der MIT-Text in der App bei. |
| Figuren (Körper, Haare, Kleidung) | laut Pixel Agents „based on“ MetroCity von JIK-A-4; MetroCity ist CC0 (frei, auch ohne Nennung) | Ja, aber direkt aus dem Original-Paket MetroCity. JIK-A-4 nennen wir trotzdem. |
| Möbel, Böden, Wände, Teppiche, Haustiere | keine Angabe zur Herkunft gefunden | Nein. Wir zeichnen Tische, Bildschirm und Boden selbst. |

Die Figuren in diesen Entwürfen stammen noch aus der installierten Pixel-Agents-Fassung. Ob jede Kleidungs-Grafik dort aus MetroCity kommt, ist nicht belegt; beim Bau kommen nur Teile aus dem Original hinein.

Quellen: [MetroCity](https://jik-a-4.itch.io/metrocity-free-topdown-character-pack) (Lizenzangabe auf der Seite; die Textdatei im Download wurde nicht geöffnet), [Pixel Agents](https://github.com/pixel-agents-hq/pixel-agents).

## Nicht dabei

- Büro umbauen, Figuren gestalten, Terminals, Agenten starten oder anhalten, Ton.
- Die iPhone- und iPad-App: „Plätze“ kommt dort wie geplant als Liste. Am Handy siehst du das Büro in der PWA.

## Bedienung

- Viele Agenten: Die Tischgruppen brechen um, die Seite scrollt. Am Handy stehen sie untereinander; die vier Kontingent-Felder rücken dort zu zweit nebeneinander, damit das Büro früher beginnt.
- PWA: Der leere Sofort-Platz steht als Zeile über dem Büro; läuft dort ein Auftrag, sitzt die Figur „Sofort“ am Tisch ihres Projekts. Eine überfällige Frist steht wie bei den Kacheln rot an der Figur. Am Handy öffnet der Tipp die Angaben als Blatt von unten.
- Bewegung: Figuren tippen und wechseln den Platz. Mit „Bewegung reduzieren“ stehen sie still. Jeder Zustand hat zusätzlich ein Wort, nie nur eine Farbe.
- Klick: Name, Projekt, Karte und was gerade passiert, dazu Auftrag, Lebenszeichen, Frist und Marke, soweit gemeldet; bei „wartet“ und „hängt“ der Grund. Ohne Karte (frei, gesperrt, Auftrag ohne Karte) gibt es keine Knöpfe.
- Bedienung ohne Maus: Jede Figur ist mit Tab erreichbar und wird mit Name, Projekt, Karte und Zustand vorgelesen.
