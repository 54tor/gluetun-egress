#!/bin/sh
# Test de run_bounded (vpn-check.sh) sous un PID 1 qui ne récolte pas (comme celui d'un Gluetun) : la durée est bornée, le code de sortie
# et la sortie sont conservés, et aucun zombie ne reste (le « timeout » de busybox en laissait un par appel).
# Exige docker (image alpine). Sortie : « OK <cas> » ou « ECHEC <cas> : attendu [...], obtenu [...] » ; code 0 si tout passe.
set -u

dossier_du_test=$(cd "$(dirname "$0")" && pwd)
nom_conteneur="vpn-check-bounded-$$"
dossier_temporaire=$(mktemp -d)
trap 'docker rm -f "$nom_conteneur" >/dev/null 2>&1; rm -rf "$dossier_temporaire"' EXIT
nombre_echecs=0

verifier() {
	if [ "$2" = "$3" ]; then echo "OK $1"; else echo "ECHEC $1 : attendu [$2], obtenu [$3]"; nombre_echecs=$((nombre_echecs + 1)); fi
}

definition="$dossier_temporaire/definition"
{ sed -n '/^process_is_alive() {/p' "$dossier_du_test/../../vpn-check.sh"; sed -n '/^run_bounded() {/,/^}/p' "$dossier_du_test/../../vpn-check.sh"; } >"$definition"
[ -s "$definition" ] || { echo "ECHEC extraction : run_bounded introuvable dans vpn-check.sh"; exit 1; }

cat >"$definition.scenario" <<'SCENARIO'
. /definition
run_bounded 5 /tmp/sortie sh -c 'echo bonjour; exit 0'; echo "ok=$? sortie=$(cat /tmp/sortie)"
run_bounded 5 /tmp/sortie sh -c 'exit 3'; echo "code=$?"
run_bounded 2 /tmp/sortie sleep 30; echo "depassement=$?"
sleep 1
echo "zombies=$(ps -o stat | grep -c '^Z')"
SCENARIO

docker run -d --rm --name "$nom_conteneur" --entrypoint sleep alpine:latest 120 >/dev/null || { echo "ECHEC docker : conteneur non lancé"; exit 1; }
docker cp "$definition" "$nom_conteneur:/definition"
docker cp "$definition.scenario" "$nom_conteneur:/scenario.sh"
resultat=$(docker exec "$nom_conteneur" sh /scenario.sh)

verifier "sortie-conservee" "ok=0 sortie=bonjour" "$(echo "$resultat" | grep '^ok=')"
verifier "code-de-sortie-conserve" "code=3" "$(echo "$resultat" | grep '^code=')"
verifier "depassement-code-124" "depassement=124" "$(echo "$resultat" | grep '^depassement=')"
verifier "aucun-zombie" "zombies=0" "$(echo "$resultat" | grep '^zombies=')"

[ "$nombre_echecs" -eq 0 ]
