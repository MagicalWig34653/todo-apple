#!/bin/sh
# Prüft das Konzept-PDF für Lino: höchstens 10 Seiten, nur eine Kombination, keine Rohwerte, serifenlos.
f="${1:-$(dirname "$0")/Todolino-Waechter-Konzept-v3.pdf}"; rc=0
fail() { echo "FEHLER: $1"; rc=1; }
[ -f "$f" ] || { echo "FEHLER: $f fehlt"; exit 1; }
n=$(pdfinfo "$f" | awk '/^Pages:/{print $2}'); [ "$n" -le 10 ] || fail "$n Seiten (höchstens 10)"
t=$(pdftotext "$f" -)
echo "$t" | grep -qE 'Entwurf [0-9]' && fail "nennt verworfene Entwürfe"
echo "$t" | grep -qE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}' && fail "zeigt eine rohe Kennung"
echo "$t" | grep -qE 'scripts/test\.sh.*⌄|https://…' && fail "Platzhalter, der wie ein Wert aussieht"
fonts=$(pdffonts "$f" | tail -n +3 | awk '{sub(/^[A-Z]+\+/,"",$1); print $1}' | sort -u)
echo "$fonts" | grep -iE 'times|serif|courier|mono|menlo|georgia' && fail "nicht serifenlose Schrift"
[ $rc = 0 ] && echo "OK: $n Seiten, Schriften: $(echo $fonts | tr '\n' ' ')"
exit $rc
