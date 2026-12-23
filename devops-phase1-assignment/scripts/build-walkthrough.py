#!/usr/bin/env python3
"""Builds lab-walkthrough.html from the real output of run-on-server.sh.

Usage: python3 scripts/build-walkthrough.py
Reads  evidence/server-results/*.txt
Writes lab-walkthrough.html (one self-contained file, no internet needed)

The commands, the output and the PASS/FAIL result come from the evidence files, and so do the
short explanations on each step (the "%" lines, written in run-on-server.sh). The intro of each
assignment below is written by hand. The page engine is shared: tools/walkthrough_page.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE.parent / "tools"))
from walkthrough_page import parse, step_data, write_page  # noqa: E402

EVIDENCE = HERE / "evidence" / "server-results"

DIAGRAM = '''<svg viewBox="0 0 860 190" font-family="system-ui,sans-serif" font-size="14"><defs><marker id="a" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8z" fill="#5b6478"/></marker></defs>
<rect x="10" y="65" width="120" height="60" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="70" y="100" text-anchor="middle">Client</text>
<rect x="250" y="65" width="150" height="60" rx="10" fill="#1f6feb"/><text x="325" y="92" text-anchor="middle" fill="#fff" font-weight="700">NGINX</text><text x="325" y="112" text-anchor="middle" fill="#fff" font-size="12">80 to 443 / TLS</text>
<rect x="540" y="15" width="170" height="60" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="625" y="42" text-anchor="middle">Frontend</text><text x="625" y="62" text-anchor="middle" font-size="12" fill="#5b6478">127.0.0.1:3000</text>
<rect x="540" y="115" width="170" height="60" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="625" y="142" text-anchor="middle">API</text><text x="625" y="162" text-anchor="middle" font-size="12" fill="#5b6478">127.0.0.1:5000</text>
<path d="M130 95 H248" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/><path d="M400 85 L538 50" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/><path d="M400 105 L538 140" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/>
<text x="190" y="85" text-anchor="middle" font-size="12" fill="#5b6478">firewall</text><text x="480" y="60" font-size="12" fill="#5b6478">/</text><text x="470" y="138" font-size="12" fill="#5b6478">/api/</text>
<text x="430" y="186" text-anchor="middle" font-size="12" fill="#5b6478">Runs as user companyapp under /opt/company-app / watched by the health script / backed up daily</text></svg>'''

# One entry per group of steps: how its heading starts -> tag, intro, folder with the files.
INTROS = [
    ("ASSIGNMENT 1 (Linux): users", "A1", "linux/",
     "Three groups, four users and a companyapp service account. Folders under /opt/company-app use setgid and ACLs. "
     "A test proves every allow and deny rule, then the classic 'in the group but cannot write' fault is reproduced and fixed."),
    ("ASSIGNMENT 1 (Linux): disk", "A1", "linux/disk-and-process.md",
     "How full is the disk, which folder is the biggest, and which processes use the most CPU and memory. "
     "The commands are df, du and ps, with a note on what is safe to clean."),
    ("ASSIGNMENTS 4 + 5", "A4+5", "nginx/",
     "NGINX is the only way in. It redirects HTTP to HTTPS, serves the frontend on /, and forwards /api/ to the API "
     "with the real client IP in headers. Both backends only listen on 127.0.0.1."),
    ("ASSIGNMENT 2", "A2", "bash/",
     "server-health.sh checks CPU, memory, disk, NGINX, ports 80/443 and the backend. Healthy exits 0, a critical failure "
     "exits 1. Here NGINX is stopped on purpose and the script catches it."),
    ("ASSIGNMENT 1 (Linux): scheduled", "A1", "linux/",
     "Every backup is a new timestamped archive, written as .partial, checked, then renamed. "
     "Restore goes to a new folder and is compared with the live app."),
    ("ASSIGNMENT 3", "A3", "networking/",
     "A firewall rule drops ports 80/443 from a lab client only. The client times out and tcpdump shows SYN with no SYN-ACK, "
     "so the packets arrive and the host drops them. Deleting the rule fixes it."),
]

CONFIG = {
    "page_title": "DevOps Phase 1: lab walkthrough",
    "sub": 'One server, one app. Each step builds on the one before it, and one script runs them all. '
           '{passed} of {total} steps passed. '
           '<a href="lab-two-machines.html" style="font-weight:600">See it as two machines, Client and Server &rarr;</a>',
    "live": '<a href="https://localhost/" target="_blank">Open the live app</a>'
            '<a class="alt" href="https://localhost/api/hello" target="_blank">Live API response</a>'
            '<a class="alt" href="http://localhost/" target="_blank">HTTP (redirects to HTTPS)</a>',
    "note": "The certificate is self-signed on purpose, so the browser warns. Choose Advanced, then Continue. "
            "The links work while the WSL lab is running.",
    "diagram": DIAGRAM,
    "run": "sudo ./run-on-server.sh",
}


def intro_for(group):
    for start, tag, folder, text in INTROS:
        if group.startswith(start):
            return tag, folder, text
    return "00", "", "Which machine this was run on, so the results can be reproduced."


def main():
    files = sorted(EVIDENCE.glob("[0-9][0-9]-*.txt"))
    if not files:
        raise SystemExit("No results in %s. Run: sudo ./run-on-server.sh" % EVIDENCE)
    sections = []
    for f in files:
        groups = {}
        for s in parse(f):
            groups.setdefault(s["group"], []).append(step_data(s))
        for group, steps in groups.items():
            tag, folder, text = intro_for(group)
            sections.append({"key": tag, "title": group.capitalize() if group.isupper() else (group or "Environment"),
                             "blurb": text, "file": f.name, "link": folder or None, "steps": steps})
    write_page(HERE / "lab-walkthrough.html", CONFIG, sections)


if __name__ == "__main__":
    main()
