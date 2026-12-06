#!/bin/sh
# Test de gateway_relay_ready (vpn-check.sh) avec iptables simulé : un Gluetun sans post-rules.txt, ou sans NAT vers tun0,
# est déclaré malade ; avec les deux, il est sain ; un chemin vide désactive le contrôle.
# Sortie : « OK <scénario> » ou « ECHEC <scénario> : <raison> » ; code de sortie 0 si tout passe.
set -u

dossier_du_test=$(cd "$(dirname "$0")" && pwd)
dossier_temporaire=$(mktemp -d)
trap 'rm -rf "$dossier_temporaire"' EXIT
nombre_echecs=0

mkdir "$dossier_temporaire/bin"
cat > "$dossier_temporaire/bin/iptables" <<'STUB'
#!/bin/sh
cat "$DOSSIER_STUBS/nat_postrouting"
STUB
chmod +x "$dossier_temporaire/bin/iptables"
export DOSSIER_STUBS="$dossier_temporaire"
PATH="$dossier_temporaire/bin:$PATH"

definition=$(sed -n '/^gateway_relay_ready() {/,/^}/p' "$dossier_du_test/../../vpn-check.sh")
[ -n "$definition" ] || { echo "ECHEC extraction : gateway_relay_ready introuvable dans vpn-check.sh"; exit 1; }
eval "$definition"

regles_avec_nat='-P POSTROUTING ACCEPT
-A POSTROUTING -s 172.30.20.2/32 -o tun0 -j MASQUERADE'
regles_sans_nat='-P POSTROUTING ACCEPT
-A POSTROUTING -d 127.0.0.11/32 -j DOCKER_POSTROUTING'

# scenario <nom> <code attendu> <fichier post-rules présent : 1/0> <règles NAT> [chemin du fichier, vide pour désactiver]
scenario() {
	nom=$1 valeurAttendue=$2 fichier_present=$3 regles=$4
	# shellcheck disable=SC2034 # lue par gateway_relay_ready, chargée par eval
	POST_RULES_FILE=${5-"$dossier_temporaire/post-rules.txt"}
	rm -f "$dossier_temporaire/post-rules.txt"
	[ "$fichier_present" = 1 ] && echo 'iptables -P FORWARD DROP' > "$dossier_temporaire/post-rules.txt"
	printf '%s\n' "$regles" > "$dossier_temporaire/nat_postrouting"
	gateway_relay_ready > "$dossier_temporaire/sortie" 2>&1
	valeurObtenue=$?
	if [ "$valeurObtenue" = "$valeurAttendue" ]; then
		echo "OK $nom"
	else
		echo "ECHEC $nom : code $valeurObtenue, attendu $valeurAttendue ($(cat "$dossier_temporaire/sortie"))"
		nombre_echecs=$((nombre_echecs + 1))
	fi
}

scenario "relais-en-place-sain" 0 1 "$regles_avec_nat"
scenario "post-rules-absent-malade" 1 0 "$regles_avec_nat"
scenario "nat-absent-malade" 1 1 "$regles_sans_nat"
scenario "chemin-vide-controle-desactive" 0 0 "$regles_sans_nat" ""

[ "$nombre_echecs" -eq 0 ]
