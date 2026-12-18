# „Dieser Mac“ einrichten

Damit dein Mac Aufträge annimmt, braucht er neben der Todolino-App zwei kleine Programme:

- **„Todolino Wächter“**, das Symbol oben in der Menüleiste. Die App spricht darüber mit dem Runner.
- den **Runner**, er führt die Aufträge aus. Den Wächter gibt es mit eingebautem Runner: Den Runner installierst du in der App mit einem Klick.

Den Wächter musst du heute noch einmal über das Programm „Terminal“ installieren. Runner, Koppeln und Ordner freigeben machst du danach in der App.

**Wichtig:** „Todolino Wächter“ gibt es noch nicht zum Herunterladen. Bauen kann sie heute nur das Entwicklerteam von Todolino, weil ihr Quellcode nicht öffentlich ist und sie mit demselben Team signiert sein muss wie die App. Gehörst du nicht dazu, kann die Seite „Dieser Mac“ deinen Mac noch nicht einrichten.

## Vorbereiten

1. **Xcode** (26 oder neuer) aus dem App Store laden und einmal öffnen.
2. **Claude Code** installieren und anmelden: [claude.com/claude-code](https://claude.com/claude-code).
3. **Terminal** öffnen: ⌘ + Leertaste, „Terminal“ tippen, Eingabetaste.

So gibst du die Befehle ein: Block kopieren (Symbol rechts oben am Block), ins Terminal einfügen, Eingabetaste drücken und warten, bis wieder eine leere Eingabezeile erscheint.

## Todolino Wächter installieren

Nur für das Entwicklerteam (siehe oben). Läuft schon eine ältere Version, beende sie zuerst: Symbol in der Menüleiste anklicken › „Beenden“.

Einmalig [Homebrew](https://brew.sh) und XcodeGen installieren (`brew install xcodegen`). Dann beide Ordner nebeneinander holen (der Runner kommt aus `todo`):

```sh
mkdir -p ~/todolino-setup && cd ~/todolino-setup
git clone https://github.com/MagicalWig34653/todo-apple.git todo
git clone https://github.com/MagicalWig34653/todolino-waechter.git
cp todolino-waechter/Config/Signing.local.xcconfig.example todolino-waechter/Config/Signing.local.xcconfig
open -e todolino-waechter/Config/Signing.local.xcconfig
```

Im Textfenster statt `XXXXXXXXXX` die Team-ID eintragen, mit der auch die Todolino-App signiert ist, und speichern. Dann:

```sh
cd ~/todolino-setup/todo && git pull
cd ~/todolino-setup/todolino-waechter && git pull
xcodegen generate
xcodebuild -project TodolinoWaechter.xcodeproj -scheme TodolinoWaechter -configuration Release -derivedDataPath /tmp/waechter-dd build
rm -rf "/Applications/Todolino Waechter.app"
cp -R "/tmp/waechter-dd/Build/Products/Release/Todolino Waechter.app" /Applications/
open "/Applications/Todolino Waechter.app"
```

Der Bau dauert beim ersten Mal einige Minuten. Sind die Ordner schon da, reicht der zweite Block.

## Runner installieren

In der Todolino-App die Seite **Dieser Mac** öffnen und **„Runner installieren“** anklicken. Mehr ist nicht zu tun.

Erscheint statt des Knopfs nur „Der Runner hat ein Problem“, ist dein Wächter ohne eingebauten Runner gebaut oder älter: Installiere ihn neu (oben). Fehlt dem Runner etwas anderes, zeigt dir dieser Befehl im Terminal, was:

```sh
~/.local/bin/todo-runner doctor
```

Fragt macOS, ob `todo-runner` den Schlüsselbund verwenden darf: Mac-Passwort eingeben und **„Immer erlauben“** wählen.

## Danach: in der Todolino-App

1. Seite **Dieser Mac** öffnen. Sie prüft alle 5 Sekunden neu.
2. **„Runner installieren“** anklicken (siehe oben).
3. **„Mac koppeln“** anklicken.
4. **„Ordner wählen …“** anklicken, den Ordner deines Projekts und das Todolino-Projekt auswählen, dann **„Ordner freigeben“**.
5. Fertig: Aufträge an diesen Mac werden jetzt angenommen.

Mehr Hintergrund für Entwickler: [RUNNER.md](RUNNER.md).
