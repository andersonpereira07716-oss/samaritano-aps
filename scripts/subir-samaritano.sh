#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/meu-jarvis
pkill -f "node worker.js" 2>/dev/null || true
PORT=3000 nohup node worker.js > ~/samaritano-aps/scripts/localhost-worker.log 2>&1 &
sleep 2

cd ~/samaritano-aps/dist
pkill -f "http.server 4173" 2>/dev/null || true
nohup python3 -m http.server 4173 --bind 127.0.0.1 > ~/samaritano-aps/scripts/localhost-ui.log 2>&1 &
sleep 1

echo "SAMARITANO LOCALHOST ONLINE:"
echo "  UI : http://127.0.0.1:4173"
echo "  API: http://127.0.0.1:3000/api/samaritano"
curl -sS http://127.0.0.1:3000/api/health && echo ""
