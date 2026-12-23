"""HTML template for lab-replay.html. Filled in by build-replay.py."""

TEMPLATE = """<!doctype html><html lang="en"><meta charset="utf-8"><title>Phase 2 lab replay</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
:root{--ink:#1d2433;--mut:#5b6478;--line:#dfe3ec;--acc:#1f6feb;--bg:#f6f7fb;--ok:#1a7f37;--bad:#cf222e}
*{box-sizing:border-box}body{margin:0;font:16px/1.55 system-ui,Segoe UI,sans-serif;color:var(--ink);background:var(--bg)}
main{max-width:1100px;margin:0 auto;padding:34px 20px 80px}
h1{font-size:30px;margin:0 0 4px}.sub{color:var(--mut);margin:0 0 14px}a{color:var(--acc)}
.real{display:inline-block;background:#fff8e6;border:1px solid #f0dca0;color:#5a4300;border-radius:8px;padding:8px 12px;font-size:14px;margin:0 0 20px}
.card{background:#fff;border:1px solid var(--line);border-radius:12px;padding:18px;margin-bottom:16px}
svg{width:100%;height:auto;display:block}
.controls{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin:0 0 16px}
button{font:600 14px system-ui;border:1px solid var(--acc);background:#fff;color:var(--acc);border-radius:8px;padding:9px 16px;cursor:pointer}
button.p{background:var(--acc);color:#fff}button:disabled{opacity:.45;cursor:default}
.pills{display:flex;gap:6px;margin-left:auto;flex-wrap:wrap}.pill{width:30px;height:30px;border-radius:50%;display:grid;place-items:center;background:#eef1f8;color:var(--mut);font-weight:700;font-size:12px}
.pill.on{background:var(--acc);color:#fff}.pill.done{background:#dcf5e3;color:#14612b}
h2{font-size:19px;margin:0 0 6px}.text{margin:0 0 10px;color:#34405a}
.notice{background:#f1f6ff;border-left:3px solid var(--acc);border-radius:6px;padding:9px 13px;color:#2b3550;font-size:15px}
.term{border-radius:10px;overflow:hidden;background:#0f1523;box-shadow:0 2px 10px rgba(0,0,0,.18)}
.bar{display:flex;gap:7px;align-items:center;background:#2b3245;color:#c8d1ea;font:13px system-ui;padding:8px 12px}
.d{width:10px;height:10px;border-radius:50%}.bar b{margin-left:6px}.bar .ev{margin-left:auto;color:#8ea0cc}
pre{margin:0;padding:12px 14px;height:420px;overflow:auto;color:#d7def0;font:13px/1.5 Consolas,"Cascadia Mono",monospace;white-space:pre-wrap;word-break:break-all}
.pr{color:#7ee787;font-weight:700}.cm{color:#f2cc60}.g{color:#7ee787}.r{color:#ff7b72;font-weight:700}.ti{color:#8ea0cc}.cmt{color:#8ea0cc;font-style:italic}
.cur::after{content:"\\2588";color:#d7def0;animation:bl 1s steps(1) infinite}@keyframes bl{50%{opacity:0}}
table{border-collapse:collapse;width:100%;font-size:15px}td,th{border-bottom:1px solid var(--line);padding:8px 10px;text-align:left;vertical-align:top}th{color:var(--mut);font-weight:600}
.final{display:none}.final.on{display:block}
.node rect{fill:#eef1f8;stroke:#c6cde0;stroke-width:1.5}.node.main rect{fill:#1f6feb;stroke:#1f6feb}.node.main text{fill:#fff}
.node.bad rect{fill:#fde0e0;stroke:var(--bad);stroke-width:3}.node.bad text{fill:#8a1c1c}
.link{stroke:#9aa6c4;stroke-width:3;stroke-dasharray:2 7;animation:flow 1s linear infinite}
.link.bad{stroke:var(--bad);stroke-dasharray:none;animation:none}
@keyframes flow{to{stroke-dashoffset:-9}}
.x{display:none;font-weight:700;fill:var(--bad);font-size:22px}.link.bad+.x{display:block}
</style><main><p><a href="../index.html">&larr; All assignments</a> &middot; <a href="lab-walkthrough.html">Full step-by-step walkthrough</a></p>
<h1>Phase 2 replay: Docker, Compose and NGINX</h1>
<p class="sub">Watch the stack work, then watch eight things go wrong and get fixed. @@TOTAL@@ real commands.</p>
<div class="real">Replay of the real lab run (evidence/server-results). Every command and every answer was captured from the lab, none is typed in by hand. It is a replay, not a live shell.</div>

<div class="card"><svg id="net" viewBox="0 0 900 250" font-family="system-ui,sans-serif" font-size="14">
 <g class="node" id="n-browser"><rect x="10" y="95" width="120" height="60" rx="10"/><text x="70" y="130" text-anchor="middle">Browser</text></g>
 <line class="link" id="l-bn" x1="130" y1="125" x2="258" y2="125"/><text class="x" x="194" y="118" text-anchor="middle">&#10005;</text>
 <g class="node main" id="n-nginx"><rect x="260" y="85" width="140" height="80" rx="10"/><text x="330" y="120" text-anchor="middle" font-weight="700">NGINX</text><text x="330" y="140" text-anchor="middle" font-size="12">80 and 443</text></g>
 <line class="link" id="l-nf" x1="400" y1="105" x2="528" y2="55"/><text class="x" x="464" y="72" text-anchor="middle">&#10005;</text>
 <line class="link" id="l-nb" x1="400" y1="145" x2="528" y2="195"/><text class="x" x="464" y="178" text-anchor="middle">&#10005;</text>
 <g class="node" id="n-frontend"><rect x="530" y="25" width="150" height="60" rx="10"/><text x="605" y="52" text-anchor="middle">Frontend</text><text x="605" y="70" text-anchor="middle" font-size="12" fill="#5b6478">:3000</text></g>
 <g class="node" id="n-backend"><rect x="530" y="165" width="150" height="60" rx="10"/><text x="605" y="192" text-anchor="middle">Backend</text><text x="605" y="210" text-anchor="middle" font-size="12" fill="#5b6478">:5000</text></g>
 <line class="link" id="l-bd" x1="680" y1="195" x2="728" y2="195"/><text class="x" x="704" y="188" text-anchor="middle">&#10005;</text>
 <g class="node" id="n-db"><rect x="730" y="165" width="150" height="60" rx="10"/><text x="805" y="192" text-anchor="middle">PostgreSQL</text><text x="805" y="210" text-anchor="middle" font-size="12" fill="#5b6478">volume pgdata</text></g>
 <text x="450" y="245" text-anchor="middle" font-size="12" fill="#5b6478" id="legend">Dotted line: working. Red line with a cross: where it is broken.</text>
</svg></div>

<div class="controls">
 <button id="prev">&larr; Back</button>
 <button id="next" class="p">Next step &rarr;</button>
 <button id="auto">Play all</button>
 <button id="reset">Start over</button>
 <div class="pills" id="pills"></div>
</div>

<div class="card" id="cap"><h2 id="ct">Press "Next step" to begin</h2><p class="text" id="cx">The diagram shows the four containers and the browser. The terminal below shows the real commands that were run and what they really answered.</p><div class="notice" id="cn">Nothing here is typed in by hand: it is a replay of the recorded lab.</div></div>

<div class="term"><div class="bar"><span class="d" style="background:#ff5f56"></span><span class="d" style="background:#ffbd2e"></span><span class="d" style="background:#27c93f"></span><b>Terminal</b><span class="ev" id="ev"></span></div><pre id="tm"></pre></div>

<div class="card final" id="final" style="margin-top:16px"><h2>What to take away</h2>
<p class="text">Every failure followed the same pattern: break it, investigate from the logs and status, fix, verify. How to tell them apart:</p>
<table><tr><th>What you see</th><th>Likely cause</th></tr>
<tr><td>502 Bad Gateway</td><td>NGINX is up but the service behind it is stopped, on the wrong port, or not on the same network</td></tr>
<tr><td>503 from the API</td><td>The backend is running but cannot reach or log in to the database</td></tr>
<tr><td>Database is empty after a rebuild</td><td>A different volume was mounted</td></tr>
<tr><td>Container restarts again and again</td><td>The app exits at start (missing setting, bad certificate), or the kernel killed it (exit 137, memory)</td></tr>
<tr><td>Works on the machine, not from another computer</td><td>Ports bound to 127.0.0.1, or a firewall or cloud security group</td></tr>
<tr><td>HTTPS stops after a certificate change</td><td>The key does not match the certificate</td></tr></table></div>
</main>
<script>
const SCENES = @@DATA@@;
const $ = id => document.getElementById(id);
const tm = $('tm');
let cur = -1, token = 0, auto = false;
$('pills').innerHTML = SCENES.map((_, i) => '<div class="pill" id="pl' + i + '">' + (i + 1) + '</div>').join('');
const sleep = ms => new Promise(r => setTimeout(r, ms));
const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
const NODES = ['browser', 'nginx', 'frontend', 'backend', 'db'];
function paint(bad) {
  for (const n of NODES) $('n-' + n).classList.toggle('bad', bad.includes(n));
  for (const l of ['bn', 'nf', 'nb', 'bd']) $('l-' + l).classList.toggle('bad', bad.includes(l));
}
function colour(line) {
  const e = esc(line);
  if (/\\b(PASS|ok|healthy|HTTP 200|HTTP\\/1.1 200)\\b/.test(line)) return '<span class="g">' + e + '</span>';
  if (/\\b(FAIL|error|refused|Exited|502|503|403|413|unhealthy|FATAL|exit=137)\\b/i.test(line)) return '<span class="r">' + e + '</span>';
  return e;
}
function cmdHtml(full) {
  const m = full.match(/^(.*?)\\s{2,}#\\s(.*)$/);
  return m ? '<span class="cm">' + esc(m[1]) + '</span><span class="cmt">   # ' + esc(m[2]) + '</span>' : '<span class="cm">' + esc(full) + '</span>';
}
function setScene(i) {
  SCENES.forEach((_, k) => { $('pl' + k).className = 'pill' + (k === i ? ' on' : (k < i ? ' done' : '')); });
  $('final').classList.toggle('on', i === SCENES.length - 1);
  $('prev').disabled = i < 0; $('next').disabled = i >= SCENES.length - 1;
  if (i < 0) { $('ct').textContent = 'Press "Next step" to begin'; paint([]); return; }
  $('ct').textContent = SCENES[i].title; $('cx').textContent = SCENES[i].text; $('cn').textContent = SCENES[i].notice;
}
async function play(i, fast) {
  const my = ++token;
  cur = i; setScene(i); tm.innerHTML = ''; $('ev').textContent = '';
  const evs = SCENES[i].events;
  for (let k = 0; k < evs.length; k++) {
    if (my !== token) return;
    const e = evs[k];
    paint(e.bad);
    $('ev').textContent = 'step ' + (k + 1) + ' of ' + evs.length;
    const head = document.createElement('div'); head.className = 'ti'; head.textContent = '# ' + e.t; tm.appendChild(head);
    for (const k of e.k) {
      const line = document.createElement('div'); tm.appendChild(line);
      const full = '$ ' + k.c;
      if (fast) { line.innerHTML = cmdHtml(full); }
      else {
        for (let c = 0; c <= full.length; c += 3) {
          if (my !== token) return;
          line.innerHTML = '<span class="cm">' + esc(full.slice(0, c)) + '</span><span class="cur"></span>';
          await sleep(8);
        }
        line.innerHTML = cmdHtml(full);
      }
      const out = document.createElement('div'); tm.appendChild(out);
      for (const l of (k.o || '(no output)').split('\\n')) {
        if (my !== token) return;
        const d = document.createElement('div'); d.innerHTML = colour(l) || '&nbsp;'; out.appendChild(d);
        tm.scrollTop = tm.scrollHeight;
        if (!fast) await sleep(20);
      }
    }
    tm.appendChild(document.createElement('br'));
    if (!fast) await sleep(450);
  }
  if (my === token) paint([]);
}
async function next() { if (cur < SCENES.length - 1) await play(cur + 1, false); }
$('next').onclick = () => { auto = false; next(); };
$('prev').onclick = () => { auto = false; if (cur > 0) play(cur - 1, true); else reset(); };
$('reset').onclick = () => reset();
function reset() { auto = false; token++; cur = -1; tm.innerHTML = ''; $('ev').textContent = ''; setScene(-1); }
$('auto').onclick = async () => {
  auto = true; if (cur >= SCENES.length - 1) reset();
  while (auto && cur < SCENES.length - 1) { await next(); if (!auto) break; await sleep(900); }
  auto = false;
};
for (let k = 0; k < SCENES.length; k++) $('pl' + k).onclick = () => { auto = false; play(k, true); };
setScene(-1);
</script></html>
"""
