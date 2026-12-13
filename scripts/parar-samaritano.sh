#!/data/data/com.termux/files/usr/bin/bash
pkill -f "node worker.js" 2>/dev/null || true
pkill -f "http.server 4173" 2>/dev/null || true
echo "Processos locais do Samaritano encerrados."
