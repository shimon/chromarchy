# Contributing to Chromarchy

Chromarchy only knows what owners tell it. Every report moves a board's colour in the gallery, and every fix
spares the next owner an evening of debugging. There are four ways to help, from one minute to one weekend.

## 1. Send a report (everyone, please)

A report says what worked on your machine at first, what Chromarchy fixed, what took extra work, and what is still
broken.

**With the command** (once it ships): run `chromarchy report`. It fills in your board, parts and versions, asks a
few questions, shows you the file, and opens the pull request for you.

**By hand, today:** copy [reports/TEMPLATE.yaml](reports/TEMPLATE.yaml) to
`reports/<board>/<yyyy-mm-dd>-<six random letters or digits>.yaml`, fill it in, and open a pull request. You can do
it all in GitHub's web editor. Find your board name with `cat /sys/class/dmi/id/product_name` (lowercase it).

Report-only pull requests merge automatically once CI validates them. Please leave out anything identifying:
serial numbers, MAC addresses, hostnames, your name.

Each feature gets one status:

| Status | Meaning |
| --- | --- |
| `works_out_of_box` | Worked right after installing Omarchy |
| `fixed_by_chromarchy` | Broken at first, fixed by `chromarchy fix` (list the fix ids) |
| `fixed_by_hacking` | Works, but only with steps Chromarchy doesn't do yet (say what, or link them) |
| `broken` | Still doesn't work |
| `not_present` / `not_tested` | The machine lacks it, or you didn't try |

Faults that might be your unit's hardware (one dead USB-C port, a bad battery) go in `unit_notes`, so they don't
count against the board.

## 2. Add your Chromebook to the gallery

If your board isn't listed, add `boards/<board>/` with:

- `board.yaml`: copy one from another board and adjust. The schema is [schemas/board.schema.json](schemas/board.schema.json).
  Firmware facts come from [MrChromebox's supported devices](https://docs.mrchromebox.tech/docs/supported-devices.html).
- `README.md`: a short buyer's and installer's guide (see [boards/jinlon/README.md](boards/jinlon/README.md)).
- A picture: a photo **of your own machine** that you agree to share under CC BY 4.0, or an original drawing.
  Please don't use manufacturer or shop photos; they are copyrighted.

## 3. Fix something that is broken, with your coding agent

This repository is written to be worked on by coding agents (Claude Code, Codex, opencode or any agent that reads
[AGENTS.md](AGENTS.md)). On your Chromebook, clone the repo, start your agent in it, and say:

> Do the chromarchy thing: find what isn't working on this machine, fix what you can, and help me contribute the
> fixes and my report.

The agent follows [AGENTS.md](AGENTS.md): it checks the machine, investigates each failure with the playbooks,
keeps every change reversible, packages what works as a fix and saves it per feature. To work on one thing at a time,
run `chromarchy figure-out camera` (or `suspend`, `speakers`...): each feature gets its own session and its own
saved commits. Send a feature as soon as it works with `chromarchy contribute camera`, or wait until the whole
machine works well and send everything with your report: `chromarchy contribute --all`. You see the diff before
anything is sent. Fix pull requests are always reviewed by a maintainer before merging.

Fixes that are not specific to Omarchy are often better sent upstream too (for example audio profiles to
[alsa-ucm-conf-cros](https://github.com/WeirdTreeThing/alsa-ucm-conf-cros)), so every distro benefits.
Please don't report Chromarchy or Omarchy problems to upstream projects; report them here.

## 4. Improve the site, the command or the docs

Open an issue or a pull request. The site is generated from `boards/` and `reports/` by
[site/build.py](site/build.py); preview it with:

```sh
pip install pyyaml markdown jsonschema
python3 site/build.py && python3 -m http.server -d _site
```

## Ground rules

- Never automate firmware flashing, EC writes or write-protect changes. Link to MrChromebox instead.
- Every fix must be reversible: a pacman package (`pacman -R` undoes it) or a backed-up config edit.
- Third-party files are fetched at pinned commits at build time and credited in `NOTICE.md`, never copied in.
- Be kind. Most people here are rescuing a laptop for the first time.
