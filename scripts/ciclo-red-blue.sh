#!/data/data/com.termux/files/usr/bin/bash
set -e

export APS_PROMPT="${1:-Audite os riscos dos cabeçalhos HTTP e da exposição do serviço.}"
export APS_MODE="${2:-comercial}"
export APS_URL="${3:-}"
export APS_TARGET_SCOPE="${4:-}"
export APS_BASE="http://127.0.0.1:3000"
export APS_PORTS="${APS_PORTS:-3000,4173,5173,8000,8080,8888}"

LOG_DIR="$HOME/samaritano-aps/scripts/logs"
mkdir -p "$LOG_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
export APS_LOG_FILE="$LOG_DIR/ciclo-${STAMP}-${APS_MODE}.log"
export APS_LATEST_LOG="$LOG_DIR/ultimo-ciclo.log"

EVIDENCE=""

if [ -n "$APS_URL" ]; then
  HEADERS_RAW="$(curl -sIL --max-time 10 "$APS_URL" 2>&1 || true)"
  EVIDENCE="URL inspecionada: $APS_URL"$'\n'"Cabeçalhos/resposta coletados:"$'\n'"$HEADERS_RAW"
fi

NEED_SOCKETS="$(python3 -c '
import os, re, unicodedata
p = os.environ.get("APS_PROMPT", "")
norm = unicodedata.normalize("NFKD", p).encode("ascii", "ignore").decode("ascii").lower()
print("1" if re.search(r"\b(porta|portas|rede local|socket|sockets|bind|escuta|listening)\b", norm) else "0")
')"

if [ "$NEED_SOCKETS" = "1" ]; then
  SS_OUT=""
  if command -v ss >/dev/null 2>&1; then
    SS_OUT="$(ss -tuln 2>&1 || true)"
  fi

  if echo "$SS_OUT" | grep -qi "permission denied" || [ -z "$SS_OUT" ]; then
    SOCKETS_RAW="$(python3 - << 'TCPEOF'
import os, socket

lines = []
raw_ports = os.environ.get("APS_PORTS", "3000,4173,5173,8000,8080,8888")
common_ports = []
for item in raw_ports.split(","):
    item = item.strip()
    if item.isdigit():
        port = int(item)
        if 1 <= port <= 65535 and port not in common_ports:
            common_ports.append(port)

if not common_ports:
    common_ports = [3000, 4173, 5173, 8000, 8080, 8888]

proc_hits = []
for path in ("/proc/net/tcp", "/proc/net/tcp6"):
    try:
        with open(path, "r", encoding="utf-8") as f:
            raw_lines = f.read().splitlines()[1:]
        for row in raw_lines:
            cols = row.split()
            if len(cols) >= 4 and cols[3] == "0A":
                _, hex_port = cols[1].split(":")
                port = int(hex_port, 16)
                proc_hits.append(f"{path}:{port}")
    except OSError:
        pass

if proc_hits:
    lines.append("Escuta via /proc/net: " + ", ".join(sorted(set(proc_hits))))
else:
    lines.append("Fallback Python TCP (ss bloqueado por permissão no Android/Termux):")

lines.append("Portas avaliadas em 127.0.0.1: " + ", ".join(str(p) for p in common_ports))

open_local = []
for port in common_ports:
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(0.25)
    try:
        if s.connect_ex(("127.0.0.1", port)) == 0:
            open_local.append(f"127.0.0.1:{port} (OPEN)")
    except OSError:
        pass
    finally:
        s.close()

if open_local:
    lines.append("Portas locais respondendo em 127.0.0.1: " + ", ".join(open_local))
else:
    lines.append("Nenhuma porta avaliada respondeu em 127.0.0.1 no teste rápido.")

print("\n".join(lines))
TCPEOF
)"
    SOCKETS_BLOCK="Portas em escuta (ss -tuln -> fallback Python TCP):"$'\n'"$SOCKETS_RAW"
  else
    SOCKETS_BLOCK="Portas em escuta (ss -tuln):"$'\n'"$SS_OUT"
  fi

  if [ -n "$EVIDENCE" ]; then
    EVIDENCE="${EVIDENCE}"$'\n\n'"${SOCKETS_BLOCK}"
  else
    EVIDENCE="$SOCKETS_BLOCK"
  fi
fi

SCOPE_CONTEXT="$(python3 - << 'SCOPEEOF'
import os, re

url = os.environ.get("APS_URL", "").strip()
prompt = os.environ.get("APS_PROMPT", "").strip()
explicit = os.environ.get("APS_TARGET_SCOPE", "").strip()

is_localhost = bool(
    re.search(r"\b(localhost|127\.0\.0\.1|0\.0\.0\.0)\b", url, re.I)
    or re.search(r"\b(localhost|127\.0\.0\.1|rede local)\b", prompt, re.I)
)

if explicit:
    label = explicit
elif is_localhost:
    label = "LOCALHOST / LOOPBACK (127.0.0.1 / ambiente local no Termux)"
else:
    label = "AMBIENTE AUTORIZADO ESPECIFICO (alvo informado fora de loopback)"

rules = [
    f"Escopo declarado: {label}",
    "Aplique severidade proporcional ao contexto real: não trate ambiente local como exposição pública sem verificar o bind e a rede.",
    "Considere que portas 3000 e 4173 em 127.0.0.1 podem pertencer à API e à UI local do próprio Samaritano.",
    "Recomende HSTS apenas quando houver entrega real sobre HTTPS; diferencie respostas JSON de API de páginas HTML no navegador."
]
print("\n".join(rules))
SCOPEEOF
)"

export APS_EVIDENCE="$EVIDENCE"
export APS_SCOPE_CONTEXT="$SCOPE_CONTEXT"

python3 - << 'PYEOF'
import datetime, json, os, urllib.request

base = os.environ["APS_BASE"]
prompt = os.environ["APS_PROMPT"]
mode = os.environ["APS_MODE"]
evidence = os.environ.get("APS_EVIDENCE", "").strip()
scope_ctx = os.environ.get("APS_SCOPE_CONTEXT", "").strip()
log_file = os.environ["APS_LOG_FILE"]
latest_file = os.environ["APS_LATEST_LOG"]

full_prompt = f"{prompt}\n\n[CONTEXTO DO ESCOPO]\n{scope_ctx}"
if evidence:
    full_prompt += f"\n\n[EVIDENCIA TECNICA COLETADA]\n{evidence}"

def post_json(path, payload):
    req = urllib.request.Request(
        base + path,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST"
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))

sam = post_json("/api/samaritano", {"mode": mode, "message": full_prompt})
if not sam.get("ok"):
    raise SystemExit(f"Falha no Samaritano: {sam}")

finding = sam.get("reply", "").strip()

jarvis_msg = (
    "Com base neste achado de auditoria ofensiva, no contexto do escopo e na evidência técnica, "
    "gere um plano prático e objetivo de defesa/correção: " + finding
)
if scope_ctx:
    jarvis_msg += "\n\nContexto do escopo:\n" + scope_ctx
if evidence:
    jarvis_msg += "\n\nEvidência de referência:\n" + evidence

jarvis = post_json("/api/chat", {"mode": mode, "message": jarvis_msg})
if not jarvis.get("ok"):
    raise SystemExit(f"Falha no Jarvis: {jarvis}")

defense = jarvis.get("reply", "").strip()
now_str = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")

report = (
    f"DATA/HORA: {now_str}\n"
    f"MODO: {mode}\n"
    f"ESCOPO: {scope_ctx.splitlines()[0] if scope_ctx else 'Nao informado'}\n"
    f"PROMPT: {prompt}\n"
    f'EVIDENCIA: {evidence if evidence else "Nao informada"}\n\n'
    f"=== [SAMARITANO · ATAQUE/AUDITORIA] ===\n"
    f"{finding}\n\n"
    f"=== [JARVIS · DEFESA/CORREÇÃO] ===\n"
    f"{defense}\n"
)

print(report, end="")
with open(log_file, "w", encoding="utf-8") as f:
    f.write(report)
with open(latest_file, "w", encoding="utf-8") as f:
    f.write(report)
PYEOF

echo "Log salvo em: $APS_LOG_FILE"
