#!/usr/bin/env python3
"""Tiny demo app. Usage: server.py frontend|api   (frontend=3000, api=5000, localhost only)."""
import json, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROLE = sys.argv[1] if len(sys.argv) > 1 else "frontend"
PORT = {"frontend": 3000, "api": 5000}[ROLE]


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if ROLE == "frontend":
            self.reply(200, "text/html", "<h1>Company App frontend</h1>\n")
        elif self.path in ("/health", "/api/health"):
            self.reply(200, "application/json", json.dumps({"status": "ok"}))
        elif self.path.startswith("/api/"):
            self.reply(200, "application/json", json.dumps({
                "service": "api", "path": self.path,
                "host": self.headers.get("Host"),
                "x_real_ip": self.headers.get("X-Real-IP"),
                "x_forwarded_for": self.headers.get("X-Forwarded-For"),
                "x_forwarded_proto": self.headers.get("X-Forwarded-Proto")}))
        else:
            self.reply(404, "application/json", json.dumps({"error": "not found"}))

    def reply(self, code, ctype, text):
        body = text.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
