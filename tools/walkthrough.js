// Draws lab-walkthrough.html from DATA (set by the page itself). Shared by every phase.
// DATA = [{key, title, blurb, file, link, steps: [{t: title, h: [hints], k: [{c: command, o: output}], r: PASS|FAIL}]}]
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
function show(v) {
  for (const id of ['overview', 'steps']) document.getElementById(id).classList.toggle('on', id === v);
  document.getElementById('b1').classList.toggle('on', v === 'overview');
  document.getElementById('b2').classList.toggle('on', v === 'steps');
}
function cmdLine(c) {
  const pre = el('pre', 'cmd');
  for (const l of c.split('\n')) {
    const m = l.match(/^(.*?)\s{2,}#\s(.*)$/);
    pre.append(el('span', 'pr', '$ '), document.createTextNode(m ? m[1] : l));
    if (m) pre.append(el('span', 'cmt', '   # ' + m[2]));
    pre.append(document.createTextNode('\n'));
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
    if (s.link) { const f = el('a', '', ' open the files'); f.href = s.link; p.append(document.createTextNode(' | '), f); }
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
