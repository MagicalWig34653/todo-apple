#!/bin/sh
# Prüft das Konzept: Haupt-PDF für Lino (höchstens 10 Seiten, eine Kombination) und Anhang mit den seltenen Fällen.
d=$(dirname "$0"); f="${1:-$d/Todolino-Waechter-Konzept-v3.1.pdf}"; a="${2:-$d/Todolino-Waechter-Konzept-v3.1-Anhang.pdf}"; rc=0
fail() { echo "FEHLER: $1"; rc=1; }
for x in "$f" "$a"; do [ -f "$x" ] || { echo "FEHLER: $x fehlt"; exit 1; }; done
n=$(pdfinfo "$f" | awk '/^Pages:/{print $2}'); [ "$n" -le 10 ] || fail "$n Seiten (höchstens 10)"
t=$(pdftotext "$f" - | tr '\n' ' '); all="$t $(pdftotext "$a" - | tr '\n' ' ')"
has() { case "$1" in *"$2"*) ;; *) fail "$3 fehlt: $2";; esac; }
echo "$all" | grep -qE 'Entwurf [0-9]' && fail "nennt verworfene Entwürfe"
echo "$all" | grep -qE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}' && fail "zeigt eine rohe Kennung"
echo "$all" | grep -qE 'https://…' && fail "Platzhalter, der wie ein Wert aussieht"
echo "$all" | grep -qE 'Fenster|Warnung bei wenig|Speicherplatz' && fail "zweites Wort für dieselbe Sache (Fenster/Warnung/Speicherplatz)"
for w in 'Dafür' 'Dagegen' 'nicht ausprobiert' 'Geht heute' 'Anhang' 'Speicher wird knapp' 'In Todolino öffnen'; do has "$t" "$w" "Haupt-PDF"; done
for w in 'Ordner · offline' 'kein Zugriff' 'Freigeben klappt nicht' 'Verlauf · leer' 'Verlauf · offline' 'Verlauf · Fehler' \
  'Einstellungen · offline' 'nicht mehr gekoppelt' 'Koppeln klappt nicht' 'nicht angemeldet' 'nicht installiert' 'Stand veraltet' \
  'Diesen Mac entkoppeln?' 'Geplante Karten wirklich starten?'; do has "$all" "$w" "Zustand"; done
grep -qE 'prim[^{]*\{[^}]*(a8392c|c0483a)|--acc:#(a8392c|c0483a)' "$d/mockups.mjs" && fail "Hauptknopf rot wie der zerstörende Knopf"
fonts=$( (pdffonts "$f"; pdffonts "$a") | grep -vE '^(name|---)' | awk '{sub(/^[A-Z]+\+/,"",$1); print $1}' | sort -u)
echo "$fonts" | grep -iE 'times|serif|courier|mono|menlo|georgia' && fail "nicht serifenlose Schrift"
[ $rc = 0 ] && echo "OK: $n Seiten + $(pdfinfo "$a" | awk '/^Pages:/{print $2}') Anhang, Schriften: $(echo $fonts | tr '\n' ' ')"
exit $rc
