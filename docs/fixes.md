# Writing a fix

A fix is a directory `fixes/<id>/` that the `chromarchy` command can match to a machine, check, apply and revert.
CI validates `fix.json` against [schemas/fix.schema.json](../schemas/fix.schema.json) and the scripts with ShellCheck.

## fix.json

```json
{
  "id": "audio-sof-adl",
  "title": "Chromebook audio for Alder Lake (UCM profiles, internal mics)",
  "feature": "speakers",
  "kind": "repair",
  "status": "stable",
  "priority": 10,
  "applies_to": {"platform": ["adl"]},
  "package_dir": "packages/chromebook-audio",
  "packages": ["chromebook-audio-ucm", "chromebook-audio-adl"],
  "needs_reboot": true,
  "risk": "low",
  "verified_on": ["redrix"],
  "description": "One paragraph: what it changes and why.",
  "credits": ["WeirdTreeThing/alsa-ucm-conf-cros (BSD-3-Clause)"]
}
```

| Field | Meaning |
| --- | --- |
| `id` | Same as the directory name, kebab-case. Name it after what it fixes or the part it targets, never a board (CI rejects board names); limit it with `applies_to.board` instead. Avoid renaming once merged: reports refer to it. |
| `feature` | The report feature it fixes (`speakers`, `camera`, `suspend`, ...) or `system`. |
| `kind` | `repair` is applied by a plain `chromarchy fix`; `tweak` (a preference, such as a charge limit) only when named. |
| `status` | `experimental` keeps a repair out of the default run until reports confirm it; `stable` otherwise. A fix for a whole platform needs reports from two boards before it becomes stable. |
| `priority` | Lower runs first: 0 speaker safety, 10 audio, 20 other core features, 50 extras, 80 tweaks. |
| `applies_to` | Any of `platform`, `board`, `tags` (any one must be present) and `not_tags` (none may be present). Tags come from `chromarchy check --json` under `.machine.tags`: codec and amp names (`max98390`), camera sensors (`ov5675`, `mipi_camera`, `uvc_camera`), `cros_fp`, `cros_keyboard`, `cros_charge_control` and more. Leave it empty to match every machine. |
| `package_dir`, `packages` | The PKGBUILD directory and which of its packages to install. A split PKGBUILD can serve several fixes. |
| `confirm` | `speaker` for anything that touches speaker amplifiers: the owner must type `yes` at a terminal, even with `--yes`. |
| `verified_on` | Boards with a report that confirms the fix. |

## Scripts

All optional. Each is run with `bash`, as the owner (never as root: use `as_root` for the steps that need it), with
`CHROMARCHY_HOME`, `CHROMARCHY_FIX_DIR`, `CHROMARCHY_STATE`, `CHROMARCHY_SYSROOT`, `CHROMARCHY_TAGS`,
`CHROMARCHY_BOARD` and `CHROMARCHY_PLATFORM` set. Source the helpers with:

```bash
# shellcheck source=../../lib/fixlib.sh
source "$CHROMARCHY_HOME/lib/fixlib.sh"
```

which give `have`, `readf` (reads through `CHROMARCHY_SYSROOT`), `say`, `as_root`, `backup_file`,
`restore_latest_backup`, `fix_json` and the package helpers.

| Script | Contract | Default when `packages` is set |
| --- | --- | --- |
| `check` | Read-only. Exit 0 if not needed or already applied, 1 if needed, 2 if not applicable here. The first line of output is the reason shown in `chromarchy plan`. | Needed unless every package is installed at the PKGBUILD's version |
| `apply` | Make the change. Idempotent. | Build with `makepkg` and install all packages in one `pacman -U` |
| `revert` | Undo it exactly. | `pacman -R` the packages |

## Rules

- Files outside your home directory are only ever installed by packages, so `pacman -R` undoes them. Per-user files
  are edited in place after `backup_file`. The one exception is `boot-logo`, below.
- Third-party files are fetched at a pinned commit in the PKGBUILD, never copied into this repository, and listed
  in [NOTICE.md](../NOTICE.md) with their licence.
- Never flash firmware, write the EC, change write protection or touch the bootloader. Never enable the AVS audio
  driver on a machine with a MAX98357A amplifier.
- Prove the fix before sending it: `chromarchy revert <id>`, the probe in `chromarchy check` fails;
  `chromarchy fix <id>`, it passes. A pull request for one feature (`chromarchy contribute <feature>`) carries that
  feature's check results; a full report comes with `chromarchy contribute --all` or on its own.
  Without a terminal (a coding agent, a script) `revert` takes its default answer, no, and changes nothing: run
  `CHROMARCHY_ASSUME=yes chromarchy revert <id>` there.
- If no probe in `lib/checks/` shows the problem, add one: the report can only say "fixed by Chromarchy" for what
  `check` can see.
  If the probe runs a command from a package Omarchy may not have, guard it with `have`, report `unknown` when it
  is missing, and add the command, its package and why it is needed to `RECOMMENDED_TOOLS` in `lib/tools.sh`, so
  `check` warns about it and `chromarchy tools` offers to install it.
  A tool that no check runs, but that a step the owner does by hand needs, gets `manual` in the last field: only
  `chromarchy tools` lists it.

## boot-logo

`chromarchy fix boot-logo` replaces the coreboot rabbit at power-on. MrChromebox firmware 2609.0 and later can show a
BMP from the EFI partition ("Boot Splash Settings" in its setup screen); the fix makes the same choice from Linux:

1. It copies a logo that suits the screen to `EFI/BootSplash/logo.bmp` on the EFI partition, the file the firmware's
   own import uses. pacman cannot own a file there, so the fix keeps what it replaced in its state directory.
2. It sets the firmware's `BootSplashPath`, `BootSplashEnable` and `BootSplashType` EFI variables. These are settings,
   like the boot order: nothing is flashed and the bootloader is untouched.

`BootSplashPath` must name the disk exactly as the firmware does, so the fix takes the disk's part from the boot entry
the firmware creates for it. If no entry, or more than one, fits, it does not guess: it leaves the settings alone and
prints the steps to choose the file in the setup screen.

If the firmware cannot read the file it shows its built-in logo and boots as usual. Windows shows the firmware's logo
while it starts, so on a dual-boot machine the Chromarchy logo appears there too. `chromarchy revert boot-logo` puts
back the previous settings and file. The images are made by `python3 tools/make-logo.py --boot`.
