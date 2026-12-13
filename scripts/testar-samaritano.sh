#!/data/data/com.termux/files/usr/bin/bash
set -e
API="https://jarvis-aps.onrender.com/api/samaritano"
echo "==> Testando SAMARITANO (/api/samaritano)..."
curl -sS -X POST "$API" \
  -H "Content-Type: application/json" \
  -d '{"mode":"android","message":"Liste 3 pontos críticos para auditar uma API Node.js em laboratório autorizado."}'
echo ""
