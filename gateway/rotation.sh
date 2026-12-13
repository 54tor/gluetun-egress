#!/bin/sh
# Rotation planifiée du VPN de sortie (EGRESS_ROTATE, failover seulement) : durée ISO 8601 (PT5H) ou expression cron à 5 champs.
# Sourcé par entrypoint.sh. Les dates sont lues à l'heure du conteneur (TZ).

# 08 -> 8 : « 08 » est une erreur d'octal dans $(( )).
rotation_sans_zeros() {
	valeur=$1
	while [ "${#valeur}" -gt 1 ] && [ "${valeur#0}" != "$valeur" ]; do valeur=${valeur#0}; done
	echo "$valeur"
}

# $1=durée P[nD][T[nH][nM][nS]] -> secondes ; code 1 si la forme est invalide ou la durée nulle
rotation_delai_secondes() {
	champs=$(echo "$1" | sed -En 's/^P(([0-9]+)D)?(T(([0-9]+)H)?(([0-9]+)M)?(([0-9]+)S)?)?$/\2,\5,\7,\9/p')
	[ -n "$champs" ] || return 1
	ancien_ifs=$IFS
	IFS=,
	# shellcheck disable=SC2086
	set -- $champs
	IFS=$ancien_ifs
	total=$(($(rotation_sans_zeros "${1:-0}") * 86400 + $(rotation_sans_zeros "${2:-0}") * 3600 \
		+ $(rotation_sans_zeros "${3:-0}") * 60 + $(rotation_sans_zeros "${4:-0}")))
	[ "$total" -gt 0 ] || return 1
	echo "$total"
}

# $1=terme (*, */n, a, a-b, a-b/n) $2=valeur $3=minimum $4=maximum du champ
cron_terme_correspond() {
	terme=$1 pas=1
	case $terme in */*) pas=${terme#*/} terme=${terme%/*} ;; esac
	case $terme in
		'*') debut=$3 fin=$4 ;;
		*-*) debut=${terme%-*} fin=${terme#*-} ;;
		*) debut=$terme fin=$terme; [ "$pas" = 1 ] || fin=$4 ;;
	esac
	case "$debut$fin$pas" in *[!0-9]* | '') return 1 ;; esac
	debut=$(rotation_sans_zeros "$debut") fin=$(rotation_sans_zeros "$fin") pas=$(rotation_sans_zeros "$pas")
	[ "$pas" -gt 0 ] && [ "$2" -ge "$debut" ] && [ "$2" -le "$fin" ] && [ $((($2 - debut) % pas)) -eq 0 ]
}

# $1=champ à termes séparés par des virgules $2=valeur $3=minimum $4=maximum
cron_champ_correspond() {
	reste=$1
	while :; do
		cron_terme_correspond "${reste%%,*}" "$2" "$3" "$4" && return 0
		case $reste in *,*) reste=${reste#*,} ;; *) return 1 ;; esac
	done
}

# $1=expression cron $2=minute $3=heure $4=jour du mois $5=mois $6=jour de semaine (0 ou 7 : dimanche)
# Jour du mois et jour de semaine tous deux restreints : l'un ou l'autre suffit, comme cron.
cron_correspond() {
	expression=$1
	minute=$(rotation_sans_zeros "$2") heure=$(rotation_sans_zeros "$3") jour=$(rotation_sans_zeros "$4")
	mois=$(rotation_sans_zeros "$5") semaine=$(rotation_sans_zeros "$6")
	set -f
	# shellcheck disable=SC2086
	set -- $expression
	set +f
	[ $# -eq 5 ] || return 1
	cron_champ_correspond "$1" "$minute" 0 59 && cron_champ_correspond "$2" "$heure" 0 23 \
		&& cron_champ_correspond "$4" "$mois" 1 12 || return 1
	jour_ok=0 semaine_ok=0
	cron_champ_correspond "$3" "$jour" 1 31 && jour_ok=1
	if cron_champ_correspond "$5" "$semaine" 0 7; then semaine_ok=1
	elif [ "$semaine" = 0 ] && cron_champ_correspond "$5" 7 0 7; then semaine_ok=1; fi
	jour_libre=0
	case $3 in '*'*) jour_libre=1 ;; esac
	case $5 in '*'*) jour_libre=1 ;; esac
	if [ "$jour_libre" = 1 ]; then
		[ "$jour_ok" = 1 ] && [ "$semaine_ok" = 1 ]
	else
		[ "$jour_ok" = 1 ] || [ "$semaine_ok" = 1 ]
	fi
}

# $1=EGRESS_ROTATE $2=maintenant (epoch) : choisit durée ou cron ; code 1 si la valeur est invalide
rotation_init() {
	ROTATION_DELAI= ROTATION_PROCHAINE= ROTATION_MINUTE=
	case $1 in
		P*)
			ROTATION_DELAI=$(rotation_delai_secondes "$1") || return 1
			ROTATION_PROCHAINE=$(($2 + ROTATION_DELAI))
			;;
		*)
			case $1 in *[!0-9*,/\ -]*) return 1 ;; esac
			set -f
			# shellcheck disable=SC2086
			set -- $1
			set +f
			[ $# -eq 5 ] || return 1
			;;
	esac
}

# $1=maintenant (epoch) : code 0 quand une rotation est due (une fois par échéance, une fois par minute pour cron)
rotation_echue() {
	if [ -n "$ROTATION_DELAI" ]; then
		[ "$1" -ge "$ROTATION_PROCHAINE" ] || return 1
		ROTATION_PROCHAINE=$(($1 + ROTATION_DELAI))
		return 0
	fi
	minute_courante=$(($1 / 60))
	[ "$minute_courante" != "$ROTATION_MINUTE" ] || return 1
	ROTATION_MINUTE=$minute_courante
	# shellcheck disable=SC2046
	cron_correspond "$EGRESS_ROTATE" $(date -d "@$1" '+%M %H %d %m %w')
}

# $1=rang du tunnel : faux quand PORT_FORWARD_<rang> est défini. Ce Gluetun porte l'écoute entrante de l'application : changer de
# serveur change son port redirigé, et ce qui l'annonce reste sur une adresse qui ne mène plus nulle part.
rotation_tunnel_renouvelable() {
	eval "port_redirige=\${PORT_FORWARD_$1:-}"
	[ -z "$port_redirige" ]
}
