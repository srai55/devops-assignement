#!/usr/bin/env python3
"""Builds lab-walkthrough.html from the real output of run-on-server.sh.

Usage: python3 scripts/build-walkthrough.py
Reads  evidence/server-results/*.txt
Writes lab-walkthrough.html (one self-contained file, no internet needed)

Nothing is invented here: every command and every line of output on the page
comes from the evidence files. Run the lab again, then run this again.
The page engine is shared with the other phases: tools/walkthrough_page.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE / "scripts"))
sys.path.insert(0, str(HERE.parent / "tools"))
from explanations import FAILURE_INTRO, HOW, INTRO  # noqa: E402
from walkthrough_page import parse, step_data, write_page  # noqa: E402

EVIDENCE = HERE / "evidence" / "server-results"

DIAGRAM = '''<svg viewBox="0 0 860 200" font-family="system-ui,sans-serif" font-size="14"><defs><marker id="a" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8z" fill="#5b6478"/></marker></defs>
<rect x="10" y="70" width="110" height="60" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="65" y="105" text-anchor="middle">Browser</text>
<rect x="200" y="70" width="130" height="60" rx="10" fill="#1f6feb"/><text x="265" y="98" text-anchor="middle" fill="#fff" font-weight="700">NGINX</text><text x="265" y="116" text-anchor="middle" fill="#fff" font-size="12">80 and 443</text>
<rect x="420" y="15" width="130" height="55" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="485" y="48" text-anchor="middle">Frontend :3000</text>
<rect x="420" y="130" width="130" height="55" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="485" y="163" text-anchor="middle">Backend :5000</text>
<rect x="650" y="130" width="150" height="55" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="725" y="157" text-anchor="middle">PostgreSQL</text><text x="725" y="175" text-anchor="middle" font-size="12" fill="#5b6478">volume pgdata</text>
<path d="M120 100 H198" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/><path d="M330 85 L418 48" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/>
<path d="M330 115 L418 150" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/><path d="M550 158 H648" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/>
<text x="400" y="35" font-size="12" fill="#5b6478">/</text><text x="372" y="145" font-size="12" fill="#5b6478">/api/</text>
<text x="430" y="198" text-anchor="middle" font-size="12" fill="#5b6478">Only NGINX publishes ports. The database is on a private network.</text></svg>'''

CONFIG = {
    "page_title": "DevOps Phase 2: lab walkthrough",
    "sub": 'Docker, Docker Compose and NGINX. {passed} of {total} steps passed in the last real run. '
           '<a href="lab-replay.html" style="font-weight:600">New: animated replay, works then fails &rarr;</a>',
    "live": '<a href="https://localhost/" target="_blank">Open the live app</a>'
            '<a class="alt" href="https://localhost/api/health" target="_blank">API health</a>'
            '<a class="alt" href="https://localhost/api/messages" target="_blank">Saved messages (from PostgreSQL)</a>',
    "note": "The certificate is self-signed on purpose, so the browser warns. Choose Advanced, then Continue. "
            "The links work while the lab is running: <code>sudo bash scripts/deployment.sh up</code>.",
    "diagram": DIAGRAM,
    "run": "sudo bash run-on-server.sh",
}


def main():
    files = sorted(EVIDENCE.glob("[0-9][0-9]-*.txt"))
    if not files:
        raise SystemExit("No results in %s. Run: sudo bash run-on-server.sh" % EVIDENCE)
    sections = []
    for f in files:
        steps = parse(f)
        title = steps[0]["group"] if steps and steps[0]["group"] else f.stem
        sections.append({
            "key": f.name[:2], "title": title, "file": f.name,
            "blurb": INTRO.get(f.name[:2], FAILURE_INTRO),
            "steps": [step_data(s, HOW) for s in steps],
        })
    write_page(HERE / "lab-walkthrough.html", CONFIG, sections)


if __name__ == "__main__":
    main()
