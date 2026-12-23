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

> Status: early. The board gallery is live and the first version of the `chromarchy` command is here. Its fixes are
> proven on redrix (Alder Lake); everything else is new and needs testing on real machines.

**Site:** <https://shimon.github.io/chromarchy/> · **Contribute:** [CONTRIBUTING.md](CONTRIBUTING.md) ·
**Coding agents:** [AGENTS.md](AGENTS.md)

## How it works

1. **Install UEFI firmware.** Enable developer mode, disable firmware write protection, and flash
   [MrChromebox's UEFI Full ROM](https://docs.mrchromebox.tech/docs/fwscript.html). Back up the stock firmware first.
2. **Install Omarchy** from a USB stick, as on any laptop.
3. **Run Chromarchy** to get everything working smoothly, then file your report so the next owner knows what to expect:

   ```sh
   curl -fsSL https://shimon.github.io/chromarchy/install | bash
   ```

## The chromarchy command

The installer clones this repository to `~/.local/share/chromarchy`, links `chromarchy` into `~/.local/bin` and runs
it. Running `chromarchy` with no arguments does the whole pipeline: check, plan, ask once, fix, verify, offer a report.
Each stage is also a subcommand:

| Command | Does | Changes the system |
| --- | --- | --- |
| `chromarchy check [--json]` | Identify the board and its parts, probe every feature, print OK/WARN/FAIL with hints. The first run is saved as the baseline. | No, and never needs root |
| `chromarchy plan [--json]` | List the fixes for this machine: repairs, experimental fixes, optional tweaks | No |
| `chromarchy fix [--yes] [id...]` | Apply the planned repairs (or the fixes named), then re-check | Yes, after one confirmation |
| `chromarchy fix firmware` | Print the steps to upgrade to the latest MrChromebox firmware, for you to run. `check` mentions a newer release as information only; it looks up the release number on GitHub, at most twice a day | No, it runs none of the steps |
| `chromarchy revert <id>` | Undo one fix (`pacman -R` for packaged fixes) | Yes |
| `chromarchy verify` | Check again and compare each feature with the baseline | No |
| `chromarchy report` | Write your report from the baseline and the latest check, then open a pull request (with `gh`) or give you a link | No |
| `chromarchy keys [show\|default\|test\|on\|off\|remove]` | The keyboard map: what each top-row key does, which keys set screen and keyboard brightness, a live key test, the default map (Fullscreen, Overview, Screenshot, F-keys and console switching on the top row) and opt-in tweaks (launcher as Ctrl, Left Ctrl and Right Alt as Super, Right Ctrl as push-to-talk) | Your Hyprland config, and with your yes keyd and its config in /etc/keyd |
| `chromarchy figure-out <feature>` | For something still wrong, such as `suspend`: asks what you see (closing the lid does nothing, it wakes by itself...), gathers the facts it can read, and starts your Omarchy default coding agent on that feature's playbook in [playbooks/](playbooks/) | No; the agent asks before it changes anything |
| `chromarchy save <feature> [message]` | Save what changed in the checkout as a local commit for one feature, on the `my-fixes` branch. `figure-out` and your agent do this as they go | Only its own checkout |
| `chromarchy contribute [feature \| --all]` | Send your fixes back. With a feature, opens a pull request with just that feature's commits (run it again to update it); with `--all`, everything not sent yet plus your report; alone, lists what is saved and sent. Shows the diff first, uses `gh` or prints the steps by hand. `figure-out` offers it once a feature works | Only its own checkout, after you agree |
| `chromarchy tools` | List the recommended tools from other packages that some checks use (`vainfo`, `alsaucm`...) or that MrChromebox's firmware script needs (`dmidecode`), why each is needed, and offer to install the missing ones (default No). `check` only warns when one it uses is missing; it never installs | Only after you answer yes (`sudo pacman -S --needed ...`) |
| `chromarchy context` | Machine facts, check results and kernel log lines for a coding agent | No |
| `chromarchy update` | Pull the latest fixes and board data; your saved fixes stay on top, and ones merged upstream drop out | Only its own checkout |

`chromarchy fix boot-logo` is an optional tweak that shows the Chromarchy logo at power-on instead of the coreboot
rabbit, through the custom logo setting in MrChromebox firmware 2609.0 and later. It flashes nothing: see
[docs/fixes.md](docs/fixes.md#boot-logo).

Fixes live in `fixes/<id>/` and anything that installs files is a pacman package in `packages/`, built locally with
`makepkg` so you can read every recipe. Third-party files are fetched at pinned commits; see [NOTICE.md](NOTICE.md).
How to write a fix: [docs/fixes.md](docs/fixes.md).

## Contributing

Every owner who runs Chromarchy is asked to send a short report: what worked at first, what Chromarchy fixed, what
took extra work, and what is still broken. Reports are small YAML files sent as pull requests, and they are what
sets each board's colour in the gallery. Found a fix? Your coding agent can package it and open the pull request.
See [CONTRIBUTING.md](CONTRIBUTING.md).

## Repository layout

| Path | What |
| --- | --- |
| `bin/chromarchy`, `lib/` | The command and its probes (`lib/checks/`) |
| `fixes/<id>/` | Fix modules: `fix.json` plus optional `check`, `apply`, `revert` scripts |
| `packages/<pkg>/` | PKGBUILDs for files that fixes install |
| `install` | The `curl \| bash` installer, also served from the site |
| `tests/run` | Runs the command against fake machines |
| `boards/<board>/` | Board metadata (`board.yaml`), buyer's and installer's guide, picture |
| `reports/<board>/` | Owner reports, one YAML file each ([template](reports/TEMPLATE.yaml)) |
| `schemas/` | JSON Schemas that CI validates boards and reports against |
| `site/` | Static site generator; GitHub Pages deploys it on every push to `main` |
| `docs/` | Design record ([design.md](docs/design.md)); not published on the site |
| `tools/make-logo.py` | Generates the logo SVGs, and with `--boot` the firmware boot logo |
| `AGENTS.md` | Instructions for coding agents doing "the chromarchy thing" |

## Credits

Chromarchy builds on [MrChromebox](https://docs.mrchromebox.tech/)'s firmware, WeirdTreeThing's
[chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio) and
[alsa-ucm-conf-cros](https://github.com/WeirdTreeThing/alsa-ucm-conf-cros), and the
[chrultrabook](https://docs.chrultrabook.com/) community. It grew out of
[omarchy-redrix](https://github.com/shimon/omarchy-redrix).
