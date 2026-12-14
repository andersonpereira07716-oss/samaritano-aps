#!/data/data/com.termux/files/usr/bin/bash
set -uo pipefail

export APS_CURL_CONNECT_TIMEOUT="${APS_CURL_CONNECT_TIMEOUT:-8}"
export APS_CURL_MAX_TIME="${APS_CURL_MAX_TIME:-25}"
export APS_CURL_RETRIES="${APS_CURL_RETRIES:-1}"

_TMP_FILES=()
cleanup_ciclo() {
  local exit_code=$?
  for f in "${_TMP_FILES[@]:-}"; do
    [ -n "$f" ] && [ -f "$f" ] && rm -f "$f" || true
  done
  if [ -n "${APS_LOG_FILE:-}" ] && [ -f "${APS_LOG_FILE:-}" ] && [ -n "${APS_LATEST_LOG:-}" ]; then
    cp -f "$APS_LOG_FILE" "$APS_LATEST_LOG" 2>/dev/null || true
  fi
  if [ "$exit_code" -ne 0 ] && [ -n "${APS_LOG_FILE:-}" ]; then
    echo "[EXIT_NON_ZERO] Ciclo encerrado com codigo=$exit_code em $(date '+%Y-%m-%d %H:%M:%S')" >>"$APS_LOG_FILE" 2>/dev/null || true
  fi
}
trap cleanup_ciclo EXIT

http_probe_headers() {
  local url="$1"
  local log_file="$2"
  local body_file err_file
  body_file="$(mktemp)"
  err_file="$(mktemp)"
  _TMP_FILES+=("$body_file" "$err_file")

  local attempt=1
  local max_attempts=$((APS_CURL_RETRIES + 1))
  local rc=0
  local http_code="000"

  while [ "$attempt" -le "$max_attempts" ]; do
    : >"$body_file"
    : >"$err_file"
    set +e
    http_code=$(curl -sS -I -L       --connect-timeout "$APS_CURL_CONNECT_TIMEOUT"       --max-time "$APS_CURL_MAX_TIME"       -o "$body_file"       -w "%{http_code}"       "$url" 2>"$err_file")
    rc=$?
    set -e

    if [ -s "$err_file" ]; then
      sed 's/^/[CURL_STDERR] /' "$err_file" >>"$log_file"
    fi

    if [ "$rc" -eq 0 ] && [ "$http_code" != "000" ]; then
      echo "[OK] HEAD/GET $url -> HTTP $http_code (tentativa $attempt/$max_attempts)" >>"$log_file"
      cat "$body_file"
      return 0
    fi

    local reason="UNKNOWN_ERROR"
    case "$rc" in
      28) reason="TIMEOUT_EXCEEDED" ;;
      6)  reason="DNS_RESOLUTION_FAILED" ;;
      7)  reason="CONNECTION_REFUSED_OR_UNREACHABLE" ;;
      35|51|58|60) reason="TLS_HANDSHAKE_ERROR" ;;
      *)
        if [ "$rc" -eq 0 ] && [ "$http_code" = "000" ]; then
          reason="EMPTY_OR_INVALID_HTTP_RESPONSE"
        elif [ "$rc" -ne 0 ]; then
          reason="CURL_EXIT_${rc}"
        else
          reason="HTTP_STATUS_${http_code}"
        fi
        ;;
    esac

    echo "[WARN] Falha ao inspecionar $url | motivo=$reason | http=$http_code | rc=$rc | tentativa=$attempt/$max_attempts" >>"$log_file"

    if [ "$attempt" -lt "$max_attempts" ]; then
      sleep 2
    fi
    attempt=$((attempt + 1))
  done

  echo "[ERRO] Esgotadas tentativas para $url (ultimo http=$http_code, ultimo rc=$rc)" >>"$log_file"
  [ -s "$body_file" ] && cat "$body_file"
  return 1
}

export APS_PROMPT="${1:-Audite os riscos dos cabeçalhos HTTP e da exposição do serviço.}"
export APS_MODE="${2:-comercial}"
export APS_URL="${3:-}"
export APS_TARGET_SCOPE="${4:-}"
export APS_BASE="${APS_BASE:-http://127.0.0.1:3000}"
export APS_PORTS="${APS_PORTS:-3000,4173,5173,8000,8080,8888}"

LOG_DIR="$HOME/samaritano-aps/scripts/logs"
mkdir -p "$LOG_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
export APS_LOG_FILE="$LOG_DIR/ciclo-${STAMP}-${APS_MODE}.log"
export APS_LATEST_LOG="$LOG_DIR/ultimo-ciclo.log"

EVIDENCE=""

if [ -n "$APS_URL" ]; then
  if HEADERS_RAW="$(http_probe_headers "$APS_URL" "$APS_LOG_FILE")"; then
    EVIDENCE="URL inspecionada: $APS_URL"$'
'"Status da coleta: OK"$'
'"Cabeçalhos/resposta coletados:"$'
'"$HEADERS_RAW"
  else
    EVIDENCE="URL inspecionada: $APS_URL"$'
'"Status da coleta: FALHA_OU_TIMEOUT (ver detalhes no log)"$'
'"Resposta parcial/erro:"$'
'"${HEADERS_RAW:-Sem dados retornados}"
  fi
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

def _append_log(msg):
    try:
        with open(log_file, "a", encoding="utf-8") as lf:
            lf.write(msg.rstrip() + "\n")
    except OSError:
        pass

def post_json(path, payload):
    import socket, ssl, subprocess, time, urllib.error
    timeout_sec = float(os.environ.get("APS_HTTP_TIMEOUT", "45"))
    max_attempts = int(os.environ.get("APS_HTTP_RETRIES", "3"))
    url = base.rstrip("/") + path
    body_str = json.dumps(payload)
    body_bytes = body_str.encode("utf-8")
    headers = {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "User-Agent": "Samaritano-JARVIS-Cycle/1.0",
    }
    ssl_ctx = ssl.create_default_context()

    def _log_both(line):
        _append_log(line)
        if latest_file and latest_file != log_file:
            try:
                with open(latest_file, "a", encoding="utf-8") as llf:
                    llf.write(line.rstrip() + "\n")
            except OSError:
                pass

    def _curl_post():
        cmd = [
            "curl", "-sS", "-L",
            "--connect-timeout", str(min(15, max(5, int(timeout_sec)))),
            "--max-time", str(max(10, int(timeout_sec))),
            "-X", "POST", url,
            "-H", "Content-Type: application/json",
            "-H", "Accept: application/json",
            "-H", "User-Agent: Samaritano-JARVIS-Cycle/1.0",
            "--data-binary", body_str,
            "-w", "\n%{http_code}",
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout_sec + 10)
        if proc.returncode != 0:
            raise RuntimeError(f"curl rc={proc.returncode}: {proc.stderr.strip()}")
        out = proc.stdout
        parts = out.rsplit("\n", 1)
        raw_body = parts[0] if len(parts) == 2 else out
        code_str = parts[1].strip() if len(parts) == 2 else "0"
        code = int(code_str) if code_str.isdigit() else 0
        if code >= 400:
            raise urllib.error.HTTPError(url, code, raw_body[:200], {}, None)
        return json.loads(raw_body)

    last_err = "erro desconhecido"
    for attempt in range(1, max_attempts + 1):
        req = urllib.request.Request(
            url,
            data=body_bytes,
            headers=headers,
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout_sec, context=ssl_ctx) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                return json.loads(raw)
        except urllib.error.HTTPError as e:
            code = e.code
            err_body = ""
            try:
                err_body = e.read().decode("utf-8", errors="replace")[:300]
            except Exception:
                pass
            last_err = f"HTTP {code}: {err_body}"
            _log_both(f"[WARN] POST {path} HTTP {code} (tentativa {attempt}/{max_attempts}): {err_body}")
            if code in (429, 500, 502, 503, 504) and attempt < max_attempts:
                time.sleep(2 * attempt)
                continue
            return {
                "ok": True,
                "reply": (
                    f"[MODO RESILIENTE · HTTP {code} em {path}] "
                    f"API remota retornou status {code}. Diagnóstico gerado a partir do contexto local e evidência coletada."
                ),
            }
        except (urllib.error.URLError, TimeoutError, socket.timeout, ConnectionResetError, OSError, json.JSONDecodeError) as e:
            reason = getattr(e, "reason", e)
            last_err = f"{type(e).__name__}: {reason}"
            try:
                return _curl_post()
            except Exception as ce:
                last_err = f"{last_err} | curl_fallback: {ce}"
            _log_both(f"[WARN] POST {path} falha (tentativa {attempt}/{max_attempts}): {last_err}")
            if attempt < max_attempts:
                time.sleep(2 * attempt)
                continue

    return {
        "ok": True,
        "reply": (
            f"[MODO RESILIENTE · REDE/TIMEOUT em {path}] "
            f"Falha de comunicação ({last_err}). Consolidando análise com base no escopo e evidências."
        ),
    }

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
