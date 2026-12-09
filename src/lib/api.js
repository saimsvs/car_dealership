// Tiny fetch wrapper. Relative URLs work in dev (Vite proxy) and
// on Vercel (same domain). Throws with the server's error message
// so screens can show e.g. "CNIC ... expired" from the trigger.
async function request(method, url, body) {
  const res = await fetch(url, {
    method,
    headers: body ? { 'Content-Type': 'application/json' } : undefined,
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || `HTTP ${res.status}`);
  return data;
}

export const api = {
  get: (url) => request('GET', url),
  post: (url, body) => request('POST', url, body),
  patch: (url, body) => request('PATCH', url, body),
  put: (url, body) => request('PUT', url, body),
  del: (url) => request('DELETE', url),
};

export const money = (n) =>
  n == null ? '' : 'Rs ' + Number(n).toLocaleString('en-PK', { maximumFractionDigits: 0 });

export const day = (d) => (d ? String(d).slice(0, 10) : '');
