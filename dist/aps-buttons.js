(() => {
  const state = {
    mode: "Pessoal",
    lastDiagnosis: "",
    apiBase: window.APS_API_BASE || ""
  };

  function showToast(msg) {
    let toast = document.getElementById("aps-toast");
    if (!toast) {
      toast = document.createElement("div");
      toast.id = "aps-toast";
      toast.style.cssText =
        "position:fixed;bottom:18px;left:50%;transform:translateX(-50%);" +
        "background:#111827;color:#f9fafb;border:1px solid #374151;" +
        "padding:10px 14px;border-radius:10px;font-size:13px;z-index:9999;" +
        "box-shadow:0 8px 24px rgba(0,0,0,.45);max-width:90vw;text-align:center;";
      document.body.appendChild(toast);
    }
    toast.textContent = msg;
    toast.style.display = "block";
    clearTimeout(toast._timer);
    toast._timer = setTimeout(() => {
      toast.style.display = "none";
    }, 2800);
  }

  function findTextarea() {
    return document.querySelector("textarea");
  }

  function findOutputBox() {
    const headings = Array.from(document.querySelectorAll("h1,h2,h3,h4,div,span,p"));
    const label = headings.find((el) => /diagn[oó]stico ofensivo/i.test(el.textContent || ""));
    if (label && label.parentElement) {
      const candidates = Array.from(label.parentElement.querySelectorAll("p,pre,div")).filter(
        (el) => el !== label && !el.querySelector("button") && (el.textContent || "").trim().length > 0
      );
      if (candidates.length) return candidates[candidates.length - 1];
    }
    return document.querySelector("[data-output], .diagnostico-saida, pre");
  }

  function setDiagnosisText(text) {
    state.lastDiagnosis = text;
    const box = findOutputBox();
    if (box) {
      box.textContent = text;
    } else {
      showToast("Diagnóstico atualizado.");
    }
  }

  async function callBackendOrFallback(endpoint, payload, localFallbackFn) {
    if (state.apiBase) {
      try {
        const res = await fetch(`${state.apiBase}${endpoint}`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(payload)
        });
        if (res.ok) {
          const data = await res.json();
          if (data && (data.reply || data.result || data.message)) {
            return data.reply || data.result || data.message;
          }
        }
      } catch (_) {}
    }
    return localFallbackFn();
  }

  function localSamaritanoAudit(scenario) {
    const clean = scenario.trim() || "Revisão base de headers HTTP, CORS e exposição do serviço.";
    return (
      `[SAMARITANO · MODO: ${state.mode.toUpperCase()}]\n` +
      `Cenário: ${clean}\n` +
      `Pontos de atenção:\n` +
      `1. Validar headers de segurança (CSP, X-Content-Type-Options, X-Frame-Options) conforme o tipo de resposta.\n` +
      `2. Verificar CORS permissivo (Access-Control-Allow-Origin: *) em endpoints sensíveis.\n` +
      `3. Conferir exposição de portas e interfaces (127.0.0.1 vs. rede externa).`
    );
  }

  function localJarvisDefense(baseText, fixMode) {
    const prefix = fixMode ? "[JARVIS · CORREÇÃO / HARDENING]" : "[JARVIS · PLANO DE DEFESA]";
    return (
      `${prefix} (Modo: ${state.mode})\n` +
      `1. Restringir origens de CORS apenas aos domínios autorizados.\n` +
      `2. Configurar headers adequados e evitar exposição desnecessária de serviços locais/internos.\n` +
      `3. Revalidar a resposta após aplicar o ajuste.` +
      (baseText ? `\nReferência: ${baseText.slice(0, 280)}` : "")
    );
  }

  function bindAllButtons() {
    const presets = {
      "auditar api node":
        "Escopo: RENDER CLOUD / LAB AUTORIZADO (samaritano-aps.onrender.com). Audite API Node em https://samaritano-aps.onrender.com/api/health: resposta 405, CORS (*), endpoints remotos e headers de segurança.",
      "checklist pwa / cors":
        "Audite aplicação web/PWA e API quanto a políticas CORS, headers de segurança, cache/Service Worker e isolamento de origem."
    };

    document.querySelectorAll("button").forEach((btn) => {
      if (btn.dataset.apsBound === "1") return;
      btn.dataset.apsBound = "1";

      const label = (btn.textContent || "").replace(/\s+/g, " ").trim().toLowerCase();

      btn.addEventListener("click", async (ev) => {
        ev.preventDefault();
        const ta = findTextarea();

        if (label === "pessoal" || label === "android / rede" || label === "web / api") {
          state.mode = btn.textContent.trim();
          document.querySelectorAll("button").forEach((b) => {
            const t = (b.textContent || "").replace(/\s+/g, " ").trim().toLowerCase();
            if (["pessoal", "android / rede", "web / api"].includes(t)) {
              b.classList.toggle("active", b === btn);
            }
          });
          showToast(`Modo: ${state.mode}`);
          return;
        }

        if (presets[label] && ta) {
          ta.value = presets[label];
          ta.dispatchEvent(new Event("input", { bubbles: true }));
          showToast(`Modelo carregado: ${btn.textContent.trim()}`);
          return;
        }

        if (label === "limpar") {
          if (ta) {
            ta.value = "";
            ta.dispatchEvent(new Event("input", { bubbles: true }));
          }
          setDiagnosisText("Pronto para auditoria em ambiente próprio ou autorizado.");
          showToast("Campos limpos.");
          return;
        }

        if (label.includes("executar") || label.includes("análise") || label.includes("analise")) {
          const promptText = ta ? ta.value : "";
          setDiagnosisText("Executando análise com Samaritano...");
          const reply = await callBackendOrFallback(
            "/api/samaritano",
            { mode: state.mode, message: promptText },
            () => localSamaritanoAudit(promptText)
          );
          setDiagnosisText(reply);
          return;
        }

        if (label.includes("jarvis") || label.includes("corrigir")) {
          const fixMode = label.includes("corrigir");
          const baseText = (ta && ta.value.trim()) || state.lastDiagnosis || (findOutputBox()?.textContent || "");
          setDiagnosisText(fixMode ? "Gerando correção com JARVIS..." : "Gerando defesa com JARVIS...");
          const reply = await callBackendOrFallback(
            "/api/chat",
            { mode: state.mode, message: baseText, fix: fixMode },
            () => localJarvisDefense(baseText, fixMode)
          );
          setDiagnosisText(reply);
          return;
        }

        if (label === "copiar") {
          const text = state.lastDiagnosis || (findOutputBox()?.textContent || "").trim();
          if (!text) return showToast("Nada para copiar.");
          try {
            await navigator.clipboard.writeText(text);
          } catch (_) {
            const aux = document.createElement("textarea");
            aux.value = text;
            document.body.appendChild(aux);
            aux.select();
            document.execCommand("copy");
            document.body.removeChild(aux);
          }
          showToast("Diagnóstico copiado.");
          return;
        }

        if (label === "whatsapp") {
          const text = state.lastDiagnosis || (findOutputBox()?.textContent || "").trim();
          const url = "https://wa.me/?text=" + encodeURIComponent(text.slice(0, 1500));
          window.open(url, "_blank", "noopener,noreferrer");
          showToast("Abrindo WhatsApp...");
        }
      });
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", bindAllButtons);
  } else {
    bindAllButtons();
  }
})();
