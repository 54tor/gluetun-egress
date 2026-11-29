#!/bin/sh
# Test du démon de mesure (vpn-check.sh worker) : un parent qui ne récolte pas ses enfants (comme le PID 1 d'un Gluetun) ne doit
# voir aucun zombie après des mesures de fond demandées par le démon. Les mesures échouent aussitôt (pas de /gluetun-entrypoint) : seul
# compte qu'elles soient récoltées.
# Sortie : « OK <cas> » ou « ECHEC <cas> : attendu [...], obtenu [...] » ; code de sortie 0 si tout passe.
set -u

dossier_du_test=$(cd "$(dirname "$0")" && pwd)
script="$dossier_du_test/../../vpn-check.sh"
fichier_demande=/tmp/vpn-check.request
fichier_pid_mesure=/tmp/vpn-check.measure_pid
dossier_temporaire=$(mktemp -d)
pid_parent_sans_recolte=""
pid_demon=""
trap 'kill "$pid_demon" "$pid_parent_sans_recolte" 2>/dev/null; rm -f "$fichier_demande" "$fichier_pid_mesure"; rm -rf "$dossier_temporaire"' EXIT
nombre_echecs=0

verifier() {
	if [ "$2" = "$3" ]; then echo "OK $1"; else echo "ECHEC $1 : attendu [$2], obtenu [$3]"; nombre_echecs=$((nombre_echecs + 1)); fi
}

compter_zombies_du_parent() { ps -eo ppid,stat | awk -v parent="$1" '$1 == parent && $2 ~ /^Z/ { n++ } END { print n + 0 }'; }

# Le démon est enfant direct d'un « sleep » (exec) : un parent qui ne récolte rien.
sh -c 'sh "$1" worker >/dev/null 2>&1 </dev/null & echo $! >"$2"; exec sleep 30' parent "$script" "$dossier_temporaire/pid_demon" &
pid_parent_sans_recolte=$!
sleep 0.5
pid_demon=$(cat "$dossier_temporaire/pid_demon")

for demande in 1 2 3; do
	: >"$fichier_demande"
	sleep 3
done

verifier "demande-consommee-par-le-demon" "absent" "$([ -e "$fichier_demande" ] && echo present || echo absent)"
verifier "aucun-zombie-chez-le-parent" 0 "$(compter_zombies_du_parent "$pid_parent_sans_recolte")"
verifier "aucun-zombie-chez-le-demon" 0 "$(compter_zombies_du_parent "$pid_demon")"

[ "$nombre_echecs" -eq 0 ]
