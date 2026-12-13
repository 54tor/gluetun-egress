#!/bin/sh
# Test de rotation.sh : durées ISO 8601, correspondance cron, échéances de rotation_echue.
# Sortie : « OK <scénario> » ou « ECHEC <scénario> : <raison> » ; code de sortie 0 si tout passe.
set -u

dossier_du_test=$(cd "$(dirname "$0")" && pwd)
nombre_echecs=0

. "$dossier_du_test/../../rotation.sh"

verifier() { # $1=scénario $2=valeur attendue $3=valeur obtenue
	if [ "$2" = "$3" ]; then
		echo "OK $1"
	else
		echo "ECHEC $1 : attendu « $2 », obtenu « $3 »"
		nombre_echecs=$((nombre_echecs + 1))
	fi
}

resultat() { "$@" >/dev/null 2>&1 && echo oui || echo non; }

verifier "duree-PT5H" 18000 "$(rotation_delai_secondes PT5H)"
verifier "duree-PT1H30M" 5400 "$(rotation_delai_secondes PT1H30M)"
verifier "duree-P1DT12H" 129600 "$(rotation_delai_secondes P1DT12H)"
verifier "duree-PT08M" 480 "$(rotation_delai_secondes PT08M)"
verifier "duree-nulle-refusee" non "$(resultat rotation_delai_secondes PT0S)"
verifier "duree-vide-refusee" non "$(resultat rotation_delai_secondes P)"
verifier "duree-sans-T-refusee" non "$(resultat rotation_delai_secondes P5H)"
verifier "duree-texte-refusee" non "$(resultat rotation_delai_secondes cinq)"

# cron_correspond <expr> minute heure jour mois jour-de-semaine ; 2026-12-07 est un lundi
verifier "cron-exact" oui "$(resultat cron_correspond '0 4 * * *' 00 04 07 12 1)"
verifier "cron-mauvaise-heure" non "$(resultat cron_correspond '0 4 * * *' 00 05 07 12 1)"
verifier "cron-pas" oui "$(resultat cron_correspond '*/15 * * * *' 45 09 07 12 1)"
verifier "cron-pas-hors-grille" non "$(resultat cron_correspond '*/15 * * * *' 40 09 07 12 1)"
verifier "cron-liste-plage" oui "$(resultat cron_correspond '0 8-18/5,22 * * *' 00 13 07 12 1)"
verifier "cron-liste-plage-hors" non "$(resultat cron_correspond '0 8-18/5,22 * * *' 00 14 07 12 1)"
verifier "cron-dimanche-0" oui "$(resultat cron_correspond '0 0 * * 7' 00 00 06 12 0)"
verifier "cron-dimanche-7" oui "$(resultat cron_correspond '0 0 * * 0' 00 00 06 12 0)"
verifier "cron-jour-ou-semaine" oui "$(resultat cron_correspond '0 0 15 * 1' 00 00 07 12 1)"
verifier "cron-quatre-champs-refuse" non "$(resultat cron_correspond '0 4 * *' 00 04 07 12 1)"

verifier "init-duree" oui "$(resultat rotation_init PT5H 1000)"
verifier "init-cron" oui "$(resultat rotation_init '0 4 * * *' 1000)"
verifier "init-lettres-refusees" non "$(resultat rotation_init '0 4 * * lun' 1000)"
verifier "init-cron-court-refuse" non "$(resultat rotation_init '0 4 * *' 1000)"

# Durée : PT1H depuis t=1000 ; échéance à 4600, puis la suivante 3600 s plus tard.
rotation_init PT1H 1000
verifier "echeance-avant" non "$(resultat rotation_echue 4599)"
rotation_echue 4600 && due=oui || due=non
verifier "echeance-atteinte" oui "$due"
rotation_echue 4601 && due=oui || due=non
verifier "echeance-une-seule-fois" non "$due"
rotation_echue 8200 && due=oui || due=non
verifier "echeance-suivante" oui "$due"

# Cron : une seule détection par minute, à 04:00 UTC.
EGRESS_ROTATE='0 4 * * *'
rotation_init "$EGRESS_ROTATE" 0
a_quatre_heures=$(TZ=UTC date -d '2026-12-07 04:00:10' +%s)
TZ=UTC rotation_echue "$a_quatre_heures" && due=oui || due=non
verifier "cron-echeance" oui "$due"
TZ=UTC rotation_echue $((a_quatre_heures + 20)) && due=oui || due=non
verifier "cron-une-fois-par-minute" non "$due"
TZ=UTC rotation_echue $((a_quatre_heures + 3600)) && due=oui || due=non
verifier "cron-hors-heure" non "$due"

# Un tunnel dont le port redirigé est surveillé (PORT_FORWARD_<rang>) ne change jamais de serveur.
export PORT_FORWARD_1=swc-noeud-gluetun1
verifier "tunnel-avec-port-redirige-jamais-renouvele" non "$(resultat rotation_tunnel_renouvelable 1)"
verifier "tunnel-sans-port-redirige-renouvelable" oui "$(resultat rotation_tunnel_renouvelable 2)"

[ "$nombre_echecs" -eq 0 ]
