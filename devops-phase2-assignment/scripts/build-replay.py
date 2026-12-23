#!/usr/bin/env python3
"""Builds lab-replay.html: a step-by-step replay of the Phase 2 lab.

Usage: python3 scripts/build-replay.py
Reads  evidence/server-results/*.txt   (the real output of run-on-server.sh)
Writes lab-replay.html                 (one self-contained file)

The commands and their output come only from the evidence files. What is written
here by hand is the story around them: the scene titles, the explanation text and
which part of the diagram is broken during a failure.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from importlib import import_module  # noqa: E402

HERE = Path(__file__).resolve().parent.parent
EVIDENCE = HERE / "evidence" / "server-results"
OUT = HERE / "lab-replay.html"

# What is broken during a failure: a node (n) or a link (l).
# Links: bn = browser-NGINX, nf = NGINX-frontend, nb = NGINX-backend, bd = backend-database
SCENES = [
    {"file": "03", "pick": ["All four services start and become healthy"],
     "title": "1. Everything works",
     "text": "Docker Compose starts four containers from one file. Each waits for the one it depends on to be healthy. NGINX is the only one with published ports.",
     "notice": "The database is on an internal network. Nothing outside the machine can reach it, and it cannot reach out.",
     "bad": []},
    {"file": "04", "pick": ["Only NGINX publishes ports", "Frontend through NGINX", "API through NGINX", "Client IP and headers reach the backend"],
     "title": "2. One door: NGINX",
     "text": "The browser talks only to NGINX. / goes to the frontend and /api/ goes to the backend. The backend still sees the real client IP, because NGINX passes it on in headers.",
     "notice": "Frontend, backend and database have no published ports at all.",
     "bad": []},
    {"file": "03", "pick": ["Data survives removing and recreating everything"],
     "title": "3. Data survives a full rebuild",
     "text": "Every container is removed and created again. The saved record is still there, because PostgreSQL stores it in a named volume, not in the container.",
     "notice": "Containers are disposable. Volumes are not.",
     "bad": []},
    {"file": "05", "pick": ["HTTP is redirected to HTTPS", "Security headers, and no version number", "The certificate is for the right name and not expired", "A 2 MB request is refused (limit 1 MB)", "Admin endpoint works from an allowed IP", "Admin endpoint is 403 from another IP"],
     "title": "4. HTTPS and security",
     "text": "HTTP is redirected to HTTPS, security headers are set, the version number is hidden, oversized requests are refused and the admin path only answers to an allowed address.",
     "notice": "The certificate is self-signed on purpose, so a browser warns. A real deployment uses a trusted CA.",
     "bad": []},
    {"file": "05", "pick": ["The config is valid", "A config with a syntax error is rejected and rolled back", "A valid config that breaks the site is also rolled back", "A missing file changes nothing"],
     "title": "5. Safe configuration changes",
     "text": "apply-nginx.sh tests a new config, reloads it, then calls the site. If any check fails it puts the old config back. The site stays up.",
     "notice": "Passing nginx -t is not enough: a valid file can still break the site, so the script checks the site too.",
     "bad": []},
    {"file": "10", "title": "6. Failure: the frontend is stopped",
     "text": "The frontend container stops. NGINX is fine but has nothing to forward to, so visitors get 502 Bad Gateway.",
     "notice": "502 means NGINX is working and the service behind it is not.", "bad": ["nf"]},
    {"file": "11", "title": "7. Failure: NGINX points to the wrong port",
     "text": "The backend is healthy, but NGINX forwards to port 5001 instead of 5000. The error log says connection refused.",
     "notice": "Test the service directly first. If it works there, the fault is in the proxy config.", "bad": ["nb"]},
    {"file": "12", "title": "8. Failure: the database data disappears",
     "text": "The database was recreated on a different volume, so it started empty. The old volume still exists, just not attached.",
     "notice": "docker inspect shows which volume a container uses.", "bad": ["db"]},
    {"file": "13", "title": "9. Failure: NGINX cannot resolve the backend",
     "text": "The backend is running but is no longer on the same network as NGINX, so its name does not resolve.",
     "notice": "Check the name resolves, then which networks the container is on.", "bad": ["nb"]},
    {"file": "14", "title": "10. Failure: the app cannot reach the database",
     "text": "A wrong password. The database is up and its name resolves, but the login is rejected, so the backend answers 503.",
     "notice": "Work down the chain: is it up, can I reach it, can I log in?", "bad": ["bd"]},
    {"file": "15", "title": "11. Failure: a container keeps restarting",
     "text": "An empty required setting makes the app exit. The restart policy starts it again, and it exits again. A second cause is shown too: the kernel killing it for using too much memory (exit 137).",
     "notice": "RestartCount, the exit code and the log together give the cause.", "bad": ["backend"]},
    {"file": "16", "title": "12. Failure: not reachable from outside",
     "text": "The published ports are bound to 127.0.0.1, so only the machine itself can connect. Another computer gets nothing.",
     "notice": "In a cloud setup the security group must also allow the port.", "bad": ["bn"]},
    {"file": "17", "title": "13. Failure: HTTPS stops after a certificate change",
     "text": "A new certificate was installed with the old key. NGINX cannot load the pair, so the container restarts in a loop.",
     "notice": "The log names the cause. Compare the public values of the key and the certificate.", "bad": ["nginx"]},
    {"file": "18", "title": "14. Everything is back to normal",
     "text": "After all eight failures the automatic test suite passes again. Every fix really restored normal behaviour.",
     "notice": "One command, tests/run-tests.sh, answers: is it healthy right now?", "bad": []},
]


def parse(path):
    """Steps with a title and a list of commands, each with its own output."""
    steps, cur = [], None
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("### "):
            continue
        if line.startswith("# ") and (cur is None or cur["done"]):
            cur = {"title": line[2:], "cmds": [], "done": False}
            steps.append(cur)
        elif cur and not cur["done"] and line.startswith("$ "):
            cur["cmds"].append({"c": line[2:], "o": []})
        elif cur and line.startswith("result="):
            cur["done"] = True
        elif cur and not cur["done"] and cur["cmds"]:
            cur["cmds"][-1]["o"].append(line)
    return steps


def clean(lines):
    text = "\n".join(lines).strip("\n")
    return re.sub(r"\x1b\[[0-9;]*m", "", text)


def build_scene(spec):
    path = next(EVIDENCE.glob(spec["file"] + "-*.txt"))
    steps = parse(path)
    if "pick" in spec:
        steps = [s for s in steps if s["title"] in spec["pick"]]
        missing = set(spec["pick"]) - {s["title"] for s in steps}
        if missing:
            raise SystemExit("Not found in %s: %s" % (path.name, missing))
    events = []
    for s in steps:
        broken = bool(spec["bad"]) and s["title"].startswith(("Break", "Investigate"))
        events.append({"t": s["title"], "k": [{"c": k["c"], "o": clean(k["o"])} for k in s["cmds"]], "bad": spec["bad"] if broken else []})
    return {"title": spec["title"], "text": spec["text"], "notice": spec["notice"], "events": events}


def main():
    if not EVIDENCE.is_dir():
        raise SystemExit("No results in %s. Run: sudo bash run-on-server.sh" % EVIDENCE)
    scenes = [build_scene(s) for s in SCENES]
    total = sum(len(e["k"]) for s in scenes for e in s["events"])
    data = json.dumps(scenes, ensure_ascii=False).replace("</", "<\\/")
    page = import_module("replay_template").TEMPLATE.replace("@@DATA@@", data).replace("@@TOTAL@@", str(total))
    OUT.write_text(page, encoding="utf-8", newline="\n")
    print("wrote %s: %d scenes, %d real commands" % (OUT.name, len(scenes), total))


if __name__ == "__main__":
    main()
