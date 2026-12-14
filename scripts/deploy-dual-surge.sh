#!/usr/bin/env bash
set -euo pipefail

JARVIS_DIR="${JARVIS_DIR:-$HOME/meu-jarvis/dist-surge}"
SAMARITANO_DIR="${SAMARITANO_DIR:-$HOME/samaritano-aps/dist}"

JARVIS_DOMAIN="${JARVIS_DOMAIN:-jarvis-aps.surge.sh}"
SAMARITANO_DOMAIN="${SAMARITANO_DOMAIN:-samaritano-aps.surge.sh}"

[ -d "$JARVIS_DIR" ] || { echo "Diretorio JARVIS nao encontrado: $JARVIS_DIR" >&2; exit 1; }
[ -d "$SAMARITANO_DIR" ] || { echo "Diretorio SAMARITANO nao encontrado: $SAMARITANO_DIR" >&2; exit 1; }

echo "Publicando JARVIS ($JARVIS_DIR -> $JARVIS_DOMAIN)..."
surge "$JARVIS_DIR" "$JARVIS_DOMAIN"

echo "Publicando SAMARITANO ($SAMARITANO_DIR -> $SAMARITANO_DOMAIN)..."
surge "$SAMARITANO_DIR" "$SAMARITANO_DOMAIN"

echo "Validando HTTP 200 nos dois dominios..."
for url in "https://$JARVIS_DOMAIN" "https://$SAMARITANO_DOMAIN"; do
  code="$(curl -sS -o /dev/null -w '%{http_code}' -L --max-time 20 "$url")"
  echo "$url -> HTTP $code"
  [ "$code" = "200" ]
done
