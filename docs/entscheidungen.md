# Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 24.12.2026 | macOS-Warteschlange (f-bfdaaa95): Entwurfs-PRs belegen Macs nur für betroffene Bereiche (`scripts/ci-areas.py`, unbekannte Datei = alles), fertige PRs alles; nach dem Merge auf main keine Simulator-Jobs mehr; TodoCore und Mac-Zustände in einem Job; `iOS UI` liegt jetzt auf main, bricht ältere Läufe desselben Branches ab und belegt höchstens 3 Macs je Lauf. Kein Test gestrichen. | GitHub lässt 5 Mac-Jobs gleichzeitig zu, Median-Wartezeit am 24.12. 12 Minuten, Mittel 32, Spitze 195. Ein Entwurf ist nicht mergebar, darum läuft die volle Suite sicher vor dem Merge. |
