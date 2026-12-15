<img src="site/static/chromarchy-lockup.svg" alt="Chromarchy" width="480">

# Chromarchy

**Great laptops, cheap.** Chromarchy makes Omarchy Linux work well on Chromebooks.

Used Chromebooks, especially the enterprise ones, are well-built laptops that sell for a fraction of their original
price once ChromeOS support ends. With MrChromebox's UEFI firmware they become ordinary x86 PCs. Chromarchy collects
what owners have learned so that you can:

1. **Know before you buy** whether Omarchy will work well on a given board (`redrix`, `screebo`, `jinlon`, ...), from
   real owner reports.
2. **Fix it with one command.** `chromarchy` identifies your board and its exact parts, checks sound, camera, graphics,
   sleep, keys and more, and applies the known fixes in priority order.
3. **Fix what is not known yet** with the coding agent of your choice, and send the fix back as a pull request.

> Status: early. The board gallery and guides are live; the `chromarchy` command is being built.

**Site:** <https://shimon.github.io/chromarchy/> · **Contribute:** [CONTRIBUTING.md](CONTRIBUTING.md) ·
**Coding agents:** [AGENTS.md](AGENTS.md)

## How it works

1. **Install UEFI firmware.** Enable developer mode, disable firmware write protection, and flash
   [MrChromebox's UEFI Full ROM](https://docs.mrchromebox.tech/docs/fwscript.html). Back up the stock firmware first.
2. **Install Omarchy** from a USB stick, as on any laptop.
3. **Run Chromarchy** to get everything working smoothly, then file your report so the next owner knows what to expect.

## Contributing

Every owner who runs Chromarchy is asked to send a short report: what worked at first, what Chromarchy fixed, what
took extra work, and what is still broken. Reports are small YAML files sent as pull requests, and they are what
sets each board's colour in the gallery. Found a fix? Your coding agent can package it and open the pull request.
See [CONTRIBUTING.md](CONTRIBUTING.md).

## Repository layout

| Path | What |
| --- | --- |
| `boards/<board>/` | Board metadata (`board.yaml`), buyer's and installer's guide, picture |
| `reports/<board>/` | Owner reports, one YAML file each ([template](reports/TEMPLATE.yaml)) |
| `schemas/` | JSON Schemas that CI validates boards and reports against |
| `site/` | Static site generator; GitHub Pages deploys it on every push to `main` |
| `docs/` | Design record ([design.md](docs/design.md)); not published on the site |
| `tools/make-logo.py` | Generates the logo SVGs |
| `AGENTS.md` | Instructions for coding agents doing "the chromarchy thing" |

## Credits

Chromarchy builds on [MrChromebox](https://docs.mrchromebox.tech/)'s firmware, WeirdTreeThing's
[chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio) and
[alsa-ucm-conf-cros](https://github.com/WeirdTreeThing/alsa-ucm-conf-cros), and the
[chrultrabook](https://docs.chrultrabook.com/) community. It grew out of
[omarchy-redrix](https://github.com/shimon/omarchy-redrix).
