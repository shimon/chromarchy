# Chromarchy: high-level technical design

Written December 2026. This is the project's design record; update it when the design changes.

## Goals

Chromarchy makes a used Chromebook a great Omarchy laptop, and makes the next owner's path shorter than the last one's. The pitch is two lines: **great laptops, cheap**. Enterprise Chromebooks are well-built machines (metal, good screens, pens, fingerprint readers) that sell used for a fraction of their price because ChromeOS support ends. Once MrChromebox's UEFI firmware is on them, they are ordinary x86 PCs that need a known set of fixes.

The project has three parts, each feeding the next:

1. **Confidence before buying.** A gallery of boards by ChromeOS board name (redrix, screebo, jinlon) with a photo and a red, yellow or green support level, backed by real owner reports.
2. **A command that fixes the machine.** `chromarchy` identifies the board and its exact parts, checks every feature, and applies known fixes in priority order. It is deterministic: no agent is needed for anything the project already knows how to fix.
3. **A path for the unknown, and a loop back.** When a feature has no known fix, the owner's coding agent investigates with Chromarchy's playbooks, turns the result into a fix module, and opens a pull request. Every user also files a structured report, which is what moves a board's colour in the gallery.

**Every run ends in a report, and every new fix flows back to the repo.**

```mermaid
flowchart LR
  subgraph machine["On the owner's Chromebook: the chromarchy command, no agent needed"]
    direction LR
    identify[Identify] --> check[Check] --> plan[Plan] --> fix[Fix] --> verify[Verify] --> report[Report]
  end
  verify -- still failing --> agent["Owner's coding agent<br/>AGENTS.md and playbooks"]
  agent -- fix PR --> repo["chromarchy repo<br/>boards, fixes, reports"]
  report -- report PR --> repo
  repo -- CI recomputes colours and rebuilds the site --> gallery["Gallery site<br/>colour per board"]
```

The command handles everything already known; the agent handles the rest and sends it back as a fix, so the next owner of the same board gets it from the command.

**Out of scope for now:** flashing firmware (we link to MrChromebox and never automate it), ChromeOS-side tools, ARM Chromebooks (MediaTek and Qualcomm need depthcharge boots and a different Omarchy build), and non-Omarchy distros, though fixes that are not Omarchy-specific should go upstream so every distro benefits.

## What we build on

Chromarchy is a thin, Omarchy-specific layer over community projects that already solve the hard hardware problems. It should package and orchestrate them, not reimplement them.

| Project | What it gives us | How Chromarchy uses it |
| --- | --- | --- |
| [MrChromebox firmware](https://docs.mrchromebox.tech/docs/supported-devices.html) | UEFI Full ROM for most Intel and AMD boards, with the write-protect method per board | Step 1 of How it works, linked not automated. The supported-devices list seeds board metadata. |
| [chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio) and [alsa-ucm-conf-cros](https://github.com/WeirdTreeThing/alsa-ucm-conf-cros) (WeirdTreeThing) | The audio fix: ChromeOS UCM profiles, per-platform modprobe and WirePlumber configs, the speaker-safety rules | Repackaged at pinned commits, per platform. Its `setup-audio` script exits on Omarchy (`grep -i omarchy /etc/os-release` then "Use a real distro"), so calling it is not an option. Both repos are BSD-3, which allows this with credit. |
| [Chrultrabook docs](https://docs.chrultrabook.com/docs/installing/installing-linux.html) and [forum](https://forum.chrultrabook.com/) | Per-platform known issues, post-install steps, kernel minimums (6.19+ today) | Linked from playbooks; source of first-pass board status. |
| [maximeallanic/redrix-linux](https://github.com/maximeallanic/redrix-linux) and similar per-board repos | Deep per-board work (speaker DSM files, camera tunings) | Credited and linked from board pages; pulled in where licences allow. |

### Lessons from omarchy-redrix

[omarchy-redrix](https://github.com/shimon/omarchy-redrix) is effectively Chromarchy's prototype for one board, and its shape mostly carries over:

- **Read-only diagnose first, then opt-in fixes.** `scripts/diagnose` with OK/WARN/FAIL and a hint per failure is exactly the `chromarchy check` UX. It generalises once board-specific checks become data.
- **Fixes as pacman packages.** Every fix is removable with `pacman -R` and puts things back. That is the right reversibility story and stays the default.
- **Pinned upstream, fetched at build time.** `chromebook-audio-adl` pins WeirdTreeThing's commits and ships their licences. Chromarchy keeps that rule: no vendored third-party files, a NOTICE table of pins.
- **Most fixes are per platform, not per board.** Audio is per SoC family (adl, mtl, jsl, cml); the camera fix depends on the sensor (OV5675 vs Hi-556 on the same board); the thermald fix is per board. The data model needs all three scopes.
- **Components vary within a board.** Redrix ships two camera sensors. Reports and fixes must key on detected parts, not only the board name.
- **Some "bugs" are hardware or unit faults** (the right USB-C port never negotiating PD; power loss when moved). Reports need a place for unit-specific findings that should not turn a board red.
- **Opt-in vs default.** Charge limits and hybrid sleep are preferences, not repairs. Fixes carry a `kind` so the command applies repairs and only offers tweaks.

## Repository layout and data model

Everything the gallery shows and the command does is driven by three kinds of plain files in one repo: **boards**, **fixes** and **reports**. CI validates them against JSON Schemas and compiles them into one `index.json` that both the site and the command read, so the command at runtime needs only bash and `jq`, never a YAML parser.

```
chromarchy/
  bin/chromarchy            # the command (bash)
  lib/checks/<feature>.sh   # probes: audio, camera, gpu, suspend, keyboard, ...
  lib/identify.sh           # board + component inventory
  install                   # the curl | bash entry point
  boards/<board>/board.yaml # metadata, variants, image credit
  boards/<board>/photo.webp
  fixes/<fix-id>/fix.json   # what it applies to, how to check, apply, revert
  fixes/<fix-id>/apply, revert, check  (scripts)
  packages/<pkg>/PKGBUILD   # files a fix installs, as a pacman package
  reports/<board>/<yyyy-mm-dd>-<id>.yaml
  playbooks/<feature>.md    # how to debug audio, camera, sleep... (for humans and agents)
  AGENTS.md, CLAUDE.md -> AGENTS.md, .claude/skills/chromarchy/SKILL.md
  schemas/                  # board, fix, report JSON Schemas
  site/                     # static gallery generator -> GitHub Pages
  NOTICE.md                 # third-party pins and licences
```

### Board

Keyed by the lowercase ChromeOS board name, which on MrChromebox firmware is the DMI `product_name` (Redrix reads `Redrix`). It records marketing names, baseboard family (brya, rex, hatch, dedede), SoC platform code (adl, mtl, cml, jsl), MrChromebox support and write-protect method, and known component variants (for example camera: OV5675 or Hi-556). Support level is **not** stored here; it is computed from reports.

### Fix

A fix is a small module with a stable id, matched to a machine by any mix of platform, board and detected component (identify's tags), and ordered by priority. Its metadata is `fix.json`, not YAML, so the command needs only `jq` and no build step on the owner's machine; boards and reports stay YAML because only CI reads them. The full contract is in [fixes.md](fixes.md).

```json
{
  "id": "audio-sof-mtl", "feature": "speakers",
  "kind": "repair", "status": "experimental",
  "applies_to": {"platform": ["mtl"]},
  "priority": 10,
  "package_dir": "packages/chromebook-audio", "packages": ["chromebook-audio-ucm", "chromebook-audio-mtl"],
  "needs_reboot": true, "risk": "low", "verified_on": []
}
```

`kind: repair` is applied by default and `tweak` only when named. `status: experimental` keeps a repair out of the default run until a report confirms it on real hardware; speaker safety exclusions are fixes too (`speaker-guard-avs-max98357a`, priority 0).

`check` exits 0 if the fix is not needed or already applied, so every fix is idempotent. Where a fix installs files it does so through a package in `packages/`; `revert` is then `pacman -R`. Per-user changes (browser flags, Hyprland bindings) back up each edited file, as `user-config/apply` does today.

### Report

One YAML file per machine per run, described under Reports below.

## The gallery site

The main page is a static site generated from `index.json` and published to GitHub Pages on every merge to `main`. The README carries the same pitch and links to it, since GitHub cannot render a styled gallery itself.

**Page order:** the pitch (great laptops, cheap), How it works, then the gallery. Each card shows the board name large (`screebo`), its marketing name small (Asus Chromebook Plus CX54), a photo, the support colour, SoC, typical used price, and report count. Filters: colour, price band, platform, screen size. A board page holds the feature matrix, component variants, the fixes that apply, and every report.

### Support levels

The colour is computed from reports, never hand-set, so it cannot drift from evidence. Features are split into **core** (display, keyboard, touchpad, Wi-Fi, speakers and headphones, internal mic, suspend and resume, GPU video acceleration) and **extras** (camera, fingerprint, touchscreen, pen, Bluetooth, top-row keys, charge control).

| Colour | Meaning | Rule over reports from the last 12 months |
| --- | --- | --- |
| Green | Works well with Chromarchy | Every core feature works after `chromarchy fix`, with no manual hacking, in at least one report on a current Omarchy release |
| Yellow | Works, with caveats | Every core feature works, but some need manual steps, or an extra is broken |
| Red | Not recommended yet | Any core feature broken in the latest reports, or no MrChromebox UEFI Full ROM |
| Grey | Untested | No reports yet; shows MrChromebox status only |

Boards drift as kernels and Omarchy change, so reports older than 12 months stop counting, and a newer report with a regression wins over older good ones.

## How it works (site and README copy)

1. **Install UEFI firmware.** Put the Chromebook in developer mode, disable firmware write protection (a SuzyQ cable on most newer boards), and flash [MrChromebox's UEFI Full ROM](https://docs.mrchromebox.tech/docs/fwscript.html). Back up the stock firmware first. Your Chromebook is now an ordinary PC.
2. **Install Omarchy** from a USB stick, as on any laptop.
3. **Run Chromarchy.** `curl -fsSL <chromarchy url>/install | bash` checks sound, camera, graphics, sleep, keys and more, applies the known fixes for your exact board and parts, and tells you what is left. Then send your report, so the next owner knows what to expect.

## The chromarchy command

`chromarchy` is a bash tool, like Omarchy's own `omarchy-*` scripts, that runs one pipeline: identify, check, plan, fix, verify, report. Running it with no arguments does the whole thing interactively; each stage is also a subcommand.

| Command | Does | Changes the system |
| --- | --- | --- |
| `chromarchy check [--json]` | Identify the machine and probe every feature; OK, WARN, FAIL or UNKNOWN with a hint | No, needs no root |
| `chromarchy plan` | List matching fixes in priority order, repairs vs tweaks, reboot needs | No |
| `chromarchy fix [--yes] [id...]` | Apply planned repairs (and chosen tweaks), then re-check | Yes, after one confirmation |
| `chromarchy fix firmware` | Print MrChromebox's upgrade steps when `check` reports a newer release | No, never flashes or runs a step |
| `chromarchy revert <id>` | Undo one fix | Yes |
| `chromarchy report` | Build a report from the stored check history, ask the few questions only a human can answer, submit it | No (opens a PR) |
| `chromarchy agent` | Hand the remaining failures to a coding agent (next section) | Through the agent |
| `chromarchy update` | Pull the latest fixes and board data | Only its own checkout |

### Identify

Board from DMI `product_name`; firmware from `bios_version` (MrChromebox or not); SoC platform from the CPU model; then a component inventory from ACPI and bus IDs: audio codec and amps (for example RT5682S plus MAX98390), camera sensor (OVTI5675), fingerprint MCU (`/dev/cros_fp`), touchpad and touchscreen controllers, Wi-Fi and Bluetooth PCI and USB IDs. Versions of the kernel, Omarchy, Mesa, PipeWire and firmware go into every check record. Serial numbers, MAC addresses and hostnames are never collected.

### Check

Each feature has a probe in `lib/checks/` that tests the outcome a user cares about, not a config detail. Examples: audio passes when PipeWire has a non-dummy sink and the UCM profile loaded; GPU passes when `vainfo` lists decode profiles and the browser flags are set; suspend reads S0ix residency after a short test cycle, only when the user opts in to that test. The first run on a machine is saved as the **baseline**, which is what makes a report's "worked at first run" a measured fact rather than a memory.

### Plan and fix

Matching is pure data: fixes whose `applies_to` matches this machine and whose `check` says needed. Order is safety first (speaker protection before anything else), then core features, then extras, then tweaks. Every fix is idempotent and reversible; anything that installs files goes through pacman; the tool never flashes firmware, writes the EC, or changes the bootloader without a separate explicit prompt.

### Delivery

`curl -fsSL <url>/install | bash` clones the repo to `~/.local/share/chromarchy` at a release tag, puts `chromarchy` on the PATH and runs `chromarchy`. Packages are built locally with `makepkg` from that checkout, as omarchy-redrix does today, so nothing is installed from a binary the user has not seen the recipe for.

## The agent path

When `chromarchy fix` finishes with features still failing, the deterministic part is done and an agent takes over. Chromarchy does not ship or pick an agent; it makes the repo itself the agent's instructions, so Claude Code, Codex, opencode or any tool that reads `AGENTS.md` can do "the chromarchy thing".

**What the repo provides:**

- `AGENTS.md` (with `CLAUDE.md` linking to it, and a Claude Code skill wrapping the same text): the procedure, the safety rules and the contribution format.
- `playbooks/<feature>.md`: how an expert debugs each feature on Chromebooks (audio: codec, topology, UCM, amp safety; camera: IPU, sensor, libcamera tuning; suspend: S0ix residency, wake sources, EC events), with links to the community docs.
- `chromarchy check --json` and `chromarchy context`: a machine-readable snapshot (inventory, versions, failing probes, logs) so the agent starts from facts, not guesses.
- Fix and report templates, so what the agent produces is already in the shape CI accepts.

**The procedure an agent follows:**

1. Run `chromarchy` (check, plan, fix) and stop if nothing fails.
2. For each remaining failure, core features first: read the playbook, investigate, and try changes only in reversible ways (drop-in configs, packages, backups).
3. When something works, turn it into a fix module (`fix.json`, `check`, `apply`, `revert`, a package if files are installed), then prove it: revert, confirm the probe fails, apply, confirm it passes.
4. Save each working step for its feature (`chromarchy save <feature>`), a local commit on `my-fixes`.
5. Send one feature's commits as a pull request (`chromarchy contribute <feature>`), or everything with the report once the machine works well (`chromarchy contribute --all`), after showing the user the diff.

**Hard rules for agents:** never flash firmware, write the EC or change write protection; never use AVS on a max98357a amp (it can burn the speakers), and treat any speaker-amp change as needing the user's explicit yes; never push or open a PR without the user seeing it.

### Contributing a fix back

Fixes are per feature, and a machine may need several (camera, audio, a few rounds of suspend that touch other features). So each `figure-out` session saves its work as commits on one local branch, `my-fixes`, labelled with a `Chromarchy-Feature:` trailer. One branch keeps every fix active while the next feature is worked on. `chromarchy contribute <feature>` copies that feature's commits onto upstream main in a temporary worktree, on `chromarchy/<board>-<feature>`, and opens or updates its PR with the feature's check results; a commit that builds on another feature's can't be split out, so it suggests `--all`, which sends everything not sent yet with the full report. `chromarchy update` rebuilds `my-fixes` on upstream main, dropping commits whose PR merged (asked through `gh`) or that upstream already has. What was sent is recorded in `contributions.json` in the state directory.

The PR is small and reviewable: one `fixes/<id>/` directory, maybe one `packages/<pkg>/`, and the check results (or the report) that prove it on real hardware. CI runs ShellCheck, schema validation and `makepkg` in an Arch container, as omarchy-redrix's CI does. A maintainer reviews anything that touches the system; a fix that applies to a whole platform needs reports from two boards before `kind: repair` turns it on by default.

## Reports

A report is mostly generated, not written. `chromarchy report` fills in everything a machine can know from the stored baseline and latest check, and asks the owner only what it cannot: notes, how daily use feels, and anything flaky. Filing one is the last step of `chromarchy`, not a separate chore.

```yaml
# illustrative values, not a real report
schema: 1
board: screebo
submitted: 2026-12-20
system:
  model: ASUS Chromebook Plus CX54 (CX5403)
  cpu: Intel Core Ultra 5 115U
  ram_gb: 16
  storage: NVMe 256 GB
  firmware: MrChromebox-2603.2
software:
  kernel: 7.2.1-arch1-1
  omarchy: 4.1.0
  chromarchy: v0.3.0
  mesa: 26.2.1
components:            # detected, never typed by hand
  audio_codec: rt5682s
  speaker_amp: max98390
  camera_sensor: ovti5675
  fingerprint: cros_fp/fpc1025
  wifi: 8086:7e40
features:
  speakers:    { status: fixed_by_chromarchy, fixes: [audio-sof-ucm-mtl] }
  camera:      { status: fixed_by_hacking, notes: "see PR #42" }
  suspend:     { status: works_out_of_box, s0ix_residency_pct: 98.7 }
  fingerprint: { status: broken, notes: "enrol fails, same as redrix before crfpmoc fixes" }
unit_notes: "Right USB-C port does not negotiate PD (unit-specific?)"
notes: |
  Free text from the owner.
```

Each feature takes one of four statuses, matching the four questions in the brief: **works\_out\_of\_box** (passed in the baseline), **fixed\_by\_chromarchy** (failed in the baseline, passes after listed fixes), **fixed\_by\_hacking** (passes, but by changes not yet in Chromarchy), **broken**. The first two are set by the tool, never by hand; `unit_notes` holds faults that may be one unit's hardware and does not affect the board's colour.

### Submission

The tool writes `reports/<board>/<date>-<random id>.yaml`, shows it in full, and on a yes opens a PR with `gh` (fork, branch, commit, PR with a template). Without `gh` or a GitHub account, it prints a prefilled GitHub "new file" link, so contributing never requires an agent. CI validates the schema and that the board exists; a report-only PR that passes is safe to merge automatically, because it changes no code, and the site rebuilds the board's colour on merge.

No identifying data is collected; the random id only keeps file names unique. Owners can update their report later by editing their own file in a new PR.

## Anchor boards

Four boards anchor v1: two high-end ones Shimon owns, and two cheap ones proposed for the "new lease on life" end. Each anchor gets a complete board page, a full set of fixes and at least one report before the gallery launches. Platform coverage matters as much as the boards: each anchor brings a different SoC family, so its audio and GPU fixes carry over to many sibling boards.

| Board | Machine | Platform (family) | Role | Status |
| --- | --- | --- | --- | --- |
| redrix | HP Elite Dragonfly Chromebook | Alder Lake (brya) | High end, done | Fixes exist in omarchy-redrix; migrate them |
| screebo | ASUS ExpertBook CX54 Chromebook Plus (CX5403) | Meteor Lake (rex) | High end, newest | Next. On MrChromebox's list; few Linux reports anywhere ([forum](https://forum.chrultrabook.com/t/most-powerful-chromebook-with-native-linux-support/8569)) |
| jinlon (proposed) | HP Elite c1030 Chromebook / HP Chromebook x360 13c | Comet Lake (hatch) | Cheap premium: aluminium, 3:2 screen, 8 to 16 GB | UEFI Full ROM, SuzyQ ([MrChromebox](https://docs.mrchromebox.tech/docs/supported-devices.html)); audio script supports cml |
| a dedede board (proposed, for example drawcia) | Education 11.6" convertibles | Jasper Lake (dedede) | The floor: Celeron or Pentium, often 4 GB and eMMC | UEFI Full ROM, SuzyQ plus a jumper; audio script supports jsl |

Sibling boards of the same family (other brya, rex, hatch and dedede boards) get board pages seeded from MrChromebox data and show grey until someone reports. Used prices are left out until we check sold listings; that check is part of building each board page.

There is clear appetite at the low end: community repos already squeeze Omarchy onto 4 GB machines ([omarchy-kefka](https://github.com/zoan37/omarchy-kefka)) and ARM Chromebooks ([lenovo-slim3-chromebook-omarchy](https://github.com/zoan37/lenovo-slim3-chromebook-omarchy)). Those are candidates for later, or for linking from the gallery.

## Decisions

Shimon accepted every recommended answer on 2026-12-15. The cheap anchors are jinlon, which he owns, and drawcia. Their board pages start from public MrChromebox, chrultrabook and HP data until someone runs Chromarchy on them. The gallery is served with GitHub Pages from the same repo; a custom domain comes later.

| Question | Options | Decided |
| --- | --- | --- |
| How do we handle the audio script refusing Omarchy? | Repackage WeirdTreeThing's pinned files per platform (as omarchy-redrix does) · patch the check out and run his script · ask him to lift it | Repackage, credit him prominently, and route all Omarchy audio bugs to Chromarchy so his tracker never sees them. BSD-3 allows it; the refusal says he does not want Omarchy users, so we should not depend on or burden his script. |
| What happens to omarchy-redrix? | Absorb into Chromarchy and archive with a pointer · keep both | Absorb: its packages become `chromebook-audio-adl` (shared by all Alder Lake boards) plus redrix-specific fixes; its docs become the redrix board page. |
| Which cheap boards anchor the low end? | jinlon (Comet Lake) and a Jasper Lake dedede board · an octopus Gemini Lake board (cheaper, weaker) · voxel (Tiger Lake) | jinlon plus one dedede board: two different audio platforms, both supported by MrChromebox, and a real price spread. You or a contributor would need the hardware. |
| Should report-only PRs merge automatically? | Auto-merge when CI passes · maintainer review for all | Auto-merge: they change no code, CI checks the schema, and a stuck queue would discourage the habit we want. Fix PRs always get review. |
| Where do board photos come from? | Owners' own photos under CC BY · press images | Owners' photos, with a neutral outline drawing until one arrives. Manufacturer press shots are copyrighted, so we avoid them. |
| How are fixes delivered? | Local `makepkg` from a pinned checkout · a signed pacman repo built by CI · AUR | Local `makepkg` for v1: transparent, no signing keys to guard. A signed repo can come later if build times hurt on slow boards. |
| When does the repo go public? | Now · after redrix and screebo are in | After redrix and screebo are migrated and the command works on both. It was created private because that is the only option open to me. |

One smaller point: the name is close to two small existing repos ([chromarchy-login-screen](https://github.com/yfarkash/chromarchy-login-screen), [cromarchy](https://github.com/youfun/cromarchy)). Neither looks like a conflict, but it is worth a look before announcing.

## Milestones

Each milestone ends with something usable, and Screebo comes second so the design is tested on a board nobody has documented yet.

1. **Skeleton.** Schemas, `index.json` build, CI (ShellCheck, schema, `makepkg`), README with the pitch and How it works.
2. **Redrix migrated.** omarchy-redrix's `diagnose` becomes generic probes plus redrix data; its packages become fixes. `chromarchy check` and `fix` reproduce today's results on Redrix. First report filed.
3. **Screebo.** Run `chromarchy check` on Shimon's CX54, then work through failures with the agent path, writing Meteor Lake fixes as we go. This is the real test of the agent procedure and the report flow.
4. **Reports and gallery.** `chromarchy report` with `gh` and the no-`gh` link; the static site with computed colours; GitHub Pages.
5. **Cheap anchors.** jinlon and a dedede board, depending on who has the hardware.
6. **Public launch.** Flip the repo public, post to the Omarchy and chrultrabook communities, invite reports.

## Sources

- [shimon/omarchy-redrix](https://github.com/shimon/omarchy-redrix), read 2026-12-15
- [WeirdTreeThing/chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio), `setup-audio` read 2026-12-15
- [MrChromebox supported devices](https://docs.mrchromebox.tech/docs/supported-devices.html)
- [Chrultrabook: installing Linux](https://docs.chrultrabook.com/docs/installing/installing-linux.html)
- [Chrultrabook forum: Linux on SCREEBO](https://forum.chrultrabook.com/t/anyone-running-linux-on-screebo-who-can-share-their-experience/8610)
