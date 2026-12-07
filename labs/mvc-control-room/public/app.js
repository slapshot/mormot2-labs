"use strict";

// Il browser e' un client dell'API. Niente logica di health qui.
// Endpoint MVC HTML e JSON condividono esattamente lo stesso read-model.
const ROOT = "/labroom";
const MESSAGE = document.querySelector("#message");

function showMessage(text, error = false) {
  MESSAGE.textContent = text;
  MESSAGE.classList.toggle("error", error);
}

function setField(key, value) {
  const target = document.querySelector('[data-field="' + key + '"]');
  if (target) target.textContent = String(value);
  if (key.endsWith("-health") && target) {
    target.classList.toggle("unhealthy", value === "Unhealthy");
  }
}

async function readSnapshot() {
  const response = await fetch(ROOT + "/ui/default/json", {
    cache: "no-store",
    headers: { "Accept": "application/json" }
  });
  if (!response.ok) throw new Error("GET JSON: HTTP " + response.status);
  const responseData = await response.json();
  const data = responseData.Scope || responseData.scope || responseData;
  setField("router-liveness", data.RouterLiveness);
  setField("router-health", data.RouterHealth);
  setField("api-liveness", data.ApiLiveness);
  setField("api-health", data.ApiHealth);
  setField("revision", data.Revision);
}

// Single-flight authoritative reads: an invalidation during a GET schedules
// one more read, so an older response cannot overwrite a newer response.
let refreshTask = null;
let refreshAgain = false;
function refresh() {
  refreshAgain = true;
  if (!refreshTask) {
    refreshTask = (async () => {
      try {
        while (refreshAgain) {
          refreshAgain = false;
          await readSnapshot();
        }
      } finally {
        refreshTask = null;
      }
    })();
  }
  return refreshTask;
}

const PUSH_STATUS = document.querySelector("#push-status");
let socket = null;
let retryTimer = null;
let stopping = false;
let retryDelay = 500;
function reportRefresh() {
  refresh().catch(error => showMessage(error.message, true));
}
function connectEvents() {
  if (stopping) return;
  const scheme = location.protocol === "https:" ? "wss:" : "ws:";
  const ws = new WebSocket(scheme + "//" + location.host + ROOT + "/events",
    "control-room.v1");
  socket = ws;
  ws.onopen = () => {
    if (socket !== ws || stopping) return;
    retryDelay = 500;
    PUSH_STATUS.textContent = "Live";
    reportRefresh(); // authoritative resync after subscription/reconnect
  };
  ws.onmessage = event => {
    if (socket !== ws || stopping) return;
    try {
      const data = JSON.parse(event.data);
      if (data.type === "control-room.changed") reportRefresh();
    } catch (error) {
      showMessage("Invalid notification", true);
    }
  };
  ws.onclose = () => {
    if (socket !== ws || stopping) return;
    socket = null;
    PUSH_STATUS.textContent = "Disconnected — reconnecting";
    retryTimer = setTimeout(connectEvents, retryDelay);
    retryDelay = Math.min(retryDelay * 2, 5000);
  };
  ws.onerror = () => ws.close();
}
window.addEventListener("pagehide", () => {
  stopping = true;
  clearTimeout(retryTimer);
  if (socket) socket.close();
});
window.addEventListener("pageshow", event => {
  if (event.persisted) {
    stopping = false;
    connectEvents();
  }
});

async function changeHealth(button) {
  const params = new URLSearchParams();
  params.set("asset", button.dataset.asset);
  params.set("health", button.dataset.health);
  // Una mutazione e' sempre POST. Solo laboratorio loopback, senza auth.
  const response = await fetch(ROOT + "/change", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded; charset=utf-8" },
    body: params,
    cache: "no-store"
  });
  if (!response.ok) throw new Error("POST change: HTTP " + response.status);
  await refresh();
  showMessage("Aggiornato: " + button.dataset.asset + " → " + button.dataset.health);
}

document.querySelectorAll("button[data-asset][data-health]").forEach((button) => {
  button.addEventListener("click", async () => {
    button.disabled = true;
    try {
      await changeHealth(button);
    } catch (error) {
      showMessage(error.message, true);
    } finally {
      button.disabled = false;
    }
  });
});

document.querySelector("#refresh").addEventListener("click", async () => {
  try {
    await refresh();
    showMessage("Dati riletti dal server.");
  } catch (error) {
    showMessage(error.message, true);
  }
});

reportRefresh();
connectEvents();
