# „Dieser Mac“ einrichten

Damit dein Mac Aufträge annimmt, braucht er neben der Todolino-App zwei kleine Programme:

- den **Runner**, er führt die Aufträge aus,
- **„Todolino Wächter“**, das Symbol oben in der Menüleiste. Die App spricht darüber mit dem Runner.

Beide sind noch nicht in der App enthalten. Du installierst sie einmal über das Programm „Terminal“. Koppeln und Ordner freigeben machst du danach in der App.

**Wichtig:** „Todolino Wächter“ gibt es noch nicht zum Herunterladen. Bauen kann sie heute nur das Entwicklerteam von Todolino, weil ihr Quellcode nicht öffentlich ist und sie mit demselben Team signiert sein muss wie die App. Gehörst du nicht dazu, kann die Seite „Dieser Mac“ deinen Mac noch nicht einrichten.

## Vorbereiten

1. **Xcode** (26 oder neuer) aus dem App Store laden und einmal öffnen.
2. **Claude Code** installieren und anmelden: [claude.com/claude-code](https://claude.com/claude-code).
3. **Terminal** öffnen: ⌘ + Leertaste, „Terminal“ tippen, Eingabetaste.

So gibst du die Befehle ein: Block kopieren (Symbol rechts oben am Block), ins Terminal einfügen, Eingabetaste drücken und warten, bis wieder eine leere Eingabezeile erscheint.

## Runner installieren

```sh
rm -rf ~/todolino-setup
git clone --depth 1 https://github.com/MagicalWig34653/todo-apple.git ~/todolino-setup
swift build -c release --package-path ~/todolino-setup/TodoRunner
mkdir -p ~/.local/bin
rm -f ~/.local/bin/todo-runner
cp ~/todolino-setup/TodoRunner/.build/release/todo-runner ~/.local/bin/todo-runner
~/.local/bin/todo-runner status
```

Der Bau dauert beim ersten Mal einige Minuten. Antwortet der letzte Befehl mit „Nicht gekoppelt“, ist der Runner installiert. Koppeln machst du danach in der App, nicht hier.

Lief der Runner schon (Neuinstallation), starte ihn danach neu:

```sh
launchctl kickstart -k gui/$(id -u)/de.todo.runner
```

Fragt macOS, ob `todo-runner` den Schlüsselbund verwenden darf: Mac-Passwort eingeben und **„Immer erlauben“** wählen.

Meldet die App ein anderes Problem mit dem Runner, zeigt dir dieser Befehl, was fehlt:

```sh
~/.local/bin/todo-runner doctor
```

## Todolino Wächter installieren

Nur für das Entwicklerteam (siehe oben). Läuft schon eine ältere Version, beende sie zuerst: Symbol in der Menüleiste anklicken › „Beenden“.

Einmalig [Homebrew](https://brew.sh) und XcodeGen installieren (`brew install xcodegen`). Dann:

```sh
git clone https://github.com/MagicalWig34653/todolino-waechter.git ~/todolino-waechter
cd ~/todolino-waechter
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
open -e Config/Signing.local.xcconfig
```

Im Textfenster statt `XXXXXXXXXX` die Team-ID eintragen, mit der auch die Todolino-App signiert ist, und speichern. Dann:

```sh
cd ~/todolino-waechter
git pull
xcodegen generate
xcodebuild -project TodolinoWaechter.xcodeproj -scheme TodolinoWaechter -configuration Release -derivedDataPath /tmp/waechter-dd build
rm -rf "/Applications/Todolino Waechter.app"
cp -R "/tmp/waechter-dd/Build/Products/Release/Todolino Waechter.app" /Applications/
open "/Applications/Todolino Waechter.app"
```

Ist der Ordner `~/todolino-waechter` schon da, reicht der zweite Block.

## Danach: in der Todolino-App

1. Seite **Dieser Mac** öffnen. Sie prüft alle 5 Sekunden neu, das rote Band verschwindet von selbst.
2. **„Mac koppeln“** anklicken.
3. **„Ordner wählen …“** anklicken, den Ordner deines Projekts und das Todolino-Projekt auswählen, dann **„Ordner freigeben“**.
4. Fertig: Aufträge an diesen Mac werden jetzt angenommen.

Mehr Hintergrund für Entwickler: [RUNNER.md](RUNNER.md).
