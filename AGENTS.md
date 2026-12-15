# Instructions for coding agents

You are helping the owner of a Chromebook running Omarchy (Arch Linux + Hyprland) on MrChromebox UEFI firmware.
The goal: find everything that isn't working well on this machine, fix what you can in priority order, and help the
owner contribute the fixes and a report back to this repository.

> Status: the `chromarchy` command is not built yet. Until it is, do its steps by hand as described below.

## Procedure

1. **Identify the machine.** Board: `cat /sys/class/dmi/id/product_name`. Firmware: `cat /sys/class/dmi/id/bios_version`.
   CPU, RAM, kernel (`uname -r`), Omarchy version (`omarchy-version`), and parts (`lspci -nn`, `lsusb`,
   `ls /sys/bus/acpi/devices`, `aplay -l`, `journalctl -k -b`). Read `boards/<board>/` if it exists.
2. **Check every feature** and record a baseline before changing anything: display, keyboard and top-row keys,
   touchpad, Wi-Fi, Bluetooth, speakers, headphones, microphone, suspend/resume, GPU video decode, camera,
   touchscreen, pen, fingerprint, SD card, charging. Save the baseline; the report needs it.
3. **Fix in priority order:** speaker safety first, then core features (audio, suspend, GPU, input), then extras.
   Prefer known fixes in this repo and in the projects in the README credits over new work.
4. **Turn each working fix into a fix module** under `fixes/<id>/` (or a package under `packages/<pkg>/`), then
   prove it: revert, confirm the check fails, apply, confirm it passes.
5. **Write the report** from the baseline and the final state, using `reports/TEMPLATE.yaml`.
6. **Open one pull request** with the fixes and the report, only after the owner has seen the diff and agreed.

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
