#!/usr/bin/env python3
"""Build the Chromarchy site and index.json from boards/ and reports/.

Usage: python3 site/build.py [--out _site] [--today YYYY-MM-DD]
Needs: pyyaml, markdown, jsonschema.
"""
import argparse
import datetime as dt
import html
import json
import re
import shutil
import sys
from pathlib import Path

import jsonschema
import markdown
import yaml

ROOT = Path(__file__).resolve().parent.parent
REPO = "https://github.com/shimon/chromarchy"
CORE = ["display", "keyboard", "touchpad", "wifi", "speakers", "headphones",
        "microphone", "suspend", "gpu_video"]
LABELS = {
    "display": "Display", "keyboard": "Keyboard", "touchpad": "Touchpad", "wifi": "Wi-Fi",
    "speakers": "Speakers", "headphones": "Headphones", "microphone": "Microphone",
    "suspend": "Sleep / resume", "gpu_video": "GPU video decode", "bluetooth": "Bluetooth",
    "touchscreen": "Touchscreen", "pen": "Pen", "camera": "Camera", "fingerprint": "Fingerprint",
    "top_row_keys": "Top-row keys", "keyboard_backlight": "Keyboard backlight", "sd_card": "SD card",
    "charge_control": "Charge limit", "usb_c_display": "USB-C display",
}
STATUS_TEXT = {
    "works_out_of_box": "Works out of the box", "fixed_by_chromarchy": "Fixed by Chromarchy",
    "fixed_by_hacking": "Works with manual steps", "broken": "Broken",
    "not_present": "Not present", "not_tested": "Not tested",
}
LEVELS = {
    "green": ("Works well", "Every core feature works after running Chromarchy."),
    "yellow": ("Works, with caveats", "Core features work, but some need manual steps or an extra is broken."),
    "red": ("Not recommended yet", "A core feature is broken, or no UEFI firmware is available."),
    "grey": ("Untested", "No reports yet. Be the first."),
}
TIERS = {"high-end": "High end", "value": "Great value", "budget": "Budget"}
PLATFORMS = {"cml": "Intel Comet Lake", "jsl": "Intel Jasper Lake", "adl": "Intel Alder Lake",
             "mtl": "Intel Meteor Lake", "tgl": "Intel Tiger Lake", "glk": "Intel Gemini Lake"}


def load_yaml(path):
    with open(path, encoding="utf-8") as f:
        return yaml.safe_load(f)


def as_date(value):
    return value if isinstance(value, dt.date) else dt.date.fromisoformat(str(value))


def support_level(board, reports, today):
    if not board["firmware"].get("mrchromebox_full_rom"):
        return "red"
    recent = [r for r in reports if (today - as_date(r["submitted"])).days <= 365]
    if not recent:
        return "grey"
    latest = max(recent, key=lambda r: as_date(r["submitted"]))
    feats = latest["features"]
    core = [feats.get(f, {}).get("status", "not_tested") for f in CORE]
    if "broken" in core:
        return "red"
    if any(s in ("fixed_by_hacking", "not_tested") for s in core):
        return "yellow"
    if any(v.get("status") == "broken" for k, v in feats.items() if k not in CORE):
        return "yellow"
    return "green"


def md_to_html(text):
    out = markdown.markdown(text, extensions=["tables", "fenced_code", "toc"])

    def fix(m):  # repo-relative links point at GitHub; local images stay local
        attr, url = m.group(1), m.group(2)
        if re.match(r"^(https?:|mailto:|#|/)", url) or (attr == "src" and "/" not in url):
            return m.group(0)
        if url.endswith(".md") or "/" in url or url.endswith((".yaml", ".json")):
            return f'{attr}="{REPO}/blob/main/{url.lstrip("./")}"'
        return m.group(0)
    return re.sub(r'(href|src)="([^"]+)"', fix, out)


def page(title, body, depth, desc="Make Omarchy Linux work well on your Chromebook."):
    up = "../" * depth
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<meta name="description" content="{html.escape(desc)}">
<link rel="stylesheet" href="{up}static/style.css">
<link rel="icon" href="{up}static/favicon.ico" sizes="32x32">
<link rel="icon" href="{up}static/favicon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="{up}static/apple-touch-icon.png">
</head>
<body>
<header class="top"><a class="brand" href="{up}index.html"><img src="{up}static/chromarchy-lockup.svg" alt="Chromarchy" height="32"></a>
<nav><a href="{up}index.html#how">How it works</a><a href="{up}index.html#gallery">Gallery</a>
<a href="{up}contribute/index.html">Contribute</a><a href="{REPO}">GitHub</a></nav></header>
<main>{body}</main>
<footer>Chromarchy is a community project, not affiliated with Google, Omarchy or any laptop maker.
Built on <a href="https://docs.mrchromebox.tech/">MrChromebox</a>'s firmware,
<a href="https://github.com/WeirdTreeThing/chromebook-linux-audio">WeirdTreeThing</a>'s audio work and the
<a href="https://docs.chrultrabook.com/">chrultrabook</a> community.</footer>
</body>
</html>
"""


def badge(level):
    return f'<span class="badge {level}">{LEVELS[level][0]}</span>'


def card(b):
    names = html.escape(b["names"][0])
    plat = PLATFORMS.get(b["platform"], b["platform"])
    tier = TIERS.get(b.get("tier", ""), "")
    n = len(b["_reports"])
    return f"""<a class="card {b['_level']}" href="boards/{b['board']}/index.html">
<img src="boards/{b['board']}/{b['image']['file']}" alt="{names}" loading="lazy">
<div class="meta"><h3>{b['board']}</h3><p class="model">{names}</p>
<p class="facts">{plat}{' · ' + tier if tier else ''}</p>
<p>{badge(b['_level'])} <span class="count">{n} report{'s' if n != 1 else ''}</span></p></div></a>"""


def index_page(boards):
    order = {"green": 0, "yellow": 1, "grey": 2, "red": 3}
    cards = "\n".join(card(b) for b in sorted(boards, key=lambda b: (order[b["_level"]], b["board"])))
    legend = "".join(f"<li>{badge(k)} {v[1]}</li>" for k, v in LEVELS.items())
    body = f"""
<section class="hero">
<h1>Great laptops, cheap.</h1>
<p class="lede">Used Chromebooks are well-built laptops selling for a fraction of their price. Chromarchy turns one
into a great <a href="https://omarchy.org/">Omarchy</a> machine: see how well your model works, then fix it with
one command.</p>
</section>

<section id="how">
<h2>How it works</h2>
<div class="steps">
<details class="step"><summary><span class="num">1</span><span class="title">Install UEFI firmware</span>
<span class="hint">MrChromebox</span></summary>
<div class="body"><p>Put the Chromebook in developer mode, disable write protection, and flash
<a href="https://docs.mrchromebox.tech/docs/fwscript.html">MrChromebox's UEFI Full ROM</a>. Back up the stock
firmware first. Your Chromebook is now an ordinary PC. Each board's guide in the <a href="#gallery">gallery</a>
covers its write-protect method.</p></div></details>
<details class="step"><summary><span class="num">2</span><span class="title">Install Omarchy</span>
<span class="hint">omarchy.org</span></summary>
<div class="body"><p>Boot the <a href="https://omarchy.org/">Omarchy</a> installer from a USB stick and install it as
on any laptop.</p></div></details>
<details class="step ours" open><summary><span class="num">3</span><span class="title">Run Chromarchy</span>
<span class="hint">this project</span></summary>
<div class="body"><p>On your Chromebook, open a terminal and run:</p>
<pre><code>curl -fsSL https://shimon.github.io/chromarchy/install | bash</code></pre>
<p>It identifies your board and parts, checks sound, camera, graphics, sleep and keys, applies the known fixes in
priority order, and tells you what is left. For anything still broken, point your coding agent at this repo and ask
it to <a href="contribute/index.html#3-fix-something-that-is-broken-with-your-coding-agent">do the chromarchy
thing</a>. Then send your report so the next owner knows what to expect.</p>
<p class="note">Early days: the checks are read-only and safe to run anywhere, and nothing is changed without
asking. Run <code>chromarchy check</code> to look, <code>chromarchy plan</code> to see the fixes for your
machine, and <code>chromarchy report</code> to send your results.</p></div></details>
</div>
<p><a class="button" href="#gallery">Find your Chromebook</a></p>
</section>

<section id="gallery">
<h2>Gallery</h2>
<p>Boards go by their ChromeOS board name, which is what MrChromebox's firmware reports. Colours come from owner
reports, not from us.</p>
<ul class="legend">{legend}</ul>
<div class="grid">
{cards}
</div>
<p class="more">Don't see your Chromebook? Check <a href="https://docs.mrchromebox.tech/docs/supported-devices.html">MrChromebox's
supported devices</a> for its board name, then <a href="contribute/index.html">add it</a>.</p>
</section>

<section id="contribute" class="callout">
<h2>Every owner makes it better</h2>
<p>Run Chromarchy, then send a short report: it is generated for you and takes a minute. Found a fix for something
that was broken? Your coding agent can package it and open a pull request. <a href="contribute/index.html">How to
contribute</a>.</p>
</section>
"""
    return page("Chromarchy: Omarchy on Chromebooks", body, 0)


def fix_list(b, fixes):
    """Fixes whose applies_to matches this board by board name or platform."""
    rows = []
    for fx in sorted(fixes, key=lambda f: (f["priority"], f["id"])):
        at = fx.get("applies_to", {})
        if at.get("board") and b["board"] not in at["board"]:
            continue
        if at.get("platform") and b["platform"] not in at["platform"]:
            continue
        labels = []
        if fx["kind"] == "tweak":
            labels.append("optional tweak")
        if fx["status"] == "experimental":
            labels.append("experimental")
        if b["board"] in fx.get("verified_on", []):
            labels.append("verified on this board")
        extra = f' <span class="count">({", ".join(labels)})</span>' if labels else ""
        cond = " Only on machines with the matching parts." if at.get("tags") else ""
        rows.append(f'<li><a href="{REPO}/tree/main/fixes/{fx["id"]}"><code>{fx["id"]}</code></a>: '
                    f'{html.escape(fx["title"])}{extra}.{cond}</li>')
    if not rows:
        return ""
    return ("<h2>Fixes that apply</h2><p><code>chromarchy plan</code> shows which of these your machine "
            "needs.</p><ul>" + "".join(rows) + "</ul>")


def board_page(b, fixes=()):
    readme = (ROOT / "boards" / b["board"] / "README.md").read_text(encoding="utf-8")
    readme_html = md_to_html(readme)
    reports = sorted(b["_reports"], key=lambda r: as_date(r["submitted"]), reverse=True)
    if reports:
        latest = reports[0]["features"]
        rows = []
        for key in list(LABELS):
            if key in latest:
                st = latest[key]["status"]
                note = html.escape(latest[key].get("notes", ""))
                core = " core" if key in CORE else ""
                rows.append(f'<tr class="{st}{core}"><td>{LABELS[key]}</td><td><span class="st {st}">'
                            f'{STATUS_TEXT[st]}</span></td><td>{note}</td></tr>')
        matrix = ("<h2>Features, from the latest report</h2><table class=\"matrix\"><thead><tr><th>Feature</th>"
                  "<th>Status</th><th>Notes</th></tr></thead><tbody>" + "".join(rows) + "</tbody></table>")
        items = "".join(
            f'<li><a href="{REPO}/blob/main/{r["_path"]}">{as_date(r["submitted"]).isoformat()}</a>: '
            f'{html.escape(r["system"]["cpu"])}, kernel {html.escape(str(r["software"]["kernel"]))}'
            f'{", Omarchy " + html.escape(str(r["software"]["omarchy"])) if r["software"].get("omarchy") else ""}</li>'
            for r in reports)
        matrix += f"<h2>Reports</h2><ul>{items}</ul>"
    else:
        matrix = ("<h2>Reports</h2><p>No reports yet. If you own this Chromebook, "
                  "<a href=\"../../contribute/index.html\">your report</a> would be the first.</p>")
    body = f"""<p class="crumb"><a href="../../index.html#gallery">Gallery</a> / {b['board']}</p>
<div class="status-line">{badge(b['_level'])} <span>{LEVELS[b['_level']][1]}</span></div>
<article class="prose">{readme_html}</article>
<section class="prose">{matrix}
{fix_list(b, fixes)}
<p><a href="{REPO}/tree/main/boards/{b['board']}">Edit this page on GitHub</a></p></section>"""
    return page(f"{b['board']}: {b['names'][0]} | Chromarchy", body, 2, f"Omarchy on the {b['names'][0]}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(ROOT / "_site"))
    ap.add_argument("--today", default=dt.date.today().isoformat())
    args = ap.parse_args()
    today = dt.date.fromisoformat(args.today)
    out = Path(args.out)

    board_schema = json.loads((ROOT / "schemas/board.schema.json").read_text())
    report_schema = json.loads((ROOT / "schemas/report.schema.json").read_text())
    errors = []
    boards = {}
    for f in sorted((ROOT / "boards").glob("*/board.yaml")):
        b = load_yaml(f)
        try:
            jsonschema.validate(b, board_schema)
        except jsonschema.ValidationError as e:
            errors.append(f"{f.relative_to(ROOT)}: {e.message}")
            continue
        if b["board"] != f.parent.name:
            errors.append(f"{f.relative_to(ROOT)}: board '{b['board']}' does not match its folder")
        b["_reports"] = []
        boards[b["board"]] = b
    for f in sorted((ROOT / "reports").glob("*/*.yaml")):
        if f.name == "TEMPLATE.yaml":
            continue
        r = load_yaml(f)
        r_json = json.loads(json.dumps(r, default=str))
        try:
            jsonschema.validate(r_json, report_schema)
        except jsonschema.ValidationError as e:
            errors.append(f"{f.relative_to(ROOT)}: {e.message}")
            continue
        if r["board"] != f.parent.name or r["board"] not in boards:
            errors.append(f"{f.relative_to(ROOT)}: board '{r['board']}' unknown or in the wrong folder")
            continue
        r["_path"] = str(f.relative_to(ROOT))
        boards[r["board"]]["_reports"].append(r)
    fix_schema = json.loads((ROOT / "schemas/fix.schema.json").read_text())
    fixes = []
    for f in sorted((ROOT / "fixes").glob("*/fix.json")):
        rel = f.relative_to(ROOT)
        try:
            fx = json.loads(f.read_text(encoding="utf-8"))
            jsonschema.validate(fx, fix_schema)
        except (ValueError, jsonschema.ValidationError) as e:
            errors.append(f"{rel}: {getattr(e, 'message', e)}")
            continue
        if fx["id"] != f.parent.name:
            errors.append(f"{rel}: id '{fx['id']}' does not match its folder")
        if fx.get("package_dir") and not (ROOT / fx["package_dir"] / "PKGBUILD").exists():
            errors.append(f"{rel}: package_dir {fx['package_dir']} has no PKGBUILD")
        if fx.get("packages") and not fx.get("package_dir"):
            errors.append(f"{rel}: packages given without package_dir")
        # Name fixes after what they do: a board name in the id reads as
        # "not for you" to owners of every other board it may help.
        for bn in boards:
            if bn in fx["id"].split("-"):
                errors.append(f"{rel}: id '{fx['id']}' names the board '{bn}'; name it after what it fixes "
                              "and use applies_to.board to limit it")
        for vb in fx.get("verified_on", []):
            if vb not in boards:
                errors.append(f"{rel}: verified_on board '{vb}' has no boards/ entry")
        fixes.append(fx)
    if errors:
        print("Validation failed:\n  " + "\n  ".join(errors), file=sys.stderr)
        return 1

    for b in boards.values():
        b["_level"] = support_level(b, b["_reports"], today)

    if out.exists():
        shutil.rmtree(out)
    shutil.copytree(ROOT / "site/static", out / "static")
    (out / "index.html").write_text(index_page(boards.values()), encoding="utf-8")
    for name, b in boards.items():
        d = out / "boards" / name
        shutil.copytree(ROOT / "boards" / name, d, ignore=shutil.ignore_patterns("*.yaml", "*.md"))
        (d / "index.html").write_text(board_page(b, fixes), encoding="utf-8")
    contrib = md_to_html((ROOT / "CONTRIBUTING.md").read_text(encoding="utf-8"))
    (out / "contribute").mkdir()
    (out / "contribute/index.html").write_text(
        page("Contribute | Chromarchy", f'<article class="prose">{contrib}</article>', 1), encoding="utf-8")
    index = {"generated": today.isoformat(), "boards": [
        {k: v for k, v in b.items() if not k.startswith("_")} | {
            "support_level": b["_level"], "report_count": len(b["_reports"])}
        for b in boards.values()], "fixes": fixes}
    (out / "index.json").write_text(json.dumps(index, indent=1, default=str), encoding="utf-8")
    if (ROOT / "install").exists():
        shutil.copy(ROOT / "install", out / "install")
    (out / ".nojekyll").write_text("")
    print(f"Built {len(boards)} boards and {len(fixes)} fixes into {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
