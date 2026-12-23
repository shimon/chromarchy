# Playbook: fingerprint

How to get the fingerprint reader working on a Chromebook running Omarchy, from driver to lock screen. Written for
owners and their coding agents. Work down the layers in order: each needs the one above it.

**Status of this playbook:** first draft (December 2026), written on redrix with Omarchy 4.6.2.
Confirmed there: sudo by touch, and unlocking by touch right after sleep. Not tried yet: a restart, and enrolling
through Omarchy's own panel.

## Safety first

- **Never flash the fingerprint MCU** or change its write protection, and never write to
  `/sys/class/chromeos/cros_fp/reboot`. Reading `version` there is fine.
- **PAM decides who gets in.** Keep a root shell open (`sudo -s` in a second terminal) while changing `/etc/pam.d`,
  and test `sudo` in a new terminal before closing it. The password must always stay as the fallback.
- Prefer Omarchy's own scripts over hand edits: its removal command then undoes everything.

## The layers

| Layer | Check | If it fails |
| --- | --- | --- |
| 1. Kernel sees the MCU | `cat /sys/class/chromeos/cros_fp/version`, `ls -l /dev/cros_fp` | No reader, or the kernel lacks the cros_ec driver for its bus: `journalctl -k -b \| grep -i cros` |
| 2. Driver | `pacman -Q libfprint-crfpmoc` | `chromarchy fix fingerprint-crfpmoc`. Stock libfprint and `libfprint-git` have no ChromeOS driver |
| 3. Enrolment | `fprintd-list "$USER"`, `fprintd-verify` | `fprintd-enroll`; errors are in `journalctl -b -u fprintd` |
| 4. Omarchy sees the reader | `omarchy-hw-fingerprint; echo $?` prints 0 | `chromarchy fix fingerprint-omarchy-setup` |
| 5. Logins use it | `grep -l pam_fprintd /etc/pam.d/*` lists `sudo`, `polkit-1` and `omarchy-lock-fingerprint` | Setup > Security > Fingerprint, or `sudo fixes/fingerprint-crfpmoc/enable-auth` with a finger enrolled |

`chromarchy check` reports layers 1 to 5 under Fingerprint.

## "fprintd works, but there is no option for the lock screen"

Layer 4. Omarchy shows its menu entry, first-run invitation and setup only when `omarchy-hw-fingerprint` succeeds. That
looks at USB devices, and the ChromeOS reader is on SPI (UART on some AMD boards). It also reads
`/usr/share/omarchy-platform/fingerprint-readers`, lines of `<file glob> <what the file reads when usable>`, and the
`chromebook-fingerprint-reader` package installs that file with the marker
`/sys/class/chromeos/cros_fp/device/modalias` = `platform:cros-ec-dev`.

Omarchy's setup keeps a libfprint that is neither `libfprint` nor `libfprint-git`, so it does not replace
`libfprint-crfpmoc` (checked in 4.6.2; check again if a later setup breaks layer 2).

## What turning it on changes

- `/etc/pam.d/sudo` and `/etc/pam.d/polkit-1`: `pam_fprintd` first, then the password. A gate before it skips the
  reader while the lid is closed.
- `/etc/pam.d/omarchy-lock-fingerprint`: the lock screen uses the reader only when this file exists. The password
  works alongside it.
- An `fprintd` resume hook and stop timeout, so the reader comes back after sleep.

The login screen after a boot is separate and keeps asking for the password.

Undo with `omarchy-remove-security-fingerprint`. It also **deletes the enrolled prints and removes fprintd**. To only
turn it off for logins, delete the `pam_fprintd` and `omarchy-hw-laptop-closed` lines from `sudo` and `polkit-1`, and
delete `/etc/pam.d/omarchy-lock-fingerprint`.

## Prove it

1. `sudo -k; sudo true` in a new terminal: touch the reader. Then again with a wrong finger: the password prompt follows.
2. Super+Ctrl+L, then touch the reader. Lock again and use the password.
3. Sleep, wake, and unlock with the finger.
4. Reboot, then unlock with the finger: enrolled prints must survive a restart.
