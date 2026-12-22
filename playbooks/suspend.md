# Playbook: sleep and resume

How to debug suspend on a Chromebook running Omarchy on MrChromebox UEFI firmware. Written for owners and their
coding agents. Work through the steps in order and write down what you find: the report needs it.

**Status of this playbook:** first draft (December 2026; screebo S0ix fix added 2026-12-20, measured 2026-12-22). Steps 1 to 5 are general and well tested on Intel
laptops. The known-issues list at the end comes mostly from community threads; entries confirmed on a Chromarchy
board say so. Add what you learn.

## Safety first

- **Read-only on the EC.** You may read EC state (`/sys/class/chromeos/cros_ec/version`, files under
  `/sys/kernel/debug/cros_ec/`, read-only `ectool` commands). Never write to the EC, flash EC or AP firmware, or
  change write protection, even if a forum post says an EC update fixes sleep. Tell the owner and link the post.
- **Everything you change must be reversible.** Debugfs writes (such as `ltr_ignore`) last until reboot and are
  fine for experiments. Anything permanent goes in a fix module: a kernel parameter, a modprobe or udev drop-in,
  or a systemd unit, installed by a pacman package.
- **Never force S3.** Don't add `mem_sleep_default=deep` unless `/sys/power/mem_sleep` already lists `deep`.
  On s2idle-only firmware it causes suspend bounces and unreliable wake.
- **Plug in the charger** for long experiments. A machine that crashes during suspend loses unsaved work.

## What "working" means

Suspend works when all of these hold:

1. Closing the lid (and the lock key, if mapped to sleep) puts the machine to sleep within a few seconds. The
   screen and keyboard backlight go off and the fan stops.
2. It stays asleep until you open the lid or press a key. No wake after 10 seconds, no wake when the charger is
   plugged in or out (unless the owner wants that).
3. Opening the lid resumes in a few seconds with display, keyboard, touchpad, Wi-Fi, Bluetooth, audio and
   USB-C working, without reloading anything by hand.
4. On s2idle, the SoC reaches S0ix for **more than 90% of the time asleep**, and the battery loses **well under
   1% per hour** asleep. A healthy Chromebook loses about 3 to 5% overnight.
5. It survives 20 cycles in a row. One good cycle proves little.

A report can say `works_out_of_box` only when all five hold. If 1 to 3 hold but S0ix is low, it is
`broken` with a note, or `fixed_by_hacking` once fixed.

## Start from what the owner sees

The counters only show what happened since boot, and only if the machine actually slept. A machine that never
sleeps looks "not tested" to `chromarchy check`. So ask first. `chromarchy figure-out suspend` asks these and
saves the answers and the facts below in a notes file; if you were started that way, read it instead of asking
again.

| The owner says | Start at |
| --- | --- |
| Closing the lid does nothing; the screen stays on | Ask whether the charger was in: Omarchy ignores the lid on external power by design (`HandleLidSwitchExternalPower=ignore`). If it happens on battery too, step 2 (lid handling and inhibitors), then step 1 with `rtcwake` to see if sleep itself works |
| Suspend from the menu or `systemctl suspend` works, but the lid doesn't | Step 2: lid switch device and logind settings |
| It sleeps, then wakes by itself | Step 3 (wake sources); a wake at a steady ~10 s means step 4 |
| It won't wake, or wakes to a black screen | Step 5, with a short `rtcwake` test and the log from the boot before (`journalctl -b -1`) |
| It wakes, but something is broken afterwards | Step 5 |
| The battery drains while asleep | Step 4 (S0ix) |

Also ask whether it was on battery or plugged in, and whether an external display or USB device was connected.

## Step 1: baseline

```sh
chromarchy check suspend          # before any sleep this boot: shows mode and lid settings
cat /sys/power/mem_sleep          # [s2idle] on every recent Chromebook; deep only on some older boards
cat /sys/class/dmi/id/bios_version
cat /sys/class/chromeos/cros_ec/version 2>/dev/null
uname -r
```

Then do one short, controlled cycle. `rtcwake` puts the machine to sleep and wakes it with the real-time clock,
so you don't have to touch the lid:

```sh
sudo sh -c 'echo 1 > /sys/power/pm_debug_messages'     # more detail in the kernel log, until reboot
before=$(sudo cat /sys/kernel/debug/pmc_core/slp_s0_residency_usec)
sudo rtcwake -m freeze -s 60                          # freeze = s2idle; use mem only if mem_sleep is [deep]
after=$(sudo cat /sys/kernel/debug/pmc_core/slp_s0_residency_usec)
echo "S0ix: $(( (after - before) / 600000 ))% of 60 s"
journalctl -k -b --since '-3 min' | grep -iE 'PM:|s2idle|wake|cros_ec|timeout|error'
chromarchy check suspend
```

Then the real-world test: close the lid for 5 minutes, open it, and check that everything in "what working
means" item 3 still works. Run `chromarchy check suspend` again.

If rtcwake fails with a permission error on `/sys/kernel/debug`, Secure Boot lockdown is on. Ask the owner
whether to boot once without it for debugging; don't change it yourself.

## Step 2: does it enter sleep at all?

If the screen stays on or the machine never sleeps:

- **Something is inhibiting sleep.** `systemd-inhibit --list` shows who. Browsers, media players and stuck
  portals are common. Hypridle and Hyprland's own idle inhibitors also apply.
- **Lid handling.** `busctl get-property org.freedesktop.login1 /org/freedesktop/login1
  org.freedesktop.login1.Manager HandleLidSwitch` (and `HandleLidSwitchExternalPower`, `HandleLidSwitchDocked`).
  Check `/etc/systemd/logind.conf.d/` for drop-ins. `chromarchy check` reports the lid setting.
- **Lid switch device.** `libinput list-devices | grep -A3 -i lid` and `evtest` on that device should show
  `SW_LID` changes. A kernel message like "not compliant to SW_LID" means wake on lid may be unreliable.
- **Suspend fails immediately.** `cat /sys/power/suspend_stats/last_failed_dev` and
  `cat /sys/power/suspend_stats/last_failed_errno`, plus `journalctl -k -b | grep -i 'failed to suspend'`
  name the device that refused. Note the driver it belongs to.

## Step 3: does it wake by itself?

Symptom: sleep, then wake after a few seconds with no input. Find out what woke it:

```sh
cat /sys/power/pm_wakeup_irq 2>/dev/null           # the IRQ that ended the last sleep
grep -H . /sys/power/suspend_stats/last_hw_sleep 2>/dev/null
journalctl -k -b | grep -iE 'wakeup|woken|PM: Triggering'
for w in /sys/class/wakeup/wakeup*; do
  printf '%s %s %s\n' "$(cat $w/event_count)" "$(cat $w/name)" "$(readlink -f $w/device 2>/dev/null)"
done | sort -n | tail
cat /proc/acpi/wakeup
```

Compare the `event_count` list before and after a bad cycle: the source that went up is the suspect. Turn on
`pm_debug_messages` (step 1) first: the kernel then logs `PM: Triggering wakeup from IRQ N`, and
`grep -E '^ *N:' /proc/interrupts` names the device. Messages logged while suspended all get the resume time
stamp, so a wake that looks instant in the log may not be: compare with `cat /sys/power/suspend_stats/last_hw_sleep`
or the EC console's own clock. On Chromebooks the usual suspects are:

- **The touchpad (`elan_i2c`, `cyapa`).** It fires an interrupt while being suspended, so sleep ends about 2
  seconds after the lid closes, then logind suspends again 30 seconds later, over and over. The wake IRQ belongs
  to `ELAN0000:00`, even when nobody touched it. ChromeOS doesn't let the touchpad wake the system; the
  `suspend-touchpad-wake` fix does the same (confirmed on screebo). Test first with
  `echo disabled | sudo tee /sys/bus/i2c/drivers/elan_i2c/*/power/wakeup` (until reboot).

- **The EC (`cros_ec_lpcs`, `GOOG0004`/`GOOG000C`).** The EC sends host events for the lid, the charger, USB-C
  and the keyboard. A stray event wakes the machine. Look for `cros_ec` lines in the log, and read
  `/sys/kernel/debug/cros_ec/console_log` right after a bad wake if it exists.
- **The EC sleep watchdog.** If the SoC never reaches S0ix, the EC assumes the system hung and forces a wake
  after about 10 seconds. A wake at a steady ~10 s means "go to step 4", not "find a wake source".
- **USB and xHCI.** Repeated `xhci_hcd` resets in the log while asleep point at a USB device or the Type-C
  stack.
- **Charger plug events.** Test plugged in and on battery separately.
- **The lid close itself.** On battery, logind suspends the moment the lid closes, while the EC is still sending
  its lid and keyboard events. To tell "closing the lid" from "the lid being closed", plug in the charger (so
  logind ignores the lid), close it, and only then run `sudo rtcwake -m freeze -s 60` from a script that waits
  for `grep -q closed /proc/acpi/button/lid/*/state`. `sleep` in such a script counts only time awake.

Try one change at a time and repeat the cycle. Disabling a wake source by writing its name to
`/proc/acpi/wakeup` toggles it until reboot. Keep `LID0` (or the lid device) enabled.

## Step 4: why doesn't it reach S0ix?

This is the most common Chromebook problem and the hardest. Everything works but the battery drains, or the EC
watchdog wakes the machine. The Intel PMC driver tells you what is blocking:

```sh
sudo cat /sys/kernel/debug/pmc_core/substate_residencies    # time in each S0ix substate
sudo cat /sys/kernel/debug/pmc_core/substate_requirements   # which IP blocks are required and their status
sudo cat /sys/kernel/debug/pmc_core/ltr_show                # latency tolerance each IP block reports
sudo cat /sys/kernel/debug/pmc_core/package_cstate_show
```

Read `substate_requirements` right after resuming from a failed cycle: newer kernels add a column with the live
status, and the rows marked required but not met are the blockers. Map each blocker to a device:

| Blocker name contains | Usually means | Things to try (one at a time) |
| --- | --- | --- |
| `GBE`, `LAN` | Ethernet block | Chromebooks rarely have it; if listed, check the firmware leaves it disabled |
| `XHCI`, `USB`, `TCSS` | USB or Type-C | Unplug everything; check `cros_ec_typec`, Thunderbolt and USB4 runtime PM |
| `SATA`, `NVME`, `PCIE`, `SRC` | Storage or a PCIe device | `cat /sys/block/nvme0n1/device/power/control`; ASPM state in `lspci -vv` |
| `CNVI`, `WIFI` | Intel Wi-Fi or Bluetooth | Suspend with Wi-Fi off; check the iwlwifi version |
| `ISH` | Integrated sensor hub | Check `intel_ish_ipc` |
| `IPU`, `CAM` | Camera | Close any camera app; unload the IPU modules as a test |
| `AUDIO`, `ACE`, `HDA`, `DSP` | Audio DSP | Stop playback; check SOF suspend messages |
| `GT`, `DISPLAY`, `DE` | GPU or display | Check `i915`/`xe` messages (on Meteor Lake, a GSC firmware load failure: see known issues); external monitors off |

To test whether one IP block's latency report is the blocker, write its index from `ltr_show` to
`/sys/kernel/debug/pmc_core/ltr_ignore` and repeat the cycle. This lasts until reboot. It is a diagnosis, not a
fix: if it helps, find why that device misbehaves.

Intel's [S0ixSelftestTool](https://github.com/intel/S0ixSelftestTool) automates much of this and is worth
running once.

**Measure the whole package during sleep.** `turbostat` (Arch package `turbostat`) can wrap the sleep and shows
where the package spent it:

```sh
sudo turbostat --quiet --Summary --show Busy%,Totl%C0,Any%C0,GFX%C0,SAM%mc6,Pkg%pc2,Pkg%pc6,Pk%pc10,SYS%LPI,Die%c6,PkgWatt \
  -- rtcwake -m freeze -s 30
```

If the cores are idle (`Busy%` near 0, `Die%c6` high) but `Totl%C0` stays high and the package never gets past
`Pkg%pc2`, something outside the cores is awake: on Meteor Lake, look at the GPU's media engine (`SAM%mc6`,
or `rc6_residency_ms` under `/sys/class/drm/card*/gt/gt1/` that stops rising). `package_cstate_show` in
`pmc_core` gives the same Pkg%pc numbers since boot without turbostat.

If `substate_requirements` shows nothing in the Status column, the PMC didn't latch anything because the package
never got close to S0ix: look at package C-states first.

Unloading a whole driver (for example `sudo modprobe -r cros_ec_typec`) and repeating the cycle is a quick way to
find a culprit. Don't ship "unload the driver before sleep" as a fix without saying what it breaks: the power
LED, USB-C role switching and the keyboard backlight often depend on the cros_ec modules.

## Step 5: does resume work?

After waking, check each feature. Things that break after resume are separate bugs with their own fixes:

```sh
journalctl -k -b --since '-10 min' | grep -iE 'error|fail|timeout|firmware|reset'
```

- **Wi-Fi gone:** look for `iwlwifi` firmware errors. **Audio gone:** `aplay -l`, SOF messages.
- **Touchpad or keyboard dead:** `cros_ec_keyb`, i2c-hid messages.
- **Black screen with backlight:** GPU driver messages; try with no external display.

## Step 6: soak test

When one cycle looks right, run 20:

```sh
for i in $(seq 20); do sudo rtcwake -m freeze -s 30 || break; sleep 10; done
cat /sys/power/suspend_stats/success /sys/power/suspend_stats/fail
```

Then leave the lid closed overnight on battery, and record the charge before and after
(`cat /sys/class/power_supply/BAT0/capacity`, or `upower -i $(upower -e | grep BAT)`).

## Turning it into a fix

Most suspend fixes are one of: a kernel parameter, a modprobe option, a udev rule that sets a wakeup or runtime PM
flag, or a systemd sleep hook in `/usr/lib/systemd/system-sleep/`. Package it as described in
[docs/fixes.md](../docs/fixes.md), with `"feature": "suspend"` and `"status": "experimental"`, and make its
`check` script test the effect (for example, that a wake source is disabled), not just that a file exists.

## Known issues and leads

Unconfirmed on Chromarchy boards unless a report says otherwise. Add the board and kernel when you confirm one.

- **Alder Lake (brya), including redrix:** owner reports range from "works out of the box, 99.6% S0ix" (the
  Chromarchy redrix report) to immediate wake that stops when `cros_ec_lpcs` is unloaded, and wake after ~10 s
  with zero S0ix residency (EC watchdog). Some owners say newer MrChromebox releases fixed it with no tweaks.
  Sources: [chrultrabook forum: suspend across distros](https://forum.chrultrabook.com/t/chromebook-refuses-to-consistently-suspend-across-different-distros/7564),
  [chrultrabook forum: redrix on Fedora 43](https://forum.chrultrabook.com/t/redrix-hp-elite-dragonfly-chromebook-fedora-43-issues-findings-requests-for-guidance/8606),
  [LKML: cros_ec_lpcs breaking sleep](https://lkml.iu.edu/hypermail/linux/kernel/2603.0/05619.html).
- **Meteor Lake (rex), screebo: fixed by the `gpu-gsc-firmware-mtl` fix (MrChromebox 2609.3, kernel 7.3.6,
  December 2026).** Symptom: no S0ix at all, awake or asleep; the package never gets past PC2, and asleep the
  battery drains about 2.4% an hour. Cause: linux-firmware's GSC firmware for the GPU, `i915/mtl_gsc_1.bin`
  release 102.1.15.1926 (md5 `7efc227e...` uncompressed, the only version upstream has), fails to load at every
  boot (`Request submission for GSC load failed -ETIME`, `Engine reset failed on 5:6 (other0)`, `GPU HANG`). The
  media GT (GT1) then never idles: `drpc` shows `RC0`, `rc6_residency_ms` under `gt/gt1` is frozen, `SAM%mc6` is
  0. ChromeOS's build of the same line, 102.1.15.2024, loads; MrChromebox found this and posted ChromeOS's file
  ([MrChromebox/firmware#1017](https://github.com/MrChromebox/firmware/issues/1017), also seen on karis). With it:
  "Loaded GSC firmware ... r102.1.15.2024", PC10 while awake, and 99% of a 4-minute lid-closed sleep in S0ix.
  Measured again on MrChromebox 2612.0, kernel 7.3.10: a 4.8-hour lid-closed sleep on battery used 1.2% of the
  battery (0.26% an hour, about 0.16 W), with 99.85% of it in S0ix by the LPIT counter.
  The fix installs it under `/usr/lib/firmware/updates/i915/`, which the kernel and mkinitcpio search first;
  i915 loads from the initramfs, so the boot image must be rebuilt (Omarchy's pacman hook does it) and the
  machine rebooted. `chromarchy check` flags the bad file (`gsc-firmware` probe).
  Tried before that, no help: `i915.gsc_firmware_path=` (empty: "disabling GSC CS and media C6", so the media GT
  stays awake anyway); ignoring every LTR with `ltr_ignore`; the `xe` driver (`xe.force_probe=7d45`): its GSC
  upload times out the same way, and Hyprland 0.57 aborts in its renderer. MrChromebox 2609.3 also fixes the EC
  sleep watchdog (wake after ~10 s) and a 65 s resume hang on the RTS522A card reader. Also seen: the touchpad wake
  (step 3). **Check this first on any Meteor Lake board:** `sudo journalctl -k -b | grep -i gsc`.
  On other Meteor Lake laptops the known S0ix blockers are LTR values from some IP blocks, firmware debug settings,
  and Secure Boot lockdown blocking `ltr_ignore`
  ([Meteor Lake power tuning write-up](https://blog.fsck.com/2026/03/30/linux-power-tuning-meteor-lake)).
- **Leftover experiments in the boot image.** On Omarchy with systemd-boot, i915 and its options load from the
  initramfs inside the UKI. A boot image built during an experiment keeps the experiment for the whole boot even
  after the files are gone from `/etc`, so measurements taken in it are wrong. The kernel log shows
  `Setting dangerous option <name> - tainting kernel` for most i915 debug options; `sudo cat
  /sys/module/i915/parameters/<name>` shows the live value. Rebuild with `sudo omarchy-boot-rebuild` and reboot
  before measuring again.
- **The S0ix counters.** `/sys/power/suspend_stats/last_hw_sleep` and `total_hw_sleep` (filled in per suspend
  by `intel_pmc_core` or `amd_pmc`) are in microseconds, and on screebo (kernel 7.3.10) the per-suspend value
  wraps every 2^32 µs, 71.6 minutes: a 4.8-hour sleep in S0ix the whole time read 9.26 s (4 wraps + 9.26 s =
  17189 s). They tell S0ix from no S0ix (0), which is all `chromarchy check` uses them for, but not how much on a
  sleep longer than an hour. For that, take the difference of `low_power_idle_system_residency_us` under
  `/sys/devices/system/cpu/cpuidle/` (LPIT, microseconds) before and after the sleep: it matched to the second.
  It survives reboots, so only differences mean anything, and it stays still when the chip never reaches S0ix
  (screebo with the bad GSC firmware: 152333 s, the same before and after a sleep). Best of all, measure the
  drain: read `charge_now` (or `energy_now`) of `/sys/class/power_supply/BAT0` before and after, unplugged (a
  charge limit can make it discharge on the charger too). None of this needs root.
- **cros_ec `console_log` blocks.** `cat /sys/kernel/debug/cros_ec/console_log` waits for new lines forever; use
  `timeout 3 cat ...` in scripts.
- **Desktop inhibitors:** a browser or portal holding an inhibitor lock stops sleep entirely. Check
  `systemd-inhibit --list` before anything else.
- **Lid close set to suspend-then-hibernate:** on s2idle the delayed wake needs `rtc_cmos.use_acpi_alarm=1`.
  `chromarchy check` warns about this, and Omarchy's `omarchy-hibernation-setup` adds it.

## References

- Kernel docs: [Debugging hibernation and suspend](https://docs.kernel.org/power/basic-pm-debugging.html) and
  [How to get s2ram working](https://docs.kernel.org/power/s2ram.html)
- [Intel S0ixSelftestTool](https://github.com/intel/S0ixSelftestTool)
- [chrultrabook docs](https://docs.chrultrabook.com/) and [forum](https://forum.chrultrabook.com/)
- [MrChromebox known issues](https://docs.mrchromebox.tech/docs/known-issues.html)
- [Arch Wiki: Power management/Suspend and hibernate](https://wiki.archlinux.org/title/Power_management/Suspend_and_hibernate)
