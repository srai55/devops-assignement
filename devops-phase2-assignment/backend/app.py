"""Backend API (port 5000). Stores short messages in PostgreSQL."""
import os
import sys
import time

import psycopg
from flask import Flask, jsonify, request

# Fail fast: without these the app cannot work, so stop with a clear message.
REQUIRED = ["DB_HOST", "DB_NAME", "DB_USER", "DB_PASSWORD"]
missing = [name for name in REQUIRED if not os.environ.get(name)]
if missing:
    print(f"FATAL: missing environment variable(s): {', '.join(missing)}", file=sys.stderr)
    sys.exit(1)

app = Flask(__name__)


def connect():
    # DB_HOST is a container or service name. Docker DNS turns it into an IP.
    return psycopg.connect(
        host=os.environ["DB_HOST"], port=os.environ.get("DB_PORT", "5432"),
        dbname=os.environ["DB_NAME"], user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"], connect_timeout=3)


def ensure_table():
    """Create the table if it is missing, so the app does not crash if the database starts late."""
    with connect() as conn:
        # The lock stops two workers creating the table at the same moment.
        conn.execute("SELECT pg_advisory_xact_lock(1)")
        conn.execute("CREATE TABLE IF NOT EXISTS messages ("
                     "id serial PRIMARY KEY, text text NOT NULL, "
                     "created_at timestamptz NOT NULL DEFAULT now())")


@app.errorhandler(psycopg.OperationalError)
def database_down(error):
    print(f"database error: {error}", file=sys.stderr, flush=True)
    return jsonify(status="error", database="unreachable"), 503


@app.get("/api/health")
def health():
    """Liveness: is the process answering? Does not touch the database."""
    return jsonify(status="ok", version=os.environ.get("APP_VERSION", "1"))


@app.get("/api/ready")
def ready():
    """Readiness: can the app really do its job (reach the database)?"""
    ensure_table()
    with connect() as conn:
        conn.execute("SELECT 1")
    return jsonify(status="ok", database="connected")


def read_text():
    """Return the message text, or None if the request is not acceptable."""
    try:
        text = request.get_json(silent=True)["text"].strip()
        text.encode()                      # rejects broken unicode characters
    except (TypeError, KeyError, AttributeError, UnicodeError, RecursionError):
        return None                        # not JSON, not an object, or "text" is not a string
    if not 1 <= len(text) <= 200 or "\x00" in text:     # PostgreSQL cannot store NUL
        return None
    return text


@app.route("/api/messages", methods=["GET", "POST"])
def messages():
    ensure_table()
    if request.method == "POST":
        text = read_text()
        if text is None:
            return jsonify(error="text must be 1 to 200 characters"), 400
        with connect() as conn:
            row = conn.execute("INSERT INTO messages (text) VALUES (%s) RETURNING id", (text,)).fetchone()
        return jsonify(id=row[0], text=text), 201
    with connect() as conn:
        rows = conn.execute("SELECT id, text FROM messages ORDER BY id DESC LIMIT 20").fetchall()
    return jsonify([{"id": r[0], "text": r[1]} for r in rows])


@app.get("/api/whoami")
def whoami():
    """Shows the headers NGINX passed on, to prove the real client IP arrives."""
    return jsonify({h: request.headers.get(h) for h in
                    ["Host", "X-Real-IP", "X-Forwarded-For", "X-Forwarded-Proto"]})


@app.get("/api/admin/status")
def admin_status():
    """Sensitive endpoint. NGINX allows only listed IPs."""
    return jsonify(admin=True, db_host=os.environ["DB_HOST"])
