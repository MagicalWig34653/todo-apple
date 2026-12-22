# Agenten-Büro in der Runner-App (Karte 7BBD6482)

Konzept, noch nichts gebaut. Lino 22.12.: „Mach das als Fenster auf meinem Mac. Zukünftig in die Todolino Runner App eingebaut“.
„Runner-App“ meint hier das beschlossene Paar aus CE056BDA: Menüleiste „Todolino Wächter“ und die Seite „Dieser Mac“ in der Todolino-Mac-App.

## Was du bekommst

- Ein Mac-Fenster „Agenten-Büro“. Jeder Agent ist eine Figur mit **Name, Projekt und Karte**, Claude und Codex gleich.
- Je Projekt eine Tischgruppe. Freie Agenten stehen in der Pausenecke.
- Hängt ein Agent, zeigen Menüleiste und „Dieser Mac“ gelb „Achtung“ statt „Alles läuft“.
- Ein Klick auf eine Figur zeigt, was sie gerade tut, und öffnet die Karte oder ihren Chat.
- Nur zum Ansehen: keine Büro-Möbel zum Umbauen, kein Terminal, keine Musik.

## Deine vier Entscheidungen

| Frage | Vorschlag (empfohlen) | Andere Möglichkeit |
| --- | --- | --- |
| **1. Wo wohnt das Büro?** | Eigenes Fenster, erreichbar aus der Menüleiste und von „Dieser Mac“ (Seite 7). | Fünfter Reiter „Büro“ auf „Dieser Mac“, kein eigenes Fenster. |
| **2. Wie frisch muss es sein?** | Aus der Meldung, die Todolino schon bekommt: höchstens 10 Minuten alt, bei Start und Ende eines Auftrags sofort. Kein neuer Prozess. | Zusätzlich liest dein Mac selbst die Mitschriften der Agenten: sekundengenau und auch Sitzungen ohne Karte, dafür ein neuer Teil, der alle Mitschriften liest. |
| **3. Was ist „Thread“?** | Der Chat der Karte in Todolino. | Die Unterhaltung des Agenten in T3 Code. Dafür muss zusätzlich gemeldet werden, welche das ist. |
| **4. Was wird aus „Plätze“ am Mac?** | Die Agenten zeigt am Mac nur das Büro. Die schon geplante Ansicht „Plätze“ bekommt dort keine Agentenliste, nur Sofort-Platz, Warteschlange und Aufträge ans Brain (Seite 8). iPhone und iPad bekommen „Plätze“ wie geplant. | Kein eigenes Fenster: Das Büro ist ein Umschalter „Liste / Büro“ in „Plätze“. Dann entfällt Frage 1. |

## Heute und neu

| | Heute (Pixel Agents) | Neu |
| --- | --- | --- |
| Wer ist das? | Figuren ohne Projekt und Karte im Bild | Name, Projekt und Karte stehen dabei |
| Codex | nicht dabei | dabei |
| Klick auf eine Figur | führt nicht zu Todolino | öffnet Karte oder Chat |
| Läuft über | eigenen Dienst, der alle Claude-Mitschriften liest | Todolino selbst |

Dein jetziges Fenster bleibt unverändert, bis du es selbst nicht mehr brauchst.

## Woher die Angaben kommen

- **Vom Brain:** dieselbe Meldung, aus der die Web-App ihre „Plätze“ zeigt. Der leere Sofort-Platz ist kein Agent und steht nicht im Büro; läuft dort ein Auftrag, sitzt eine Figur „Sofort“ am Tisch. Die Meldung kennt je Platz Claude oder Codex, Projekt, Karte, Zustand und letztes Lebenszeichen.
- **Von deinem Runner:** Aufträge, die du aus Todolino auf diesem Mac gestartet hast, mit ihren letzten Schritten.
- **Eigene Sitzungen von Hand:** erscheinen, sobald sie eine Karte übernommen haben.
- Der Runner allein reicht nicht: Er kennt nur seine eigenen Aufträge, das Büro wäre meist fast leer.
- Es werden **keine Hooks** in deine Claude-Einstellungen geschrieben, und die Statuszeile bleibt, wie sie ist.
- Die Web-App bekommt kein Büro. Das Büro ist die Bild-Ansicht am Mac; zur Liste „Plätze“ in der Mac-App siehe Entscheidung 4. Dass die Web-App „Plätze“ und „Jetzt“ zusammenlegt, ist eine eigene Karte und ändert hier nichts.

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
- iPhone und iPad.

## Bedienung

- Viele Agenten: Die Tischgruppen umbrechen, das Fenster scrollt. Im schmalen Fenster stehen sie untereinander.
- Bewegung: Figuren tippen und wechseln den Platz. Mit „Bewegung reduzieren“ stehen sie still. Jeder Zustand hat zusätzlich ein Wort, nie nur eine Farbe.
- Klick: Name, Projekt, Karte und was gerade passiert; bei „wartet“ und „hängt“ der Grund. Ohne Karte (frei, gesperrt, Auftrag ohne Karte) gibt es keine Knöpfe.
- Bedienung ohne Maus: Jede Figur ist mit Tab erreichbar und wird mit Name, Projekt, Karte und Zustand vorgelesen.
