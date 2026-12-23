"""Turns the evidence of a lab run into the lab-walkthrough.html page.

Used by devops-phaseN-assignment/scripts/build-walkthrough.py. Nothing on the page is invented:
the commands, their output and the PASS/FAIL result come from the evidence files. Only the
explanations (the blue boxes and the intros) are written by hand.

The look and the drawing code are shared by every phase: tools/walkthrough.css and
tools/walkthrough.js. A generated page only holds its own text and its data.

Evidence format (written by run-on-server.sh):
    ### heading of a group of steps
    # title of the step
    % one plain-English hint (optional, several lines allowed)
    $ a command        <- every command, followed by its own output
    result=PASS exit=0
"""
import json
import re
from pathlib import Path

ANSI = re.compile(r"\x1b\[[0-9;]*m")


def _add_line(step, line):
    """Put one evidence line into the step that is being read."""
    if line.startswith("$ "):
        step["cmds"].append({"c": line[2:], "o": []})
    elif line.startswith("% ") and not step["cmds"]:
        step["hints"].append(line[2:])
    elif step["cmds"]:
        step["cmds"][-1]["o"].append(line)


def parse(path):
    """Return the steps of one evidence file. A step has a title, hints, commands (each with output) and a result."""
    steps, cur, group = [], None, ""
    for line in Path(path).read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("### "):
            group = line[4:]
        elif line.startswith("# ") and (cur is None or cur["done"]):
            cur = {"title": line[2:], "hints": [], "cmds": [], "done": False, "result": "", "group": group}
            steps.append(cur)
        elif cur is not None and not cur["done"]:
            if line.startswith("result="):
                cur["result"] = "PASS" if "result=PASS" in line else "FAIL"
                cur["done"] = True
            else:
                _add_line(cur, line)
    return steps


def clean(lines):
    return ANSI.sub("", "\n".join(lines).strip("\n"))


def step_data(step, hints=None):
    """The JSON the page draws. Hints from the evidence win over the fallback table."""
    return {
        "t": step["title"],
        "h": step["hints"] or (hints or {}).get(step["title"], []),
        "k": [{"c": k["c"], "o": clean(k["o"])} for k in step["cmds"]],
        "r": step["result"] or "?",
    }


PAGE = """<!doctype html><html lang="en"><meta charset="utf-8"><title>@@PAGE_TITLE@@</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="stylesheet" href="../tools/walkthrough.css"><main>
<p><a href="../index.html">&larr; All assignments</a></p>
<h1>@@PAGE_TITLE@@</h1>
<p class="sub">@@SUB@@</p>
<div class="live">@@LIVE@@</div>
<p class="note">@@NOTE@@</p>
<div class="box">@@DIAGRAM@@</div>
<div class="box"><strong>Run everything with one command</strong><pre>@@RUN@@   # output saved in evidence/server-results/</pre>
<span style="color:var(--mut);font-size:14px">Prints "All steps passed" only if every step gave the expected result.</span></div>
<div class="tog"><button id="b1" onclick="show('overview')">Overview</button><button id="b2" onclick="show('steps')">Step by step</button></div>
<div class="tog"><input id="q" aria-label="Search steps" placeholder="Search steps" oninput="draw()"> <label><input type="checkbox" id="bad" onchange="draw()"> only failures</label></div>
<div id="overview" class="view"></div>
<div id="steps" class="view"></div>
<script>const DATA = @@DATA@@;</script>
<script src="../tools/walkthrough.js"></script>
</main></html>
"""


def write_page(out, config, sections):
    """config: page_title, sub (may use {passed} and {total}), live, note, diagram, run."""
    total = sum(len(s["steps"]) for s in sections)
    passed = sum(1 for s in sections for st in s["steps"] if st["r"] == "PASS")
    values = {
        "PAGE_TITLE": config["page_title"],
        "SUB": config["sub"].format(passed=passed, total=total),
        "LIVE": config["live"], "NOTE": config["note"], "DIAGRAM": config["diagram"], "RUN": config["run"],
        "DATA": json.dumps(sections, ensure_ascii=False).replace("</", "<\\/"),
    }
    page = PAGE
    for key, value in values.items():
        page = page.replace("@@%s@@" % key, value)
    Path(out).write_text(page, encoding="utf-8", newline="\n")
    print("wrote %s: %d steps, %d passed" % (Path(out).name, total, passed))
