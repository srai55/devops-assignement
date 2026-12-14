// Frontend web server (port 3000). Serves the page and can test the link to the backend.
const http = require('http');
const fs = require('fs');
const path = require('path');

const PORT = 3000;
const BACKEND_URL = process.env.BACKEND_URL || 'http://backend:5000';
const FILES = {
  '/': ['index.html', 'text/html'],
  '/app.js': ['app.js', 'application/javascript'],
};

const server = http.createServer(async (req, res) => {
  const url = req.url.split('?')[0];
  if (url === '/health') return send(res, 200, 'text/plain', 'ok\n');   // not logged: it runs every 10s
  console.log(`${req.method} ${url}`);
  if (url === '/backend-check') {
    // Container-to-container call, using the backend's name (not an IP).
    try {
      const reply = await fetch(`${BACKEND_URL}/api/health`, { signal: AbortSignal.timeout(3000) });
      return send(res, reply.status, 'application/json', await reply.text());
    } catch (error) {
      return send(res, 502, 'text/plain', `cannot reach ${BACKEND_URL}: ${error.cause?.code || error.name}\n`);
    }
  }
  const file = FILES[url];
  if (!file) return send(res, 404, 'text/plain', 'not found\n');
  send(res, 200, file[1], fs.readFileSync(path.join(__dirname, 'dist', file[0])));
});

function send(res, code, type, body) {
  res.writeHead(code, { 'Content-Type': type });
  res.end(body);
}

// "docker stop" sends SIGTERM. Close cleanly instead of waiting to be killed.
process.on('SIGTERM', () => server.close(() => process.exit(0)));
server.listen(PORT, '0.0.0.0', () => console.log(`frontend listening on ${PORT}`));
