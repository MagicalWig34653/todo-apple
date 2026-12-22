# Agenten-Büro am Mac und in der PWA (Karte 7BBD6482)

Konzept, noch nichts gebaut. Lino 22.12.: „Mach das als Fenster auf meinem Mac. Zukünftig in die Todolino Runner App eingebaut“.
„Runner-App“ meint hier das beschlossene Paar aus CE056BDA: Menüleiste „Todolino Wächter“ und die Seite „Dieser Mac“ in der Todolino-Mac-App.
Lino 22.12., Review zum ersten Entwurf: „Agentenbüro Ansicht gefällt gefällt mir sehr gut, kann auch gerne in die Todolino PWA.“ Die Ansicht am Mac bleibt, wie sie war.

## Was du bekommst

- **Am Mac** wie im ersten Entwurf: ein Fenster „Agenten-Büro“. Jeder Agent ist eine Figur mit **Name, Projekt und Karte**, Claude und Codex gleich.
- **Neu in der PWA** (Rechner und Handy): dasselbe Büro in **„Pipeline“** (Für dich → Pipeline), mit einem Umschalter **„Ablauf / Büro“**. Dort steht seit dem 12.12., wer woran arbeitet, wartet oder hängt. Man sieht immer nur eines von beiden, nichts steht doppelt.
- **„Plätze“ bleibt für dich, wie es ist:** belegt oder frei, Kontingent, „Sichtbar für … Ändern“, der Sofort-Platz mit „Karte wählen“ und „Zurücknehmen“, der Knopf „Pipeline“.
- **Team-Mitglieder**, mit denen du Plätze teilst, sehen die Arbeit nur auf „Plätze“. Dort ersetzt das Büro ihre Kacheln (Seite 3).
- Kein neuer Menüpunkt, „Jetzt“ bleibt unverändert.
- Je Projekt eine Tischgruppe. Freie Agenten stehen in der Pausenecke.
- Ein Klick oder Tipp auf eine Figur zeigt, was sie tut, und öffnet die Karte oder ihren Chat.
- Nur zum Ansehen: keine Büro-Möbel zum Umbauen, kein Terminal, keine Musik.

## Deine fünf Entscheidungen

| Frage | Vorschlag (empfohlen) | Andere Möglichkeit |
| --- | --- | --- |
| **1. Wohin in der PWA?** | In „Pipeline“ mit Umschalter „Ablauf / Büro“. „Plätze“ bleibt für dich, wie es ist (Seiten 2 bis 4). | Auf „Plätze“ statt der Kacheln, nur mit Name, Projekt und belegt oder frei. Karte und Tätigkeit bleiben in „Pipeline“. |
| **2. Wo wohnt das Büro am Mac?** | Eigenes Fenster, erreichbar aus der Menüleiste und von „Dieser Mac“ (Seite 7). | Fünfter Reiter „Büro“ auf „Dieser Mac“, kein eigenes Fenster. |
| **3. Was wird aus „Plätze“ in der Mac-App?** | Wie in der PWA: belegt oder frei, Kontingent, Sofort-Platz. Wer woran arbeitet, steht nur im Büro-Fenster (Seite 8). | Das Büro steckt in „Plätze“, kein eigenes Fenster. Dann entfällt Frage 2. |
| **4. Wie frisch muss es sein?** | Aus der Meldung, die Todolino schon bekommt: höchstens 10 Minuten alt, bei Start und Ende eines Auftrags sofort. Kein neuer Prozess. | Zusätzlich liest dein Mac die Mitschriften der Agenten: am Mac sekundengenau und mit deinen Sitzungen von Hand, dafür ein neuer Teil. Die PWA hätte davon nichts. |
| **5. Was ist „Thread“?** | Der Chat der Karte in Todolino, geht am Mac und am Handy. | Die Unterhaltung des Agenten in T3 Code. Dafür muss zusätzlich gemeldet werden, welche das ist, und vom Handy aus geht es meist nicht. |

## Heute und neu

| | Heute (Pixel Agents) | Neu |
| --- | --- | --- |
| Wer ist das? | Figuren ohne Projekt und Karte im Bild | Name, Projekt und Karte stehen dabei |
| Codex | nicht dabei | dabei |
| Sitzungen, die du von Hand startest | dabei | fehlen, nur Aufträge |
| Klick auf eine Figur | führt nicht zu Todolino | öffnet Karte oder Chat |
| Läuft über | eigenen Dienst, der alle Claude-Mitschriften liest | Todolino selbst |

Dein jetziges Fenster bleibt unverändert, bis du es selbst nicht mehr brauchst.

## Woher die Angaben kommen

- **PWA:** aus derselben Meldung des Brain wie „Pipeline“ und „Plätze“. Dein Browser holt sie vom Todolino-Server und lädt von selbst neu.
- **Wer sieht was:** Du siehst alles. Team-Mitglieder mit Freigabe sehen bei Projekten, die sie lesen dürfen, Karte und Tätigkeit, sonst nur „belegt“ unter „Anderes Projekt“. Kontingent sehen sie nicht.
- **Mac:** dieselbe Meldung, also dieselben Figuren wie in der PWA.
- **Schon heute gemeldet:** arbeitet, wartet oder hängt, ein Satz zur Tätigkeit und die letzten Schritte. Das Büro übernimmt dieses Urteil, keine eigene Regel.
- **Noch nicht gemeldet:** die genaue Frage, auf deren Antwort ein Agent wartet. Heute kommt nur, worauf er wartet (zum Beispiel auf dich oder auf eine Prüfung).
- **Nur Aufträge:** Ins Büro kommt, was das Brain als Auftrag führt. Sitzungen, die du selbst von Hand startest, fehlen, wie heute auf „Plätze“.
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

- Viele Agenten: Die Tischgruppen brechen um, die Seite scrollt. Am Handy stehen sie untereinander.
- PWA: Kopf, Zahlen, Projektfilter, Suche und „Wartet auf mich“ aus „Pipeline“ gelten auch im Büro. Stationen ohne Platz (Bereit, Test, Abnahme …) zeigt nur der „Ablauf“. Eine überfällige Frist steht rot an der Figur. Am Handy öffnet der Tipp die Angaben als Blatt von unten.
- Eine Figur steht für einen Auftrag, nicht für eine feste Person. Ihr Aussehen bleibt beim Auftrag, auch wenn sich die Platznummer ändert.
- Bewegung: Figuren tippen und wechseln den Platz. Mit „Bewegung reduzieren“ stehen sie still. Jeder Zustand hat zusätzlich ein Wort, nie nur eine Farbe.
- Klick: Name, Projekt, Karte und was gerade passiert, dazu Lebenszeichen und Frist, soweit gemeldet; bei „wartet“ und „hängt“ der Grund. Ohne Karte (frei, gesperrt, Auftrag ohne Karte) gibt es keine Knöpfe.
- Bedienung ohne Maus: Jede Figur ist mit Tab erreichbar und wird mit Name, Projekt, Karte und Zustand vorgelesen.
