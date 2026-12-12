#!/bin/sh
# Test de server_renewal_requested (vpn-check.sh) : un tunnel n'est renouvelé que s'il est nommé dans la demande du gateway,
# demande récente et non déjà traitée, qu'il ne porte plus la sortie et qu'un autre tunnel est en vie.
# Sortie : « OK <scénario> » ou « ECHEC <scénario> : <raison> » ; code de sortie 0 si tout passe.
set -u

dossier_du_test=$(cd "$(dirname "$0")" && pwd)
dossier_temporaire=$(mktemp -d)
trap 'rm -rf "$dossier_temporaire"' EXIT
nombre_echecs=0

for fonction in another_tunnel_is_up gateway_started_recently server_renewal_requested; do
	definition=$(sed -n "/^$fonction() {/,/^}/p" "$dossier_du_test/../../vpn-check.sh")
	[ -n "$definition" ] || { echo "ECHEC extraction : $fonction introuvable dans vpn-check.sh"; exit 1; }
	eval "$definition"
done

# shellcheck disable=SC2034 # lues par les fonctions chargées par eval
TUNNEL_NAME=vpn1 GATEWAY_RENEW_FILE="$dossier_temporaire/renew" GATEWAY_ACTIVE_FILE="$dossier_temporaire/active"
# shellcheck disable=SC2034
GATEWAY_UP_FILE="$dossier_temporaire/up" GATEWAY_STARTED_FILE="$dossier_temporaire/started" REROLL_GRACE_SECONDS=300
# shellcheck disable=SC2034
RENEWED="$dossier_temporaire/renewed" RENEW_VALID_SECONDS=600

# scenario <nom> <attendu : oui/non> <tunnel nommé> <âge de la demande en s> <tunnel actif> <tunnels en vie> <âge du démarrage en s> [date déjà traitée]
scenario() {
	nom=$1 valeurAttendue=$2 nomme=$3 age_demande=$4 actif=$5 en_vie=$6 age_demarrage=$7
	rm -f "$dossier_temporaire/renewed"
	[ -z "${8:-}" ] || echo "$8" > "$dossier_temporaire/renewed"
	maintenant=$(date +%s)
	echo "$nomme $((maintenant - age_demande))" > "$dossier_temporaire/renew"
	echo "$actif" > "$dossier_temporaire/active"
	echo "$en_vie" > "$dossier_temporaire/up"
	echo $((maintenant - age_demarrage)) > "$dossier_temporaire/started"
	server_renewal_requested && valeurObtenue=oui || valeurObtenue=non
	if [ "$valeurObtenue" = "$valeurAttendue" ]; then
		echo "OK $nom"
	else
		echo "ECHEC $nom : attendu $valeurAttendue, obtenu $valeurObtenue"
		nombre_echecs=$((nombre_echecs + 1))
	fi
}

scenario "renouvele-tunnel-au-repos" oui vpn1 5 vpn2 "vpn1 vpn2" 9999
scenario "autre-tunnel-nomme" non vpn2 5 vpn2 "vpn1 vpn2" 9999
scenario "tunnel-porte-la-sortie" non vpn1 5 vpn1 "vpn1 vpn2" 9999
scenario "aucun-autre-tunnel-en-vie" non vpn1 5 vpn2 "vpn1" 9999
scenario "demande-trop-ancienne" non vpn1 700 vpn2 "vpn1 vpn2" 9999
scenario "gateway-demarre-recemment" non vpn1 5 vpn2 "vpn1 vpn2" 60
scenario "demande-deja-traitee" non vpn1 5 vpn2 "vpn1 vpn2" 9999 99999999999

[ "$nombre_echecs" -eq 0 ]
