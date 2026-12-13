#!/data/data/com.termux/files/usr/bin/bash
set -e

IN_FILE="${1:-$HOME/samaritano-aps/scripts/logs/ultimo-ciclo.log}"
LOG_DIR="$HOME/samaritano-aps/scripts/logs"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT_FILE="${2:-$LOG_DIR/relatorio-red-blue.md}"
HIST_FILE="$LOG_DIR/relatorio-${STAMP}.md"

if [ ! -f "$IN_FILE" ]; then
  echo "Arquivo de log não encontrado: $IN_FILE"
  exit 1
fi

export APS_IN_FILE="$IN_FILE"
export APS_OUT_FILE="$OUT_FILE"
export APS_HIST_FILE="$HIST_FILE"

python3 - << 'PYEOF'
import os

in_path = os.environ["APS_IN_FILE"]
out_path = os.environ["APS_OUT_FILE"]
hist_path = os.environ["APS_HIST_FILE"]
raw = open(in_path, encoding="utf-8").read()

def extract_between(text, start_marker, end_marker=None):
    if start_marker not in text:
        return ""
    part = text.split(start_marker, 1)[1]
    if end_marker and end_marker in part:
        part = part.split(end_marker, 1)[0]
    return part.strip()

data_hora = extract_between(raw, "DATA/HORA:", "\nMODO:")
modo = extract_between(raw, "MODO:", "\nPROMPT:")
prompt = extract_between(raw, "PROMPT:", "\nEVIDENCIA:")
evidencia = extract_between(raw, "EVIDENCIA:", "\n=== [SAMARITANO")
sam = extract_between(raw, "=== [SAMARITANO · ATAQUE/AUDITORIA] ===", "=== [JARVIS · DEFESA/CORREÇÃO] ===")
jarvis = extract_between(raw, "=== [JARVIS · DEFESA/CORREÇÃO] ===", None)

md = (
    "# Relatório Técnico — Ciclo Red → Blue\n\n"
    f"- **Data/Hora:** {data_hora}\n"
    f"- **Modo:** {modo}\n"
    f"- **Escopo / Consulta:** {prompt}\n\n"
    "## 1. Evidência Coletada\n"
    "```text\n"
    f'{evidencia if evidencia else "Nao informada"}\n'
    "```\n\n"
    "## 2. Análise Ofensiva (Samaritano)\n"
    f"{sam}\n\n"
    "## 3. Plano de Defesa e Correção (JARVIS)\n"
    f"{jarvis}\n\n"
    "## 4. Checklist de Validação Pós-Ajuste\n"
    "- [ ] Configuração aplicada no ambiente alvo autorizado\n"
    "- [ ] Re-teste de cabeçalhos, portas ou permissões executado\n"
    "- [ ] Sem regressão funcional na aplicação ou API\n"
)

for target in (out_path, hist_path):
    open(target, "w", encoding="utf-8").write(md)

print("Relatório atualizado em:", out_path)
print("Cópia histórica salva em:", hist_path)
PYEOF
