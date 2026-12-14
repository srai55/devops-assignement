// The browser calls /api/... on the same address. NGINX sends it to the backend.
async function load() {
  const status = document.getElementById('status');
  try {
    const res = await fetch('/api/messages');
    if (!res.ok) throw new Error(res.status);
    const list = document.getElementById('list');
    list.textContent = '';
    for (const m of await res.json()) {
      const li = document.createElement('li');
      li.textContent = m.text;
      list.appendChild(li);
    }
    status.textContent = 'connected';
  } catch (e) {
    status.textContent = 'not reachable (' + e.message + ')';
  }
}
document.getElementById('form').addEventListener('submit', async (event) => {
  event.preventDefault();
  const input = document.getElementById('text');
  await fetch('/api/messages', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ text: input.value }),
  });
  input.value = '';
  load();
});
load();
