FROM alpine:latest

ARG VERSION=dev
ARG SOURCE=https://github.com/54tor/gluetun-egress
# Le label source lie le paquet GHCR au dépôt : sans lui, GITHUB_TOKEN reçoit « permission_denied: write_package ».
LABEL org.opencontainers.image.title="gluetun-egress-gateway" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.source="${SOURCE}" \
      org.opencontainers.image.licenses="MIT"

RUN apk add --no-cache iproute2 nftables curl su-exec tzdata

# CLI Ookla de vpn-check.sh (moteur ookla), livré dans l'image : le gateway le dépose dans gateway-state avec vpn-check.sh.
# Ookla ne publie pas de somme : celle-ci vient du paquet AUR ookla-speedtest-bin et d'un téléchargement recoupé. x86_64 seulement.
ARG OOKLA_VERSION=1.2.0
ARG OOKLA_SHA256=5690596c54ff9bed63fa3732f818a05dbc2db19ad36ed68f21ca5f64d5cfeeb7
RUN mkdir -p /usr/local/share/gateway && if [ "$(uname -m)" = x86_64 ]; then \
      curl -fsSL --proto '=https' -o /tmp/ookla.tgz "https://install.speedtest.net/app/cli/ookla-speedtest-${OOKLA_VERSION}-linux-x86_64.tgz" \
      && echo "${OOKLA_SHA256}  /tmp/ookla.tgz" > /tmp/ookla.sha256 && sha256sum -c /tmp/ookla.sha256 \
      && tar -xzf /tmp/ookla.tgz -C /usr/local/share/gateway speedtest \
      && rm /tmp/ookla.tgz /tmp/ookla.sha256; \
    fi

COPY rules.nft /etc/gateway/rules.nft
COPY vpn-check.sh /usr/local/share/gateway/vpn-check.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY watch-port-forward.sh /usr/local/bin/watch-port-forward.sh
COPY probe-log.sh /usr/local/bin/probe-log.sh
COPY probe.sh /usr/local/bin/probe.sh
COPY tunnels-json.sh /usr/local/bin/tunnels-json.sh
COPY rotation.sh /usr/local/bin/rotation.sh
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/watch-port-forward.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
