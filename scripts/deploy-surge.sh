#!/data/data/com.termux/files/usr/bin/bash
set -uo pipefail

REPO_DIR="${APS_REPO_DIR:-$HOME/samaritano-aps}"
DIST_DIR="${APS_DIST_DIR:-$REPO_DIR/dist}"
SURGE_DOMAIN="${APS_SURGE_DOMAIN:-samaritano-aps.surge.sh}"
EXPECTED_API_BASE="${APS_EXPECTED_API_BASE:-https://samaritano-aps.onrender.com}"

log_info() { echo "[DEPLOY] $*"; }
log_err()  { echo "[DEPLOY][ERRO] $*" >&2; }

if [ ! -d "$DIST_DIR" ]; then
  log_err "Diretorio dist nao encontrado em: $DIST_DIR"
  exit 1
fi

for req_file in "aps-config.js" "aps-buttons.js"; do
  if [ ! -f "$DIST_DIR/$req_file" ]; then
    log_err "Arquivo obrigatorio ausente em dist/: $req_file"
    exit 1
  fi
done

if ! grep -q "$EXPECTED_API_BASE" "$DIST_DIR/aps-config.js"; then
  log_err "dist/aps-config.js nao contem a URL esperada ($EXPECTED_API_BASE)"
  exit 1
fi

# Remove eventuais arquivos .bak antes de publicar o bundle
find "$DIST_DIR" -maxdepth 2 -type f -name "*.bak" -delete 2>/dev/null || true

if ! command -v surge >/dev/null 2>&1; then
  log_err "Comando 'surge' nao encontrado no PATH."
  exit 1
fi

log_info "Preservados: dist/aps-config.js e dist/aps-buttons.js"
log_info "Publicando '$DIST_DIR' em '$SURGE_DOMAIN'..."

if ! surge "$DIST_DIR" "$SURGE_DOMAIN"; then
  log_err "Falha durante o comando surge para $SURGE_DOMAIN"
  exit 1
fi

if command -v curl >/dev/null 2>&1; then
  HTTP_STATUS="$(curl -sS -I -L --connect-timeout 8 --max-time 20 -o /dev/null -w "%{http_code}" "https://$SURGE_DOMAIN" 2>/dev/null || echo "000")"
  log_info "Verificacao pos-deploy em https://$SURGE_DOMAIN -> HTTP $HTTP_STATUS"
  if [[ ! "$HTTP_STATUS" =~ ^2[0-9]{2}$ ]]; then
    log_err "Status HTTP inesperado apos deploy: $HTTP_STATUS"
    exit 1
  fi
fi

log_info "Deploy concluido com sucesso em https://$SURGE_DOMAIN"
