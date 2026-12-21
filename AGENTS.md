# Instructions for coding agents

You are helping the owner of a Chromebook running Omarchy (Arch Linux + Hyprland) on MrChromebox UEFI firmware.
The goal: find everything that isn't working well on this machine, fix what you can in priority order, and help the
owner contribute the fixes and a report back to this repository.

> The `chromarchy` command does steps 1 to 3 and 5 for everything the project already knows. Run it first
> (`chromarchy check`, then `chromarchy plan`), and work by hand only on what it leaves failing.
> `chromarchy context` prints the facts you need to start.

## Procedure

1. **Identify the machine.** `chromarchy check --json` does this and saves the baseline. By hand: board: `cat /sys/class/dmi/id/product_name`. Firmware: `cat /sys/class/dmi/id/bios_version`.
   CPU, RAM, kernel (`uname -r`), Omarchy version (`omarchy-version`), and parts (`lspci -nn`, `lsusb`,
   `ls /sys/bus/acpi/devices`, `aplay -l`, `journalctl -k -b`). Read `boards/<board>/` if it exists.
2. **Check every feature** and record a baseline before changing anything: display, keyboard and top-row keys,
   touchpad, Wi-Fi, Bluetooth, speakers, headphones, microphone, suspend/resume, GPU video decode, camera,
   touchscreen, pen, fingerprint, SD card, charging. Save the baseline; the report needs it.
3. **Fix in priority order:** speaker safety first, then core features (audio, suspend, GPU, input), then extras.
   Prefer known fixes in this repo and in the projects in the README credits over new work.
   For each feature still failing, read its playbook in [playbooks/](playbooks/) (for example
   [playbooks/suspend.md](playbooks/suspend.md)) and investigate in the order it gives.
   If you were started by `chromarchy figure-out <feature>`, the owner's answers and the facts it gathered are in
   the notes file your prompt names: read them before asking the owner anything they already answered. Keep the
   session journal your prompt names up to date as you go; the next figure-out session resumes from it.
4. **Turn each working fix into a fix module** under `fixes/<id>/` (or a package under `packages/<pkg>/`), as
   described in [docs/fixes.md](docs/fixes.md). New fixes start as `"status": "experimental"`. Then prove it:
   `chromarchy revert <id>`, confirm `chromarchy check` fails, `chromarchy fix <id>`, confirm it passes.
   Save each working step with `chromarchy save <feature> "<what it does>"`: a local commit on the `my-fixes`
   branch, labelled with the feature, so each feature's work can be sent on its own. Commit only this way, keep
   one feature per save, and never push.
5. **Send fixes per feature, or all at once.** `chromarchy contribute <feature>` sends one feature's saved commits
   as their own pull request, after the owner has seen the diff and agreed; sending again updates it. Once the
   whole machine works well, `chromarchy contribute --all` sends everything not sent yet with the owner's report
   (built by `chromarchy report` from the baseline and the final state). Point the owner to these when they are
   done with you; `chromarchy contribute` alone lists what is saved and what was sent.

## Hard rules

- Never flash firmware, write to the EC, or change write protection. Never touch the bootloader without the
  owner's explicit yes.
- Never use the AVS audio driver on a machine with a MAX98357A amplifier: it can damage the speakers. Treat any
  change to speaker amplifier settings as needing the owner's explicit yes.
- Keep every change reversible: install files through pacman packages, back up any config you edit.
- Do not push, open pull requests, or file issues upstream without the owner seeing them first.
- Do not file Omarchy-related issues with upstream projects such as chromebook-linux-audio; they do not support
  Omarchy. Report here instead.
- Leave serial numbers, MAC addresses, hostnames and personal names out of reports.

## Useful references

- Prior art for one board: [shimon/omarchy-redrix](https://github.com/shimon/omarchy-redrix)
- Firmware: [MrChromebox docs](https://docs.mrchromebox.tech/)
- Audio: [chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio),
  [alsa-ucm-conf-cros](https://github.com/WeirdTreeThing/alsa-ucm-conf-cros)
- Platform known issues: [chrultrabook docs](https://docs.chrultrabook.com/)
