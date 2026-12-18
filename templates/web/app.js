const statusEl = document.querySelector("#status");
const outEl = document.querySelector("#out");
const button = document.querySelector("#ping");

async function api(path, options) {
  const res = await fetch(path, options);
  if (!res.ok) throw new Error(`${res.status} ${res.statusText}`);
  return res.json();
}

async function health() {
  try {
    const data = await api("/api/health");
    statusEl.textContent = data.ok ? "API online" : "API degraded";
    statusEl.classList.toggle("ok", Boolean(data.ok));
  } catch (err) {
    statusEl.textContent = `API offline: ${err.message}`;
  }
}

button.addEventListener("click", async () => {
  outEl.textContent = "calling…";
  try {
    const data = await api("/api/hello");
    outEl.textContent = JSON.stringify(data, null, 2);
  } catch (err) {
    outEl.textContent = `error: ${err.message}`;
  }
});

health();
