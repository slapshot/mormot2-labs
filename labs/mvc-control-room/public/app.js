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

async function refresh() {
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

refresh().catch((error) => showMessage(error.message, true));
