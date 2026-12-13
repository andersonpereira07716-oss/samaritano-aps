# Caso de Exemplo — Antes e Depois (Samaritano APS)

**Alvo de laboratório (simulado):** `http://127.0.0.1:8080` (ambiente de demonstração controlado)  
**API de apoio em produção:** `https://samaritano-aps.onrender.com`  
**Interface web:** `https://samaritano-aps.surge.sh`

## 1. ANTES (Diagnóstico Inicial)
- **Acesso:** Dependência de serviço local (`127.0.0.1`), sem persistência externa para demonstração remota.
- **CORS:** Configuração ampla (`Access-Control-Allow-Origin: *`), permitindo leitura cross-origin irrestrita em cenários de navegador.
- **Headers HTTP:** Ausência de `X-Content-Type-Options: nosniff` em respostas JSON/estáticas.

## 2. INTERVENÇÃO (Hardening e Migração)
- Publicação do backend com `PORT` dinâmico, bind em `0.0.0.0` e `ALLOWED_ORIGIN=https://samaritano-aps.surge.sh`.
- Configuração de `window.APS_API_BASE` em `dist/aps-config.js` e publicação do bundle em `samaritano-aps.surge.sh`.
- Padronização dos cabeçalhos de resposta (`Access-Control-Allow-Origin` específico e `X-Content-Type-Options: nosniff`).

## 3. DEPOIS (Validação Pós-Ajuste)
- Endpoint `/api/health` respondendo em `HTTP/2 200` com `access-control-allow-origin: https://samaritano-aps.surge.sh` e `x-content-type-options: nosniff`.
- Front-end em `https://samaritano-aps.surge.sh` configurado para consumir a API em nuvem sem depender de `127.0.0.1`.
- Caso pronto para demonstração segura, reprodutível e sem exposição de dados sensíveis.
