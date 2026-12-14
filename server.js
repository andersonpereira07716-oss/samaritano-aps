const http = require("http");
const fs = require("fs");
const path = require("path");

const PORT = Number(process.env.PORT) || 3000;
const HOST = process.env.HOST || "0.0.0.0";
const DEFAULT_ALLOWED_ORIGINS = [
  "https://samaritano-aps.surge.sh",
  "https://jarvis-aps.surge.sh",
];

const ENV_ALLOWED_ORIGINS = (process.env.ALLOWED_ORIGIN || "")
  .split(",")
  .map((item) => item.trim())
  .filter(Boolean);

const EFFECTIVE_ALLOWED_ORIGINS = Array.from(
  new Set([...DEFAULT_ALLOWED_ORIGINS, ...ENV_ALLOWED_ORIGINS])
);
const PROMPT_FILE = path.join(__dirname, "prompts", "system_samaritano.txt");

function loadSystemPrompt() {
  try {
    if (fs.existsSync(PROMPT_FILE)) {
      return fs.readFileSync(PROMPT_FILE, "utf8").trim();
    }
  } catch (_) {}
  return "";
}

const SYSTEM_PROMPT = loadSystemPrompt();

function resolveAllowedOrigin(req) {
  const origin = req && req.headers ? String(req.headers.origin || "").trim() : "";
  if (origin && EFFECTIVE_ALLOWED_ORIGINS.includes(origin)) {
    return origin;
  }
  return EFFECTIVE_ALLOWED_ORIGINS[0];
}

function setCors(req, res) {
  const allowOrigin = resolveAllowedOrigin(req);
  res.setHeader("Access-Control-Allow-Origin", allowOrigin);
  res.setHeader("Vary", "Origin");
  res.setHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type, Authorization");
  res.setHeader("X-Content-Type-Options", "nosniff");
}

function buildSamaritanoReply(mode, message) {
  const clean = (message || "").trim() || "Revisão base de headers HTTP, CORS e exposição de serviço.";
  const promptNote = SYSTEM_PROMPT ? "Diretriz: system_samaritano.txt carregada\n" : "";
  return (
    `[SAMARITANO · MODO: ${(mode || "Pessoal").toUpperCase()}]\n` +
    promptNote +
    `Cenário avaliado: ${clean}\n` +
    `Pontos de atenção:\n` +
    `1. Validar headers de segurança (Content-Security-Policy, X-Content-Type-Options, X-Frame-Options) conforme o tipo de resposta.\n` +
    `2. Verificar políticas de CORS e verbos HTTP permitidos nas rotas.\n` +
    `3. Conferir exposição de portas/interfaces e o escopo declarado do alvo.`
  );
}

function buildJarvisReply(mode, message, fix) {
  const prefix = fix ? "[JARVIS · CORREÇÃO / HARDENING]" : "[JARVIS · PLANO DE DEFESA]";
  return (
    `${prefix} (Modo: ${mode || "Pessoal"})\n` +
    `1. Restringir origens de CORS apenas aos domínios autorizados necessários.\n` +
    `2. Aplicar headers adequados ao contexto (HTML vs. JSON e HTTPS) e evitar exposição desnecessária.\n` +
    `3. Revalidar a resposta após aplicar a correção.` +
    (message ? `\nReferência: ${String(message).trim().slice(0, 900)}` : "")
  );
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let raw = "";
    req.on("data", (chunk) => {
      raw += chunk;
      if (raw.length > 1e6) reject(new Error("Payload muito grande"));
    });
    req.on("end", () => {
      if (!raw.trim()) return resolve({});
      try {
        resolve(JSON.parse(raw));
      } catch (err) {
        reject(err);
      }
    });
    req.on("error", reject);
  });
}

const server = http.createServer(async (req, res) => {
  setCors(req, res);

  if (req.method === "OPTIONS") {
    res.writeHead(204);
    return res.end();
  }

  const routePath = (req.url || "/").split("?")[0];

  if (routePath === "/api/health") {
    if (req.method !== "GET" && req.method !== "HEAD") {
      res.writeHead(405, { "Content-Type": "application/json; charset=utf-8" });
      return res.end(JSON.stringify({ ok: false, error: "Method Not Allowed" }));
    }
    res.writeHead(200, { "Content-Type": "application/json; charset=utf-8" });
    return res.end(JSON.stringify({ ok: true, status: "online", service: "samaritano-aps-api" }));
  }

  if (req.method === "POST" && (routePath === "/api/samaritano" || routePath === "/api/chat")) {
    try {
      const body = await readJsonBody(req);
      const mode = body.mode || "Pessoal";
      const message = body.message || "";
      const reply =
        routePath === "/api/samaritano"
          ? buildSamaritanoReply(mode, message)
          : buildJarvisReply(mode, message, Boolean(body.fix));

      res.writeHead(200, { "Content-Type": "application/json; charset=utf-8" });
      return res.end(JSON.stringify({ ok: true, reply }));
    } catch (_) {
      res.writeHead(400, { "Content-Type": "application/json; charset=utf-8" });
      return res.end(JSON.stringify({ ok: false, error: "JSON inválido" }));
    }
  }

  res.writeHead(404, { "Content-Type": "application/json; charset=utf-8" });
  res.end(JSON.stringify({ ok: false, error: "Not Found" }));
});

server.listen(PORT, HOST, () => {
  console.log(`Samaritano APS API escutando em http://${HOST}:${PORT}`);
});
