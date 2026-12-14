(function () {
  var host = (window.location && window.location.hostname) || "";
  var isJarvis = host.toLowerCase().indexOf("jarvis") !== -1;
  window.APS_PERSONA = isJarvis ? "jarvis" : "samaritano";
  window.APS_API_BASE = window.APS_API_BASE || (
    ["localhost", "127.0.0.1"].indexOf(host) !== -1
      ? "http://127.0.0.1:3000"
      : "https://samaritano-aps.onrender.com"
  );
  window.APS_ENDPOINT = isJarvis ? "/api/chat" : "/api/samaritano";
})();
