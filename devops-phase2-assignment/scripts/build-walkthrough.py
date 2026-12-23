#!/usr/bin/env python3
"""Builds lab-walkthrough.html from the real output of run-on-server.sh.

Usage: python3 scripts/build-walkthrough.py
Reads  evidence/server-results/*.txt
Writes lab-walkthrough.html (one self-contained file, no internet needed)

Nothing is invented here: every command and every line of output on the page
comes from the evidence files. Run the lab again, then run this again.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from explanations import FAILURE_INTRO, HOW, INTRO  # noqa: E402

HERE = Path(__file__).resolve().parent.parent
EVIDENCE = HERE / "evidence" / "server-results"
OUT = HERE / "lab-walkthrough.html"

def heading(path):
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("### "):
            return line[4:]
    return path.stem


def parse(path):
    """Return a list of steps. Each step has a title, a list of commands (each with its own output) and a result."""
    steps, cur = [], None
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("### "):
            continue
        if line.startswith("# ") and (cur is None or cur["done"]):
            cur = {"title": line[2:], "cmds": [], "done": False, "result": ""}
            steps.append(cur)
        elif cur and not cur["done"] and line.startswith("$ "):
            cur["cmds"].append({"c": line[2:], "o": []})
        elif cur and line.startswith("result="):
            cur["result"] = "PASS" if "result=PASS" in line else "FAIL"
            cur["done"] = True
        elif cur and not cur["done"] and cur["cmds"]:
            cur["cmds"][-1]["o"].append(line)
    return steps


def clean(lines):
    text = "\n".join(lines).strip("\n")
    return re.sub(r"\x1b\[[0-9;]*m", "", text)


def main():
    files = sorted(EVIDENCE.glob("[0-9][0-9]-*.txt"))
    if not files:
        raise SystemExit("No results in %s. Run: sudo bash run-on-server.sh" % EVIDENCE)

    # The page draws itself from this data (see the script at the bottom of the
    # template). That keeps the HTML small and the step cards identical.
    sections = []
    for f in files:
        key = f.name[:2]
        blurb = INTRO.get(key, FAILURE_INTRO)
        steps = [
            {"t": s["title"], "h": HOW.get(s["title"], []), "k": [{"c": k["c"], "o": clean(k["o"])} for k in s["cmds"]], "r": s["result"] or "?"}
            for s in parse(f)
        ]
        sections.append({"key": key, "title": heading(f), "blurb": blurb, "file": f.name, "steps": steps})

    total = sum(len(s["steps"]) for s in sections)
    passed = sum(1 for s in sections for st in s["steps"] if st["r"] == "PASS")
    data = json.dumps(sections, ensure_ascii=False).replace("</", "<\\/")
    page = TEMPLATE.replace("@@PASSED@@", str(passed)).replace("@@TOTAL@@", str(total)).replace("@@DATA@@", data)
    OUT.write_text(page, encoding="utf-8", newline="\n")
    print("wrote %s: %d steps, %d passed" % (OUT.name, total, passed))


TEMPLATE = """<!doctype html><html lang="en"><meta charset="utf-8"><title>DevOps Phase 2 lab walkthrough</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>:root{--ink:#1d2433;--mut:#5b6478;--line:#dfe3ec;--acc:#1f6feb;--bg:#f6f7fb}*{box-sizing:border-box}
body{margin:0;font:16px/1.55 system-ui,Segoe UI,sans-serif;color:var(--ink);background:var(--bg)}
main{max-width:900px;margin:0 auto;padding:40px 20px 80px}h1{font-size:30px;margin:0 0 6px}
.sub{color:var(--mut);margin:0 0 28px}.box{background:#fff;border:1px solid var(--line);border-radius:12px;padding:22px;margin-bottom:20px}
.live{display:flex;gap:10px;flex-wrap:wrap;margin:0 0 10px}.live a{background:var(--acc);color:#fff;text-decoration:none;padding:9px 14px;border-radius:8px;font-weight:600;font-size:14px}
.live a.alt{background:#fff;color:var(--acc);border:1px solid var(--acc)}.note{font-size:13px;color:var(--mut);margin:0 0 24px}
section{display:flex;gap:16px;background:#fff;border:1px solid var(--line);border-radius:12px;padding:20px;margin-bottom:16px}
.n{flex:none;min-width:38px;height:34px;padding:0 9px;border-radius:17px;background:var(--acc);color:#fff;display:grid;place-items:center;font-weight:700}
h2{font-size:18px;margin:2px 0 6px}p{margin:0 0 10px;color:var(--mut)}a{color:var(--acc)}
pre{background:#0f1523;color:#d7def0;padding:14px;border-radius:8px;overflow:auto;font:12.5px/1.5 Consolas,monospace;margin:0 0 10px;max-height:340px}
.tog{display:inline-flex;border:1px solid var(--acc);border-radius:10px;overflow:hidden;margin:0 0 22px}
.tog button{border:0;background:#fff;color:var(--acc);padding:9px 18px;font:600 14px system-ui;cursor:pointer}.tog button.on{background:var(--acc);color:#fff}
.view{display:none}.view.on{display:block}h3{margin:26px 0 10px;font-size:17px}
.st{display:flex;gap:12px;background:#fff;border:1px solid var(--line);border-radius:10px;padding:14px;margin-bottom:10px}
.sn{flex:none;min-width:28px;height:28px;padding:0 6px;border-radius:14px;background:#eef1f8;color:var(--acc);display:grid;place-items:center;font-weight:700;font-size:13px}
.sb{min-width:0;flex:1}.why{font-weight:600;margin-bottom:6px}
.how{margin:0 0 10px;padding:10px 14px 10px 30px;background:#f1f6ff;border-left:3px solid var(--acc);border-radius:6px;color:#2b3550;font-size:14px}.how li{margin:3px 0}
pre.cmd{background:#fff8e6;color:#5a4300;border:1px solid #f0dca0;max-height:none;white-space:pre-wrap;word-break:break-all;margin:0 0 4px}.cmt{color:#8a7a45;font-style:italic}.pr{color:#14612b;font-weight:700}pre.out{max-height:240px;margin:0}
details summary{cursor:pointer;color:var(--acc);font-size:14px;margin:4px 0}
.badge{font-size:12px;padding:1px 7px;border-radius:10px;margin-left:6px}.badge.ok{background:#dcf5e3;color:#14612b}.badge.bad{background:#fde0e0;color:#8a1c1c}
.term{border-radius:8px;overflow:hidden;background:#0f1523;margin:0 0 6px}.bar{background:#1b2338;color:#9fb0d6;font:12px system-ui;padding:6px 12px}.term pre{margin:0;border-radius:0}
svg{width:100%;height:auto}
#q{padding:8px 12px;border:1px solid var(--line);border-radius:8px;font:14px system-ui;width:240px}
</style><main>
<p><a href="../index.html">&larr; All assignments</a></p>
<h1>DevOps Phase 2: lab walkthrough</h1>
<p class="sub">Docker, Docker Compose and NGINX. @@PASSED@@ of @@TOTAL@@ steps passed in the last real run. <a href="lab-replay.html" style="font-weight:600">New: animated replay, works then fails &rarr;</a></p>
<div class="live"><a href="https://localhost/" target="_blank">Open the live app</a>
<a class="alt" href="https://localhost/api/health" target="_blank">API health</a>
<a class="alt" href="https://localhost/api/messages" target="_blank">Saved messages (from PostgreSQL)</a></div>
<p class="note">The certificate is self-signed on purpose, so the browser warns. Choose Advanced, then Continue.
The links work while the lab is running: <code>sudo bash scripts/deployment.sh up</code>.</p>
<div class="box"><svg viewBox="0 0 860 200" font-family="system-ui,sans-serif" font-size="14"><defs><marker id="a" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8z" fill="#5b6478"/></marker></defs>
<rect x="10" y="70" width="110" height="60" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="65" y="105" text-anchor="middle">Browser</text>
<rect x="200" y="70" width="130" height="60" rx="10" fill="#1f6feb"/><text x="265" y="98" text-anchor="middle" fill="#fff" font-weight="700">NGINX</text><text x="265" y="116" text-anchor="middle" fill="#fff" font-size="12">80 and 443</text>
<rect x="420" y="15" width="130" height="55" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="485" y="48" text-anchor="middle">Frontend :3000</text>
<rect x="420" y="130" width="130" height="55" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="485" y="163" text-anchor="middle">Backend :5000</text>
<rect x="650" y="130" width="150" height="55" rx="10" fill="#eef1f8" stroke="#c6cde0"/><text x="725" y="157" text-anchor="middle">PostgreSQL</text><text x="725" y="175" text-anchor="middle" font-size="12" fill="#5b6478">volume pgdata</text>
<path d="M120 100 H198" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/><path d="M330 85 L418 48" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/>
<path d="M330 115 L418 150" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/><path d="M550 158 H648" stroke="#5b6478" stroke-width="2" marker-end="url(#a)"/>
<text x="400" y="35" font-size="12" fill="#5b6478">/</text><text x="372" y="145" font-size="12" fill="#5b6478">/api/</text>
<text x="430" y="198" text-anchor="middle" font-size="12" fill="#5b6478">Only NGINX publishes ports. The database is on a private network.</text></svg></div>
<div class="box"><strong>Run everything with one command</strong><pre>sudo bash run-on-server.sh   # output saved in evidence/server-results/</pre>
<span style="color:var(--mut);font-size:14px">Prints "All steps passed" only if every step gave the expected result.</span></div>
<div class="tog"><button id="b1" onclick="show('overview')">Overview</button><button id="b2" onclick="show('steps')">Step by step</button></div>
<div class="tog"><input id="q" aria-label="Search steps" placeholder="Search steps" oninput="draw()"> <label><input type="checkbox" id="bad" onchange="draw()"> only failures</label></div>
<div id="overview" class="view"></div>
<div id="steps" class="view"></div>
<script>
const DATA = @@DATA@@;
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
function show(v) {
  for (const id of ['overview', 'steps']) document.getElementById(id).classList.toggle('on', id === v);
  document.getElementById('b1').classList.toggle('on', v === 'overview');
  document.getElementById('b2').classList.toggle('on', v === 'steps');
}
function cmdLine(c) {
  const pre = el('pre', 'cmd');
  for (const l of c.split('\\n')) {
    const m = l.match(/^(.*?)\\s{2,}#\\s(.*)$/);
    pre.append(el('span', 'pr', '$ '), document.createTextNode(m ? m[1] : l));
    if (m) pre.append(el('span', 'cmt', '   # ' + m[2]));
    pre.append(document.createTextNode('\\n'));
  }
  return pre;
}
function outBox(o) {
  const term = el('div', 'term'); term.append(el('pre', 'out', o || '(no output)'));
  return term;
}
function draw() {
  const q = document.getElementById('q').value.toLowerCase();
  const onlyBad = document.getElementById('bad').checked;
  const ov = document.getElementById('overview'), st = document.getElementById('steps');
  ov.textContent = ''; st.textContent = '';
  let n = 0;
  for (const s of DATA) {
    const ok = s.steps.filter(x => x.r === 'PASS').length;
    const card = el('section'); card.append(el('div', 'n', s.key));
    const body = el('div'); body.append(el('h2', '', s.title), el('p', '', s.blurb));
    const p = el('p'); p.append(el('b', '', ok + ' of ' + s.steps.length + ' steps passed. '));
    const a = el('a', '', 'raw output'); a.href = 'evidence/server-results/' + s.file; p.append(a);
    body.append(p); card.append(body); ov.append(card);
    const group = el('div'); group.append(el('h3', '', s.title)); let shown = 0;
    for (const x of s.steps) {
      n++;
      if ((onlyBad && x.r === 'PASS') || (q && !(x.t + x.h.join(' ') + x.k.map(k => k.c + k.o).join(' ')).toLowerCase().includes(q))) continue;
      shown++;
      const row = el('div', 'st'), sb = el('div', 'sb'), why = el('div', 'why', x.t);
      why.append(el('span', 'badge ' + (x.r === 'PASS' ? 'ok' : 'bad'), x.r));
      sb.append(why);
      if (x.h.length) { const ul = el('ul', 'how'); for (const t of x.h) ul.append(el('li', '', t)); sb.append(ul); }
      for (const k of x.k) sb.append(cmdLine(k.c), outBox(k.o));
      row.append(el('div', 'sn', n), sb); group.append(row);
    }
    if (shown) st.append(group);
  }
}
draw(); show('overview');
</script>
</main></html>
"""

if __name__ == "__main__":
    main()
