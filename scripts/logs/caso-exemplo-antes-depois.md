# Caso de Exemplo: Antes e Depois — Samaritano APS & JARVIS APS

- **Data de referência:** 2026-12-14
- **Backend em produção:** `https://samaritano-aps.onrender.com`
- **Domínios front-end no Surge:**
  - `https://samaritano-aps.surge.sh` (`~/samaritano-aps/dist`)
  - `https://jarvis-aps.surge.sh` (`~/meu-jarvis/dist-surge`)
- **Branch / Commit validado:** `main` (`35e7c53`)

---

## 1. Antes

- **`APS_BASE` em `scripts/ciclo-red-blue.sh`:** fallback local (`127.0.0.1:3000`) interferia ou limitava o roteamento direto contra a API hospedada no Render.
- **Publicação unificada / sobreposta no Surge:** o deploy dual publicava a mesma pasta `dist/` do Samaritano em ambos os domínios, fazendo `jarvis-aps.surge.sh` exibir a interface do Samaritano com rótulos adaptados em vez da aplicação completa do **SISTEMA INTELIGENTE JARVIS APS** (`~/meu-jarvis/dist-surge`).
- **Risco de chamadas cross-origin:** `jarvis-aps.surge.sh` precisa ser considerado no `OPTIONS` / CORS da API no Render caso o front-end do JARVIS faça requisições diretas ao backend.

---

## 2. Depois

- **Correção de `APS_BASE`:** `scripts/ciclo-red-blue.sh` passou a respeitar `APS_BASE="https://samaritano-aps.onrender.com"` sem fallback indevido para `127.0.0.1:3000`.
- **Separação real dos front-ends no Surge (`scripts/deploy-dual-surge.sh`):**
  - `jarvis-aps.surge.sh` publica `~/meu-jarvis/dist-surge` (`HTTP 200`, título `JARVIS APS`, marcador `SISTEMA INTELIGENTE`).
  - `samaritano-aps.surge.sh` publica `~/samaritano-aps/dist` (`HTTP 200`, título `SAMARITANO APS · Red Team & Auditoria`, marcador `SAMARITANO APS`).
- **Validação da API no Render:**
  - `GET /api/health` -> `HTTP 200`
  - `POST /api/samaritano` -> `ok=True`
  - `POST /api/chat` -> `ok=True`
- **Ciclo Red/Blue validado em produção:**
  - Executado contra `https://samaritano-aps.onrender.com/api/health` no modo `comercial`.
  - Gerou `scripts/logs/ciclo-20261214-065941-comercial.log` e atualizou `scripts/logs/ultimo-ciclo.log` com coleta `OK`, achados/pontos de atenção do **Samaritano** e plano de defesa do **JARVIS**.

---

## 3. Pontos de Atenção em Aberto

1. **CORS preflight para `https://jarvis-aps.surge.sh`:** teste `OPTIONS` em `/api/chat` com `Origin: https://jarvis-aps.surge.sh` retornou `Access-Control-Allow-Origin: https://samaritano-aps.surge.sh`; revisar a lista de origens permitidas no backend quando necessário.
2. **Rodapé `Referência:` no bloco do JARVIS:** o trecho `Referência: ... Escopo declarado` vem da string `reply` retornada por `/api/chat` no Render, não de truncamento em `scripts/ciclo-red-blue.sh`.
