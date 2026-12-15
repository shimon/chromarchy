# jinlon: HP Elite c1030 Chromebook / HP Chromebook x360 13c

**Support level: untested (grey).** No Chromarchy reports yet. Everything below comes from public sources:
MrChromebox's firmware data, the chrultrabook (CoolStar) docs, and HP's spec sheets.

![Illustration of jinlon](illustration.svg)

*Illustration, not a photo. Owner photos are welcome (CC BY).*

A premium 2020 business convertible that now sells cheaply used: 10th-gen Intel Core, a 13.5" 3:2 touchscreen, a
fingerprint reader and Wi-Fi 6. It is the "cheap but well-built" anchor of the gallery.

| | |
|---|---|
| Board / family / platform | `JINLON` / hatch / Intel Comet Lake |
| Sold as | HP Elite c1030 Chromebook (Enterprise), HP Chromebook x360 13c-ca0 |
| CPU | Core i3-10110U, i5-10310U, i7-10510U or i7-10610U ([specs](https://laptopmedia.com/laptop-specs/hp-elite-c1030-chromebook-7/specs/)) |
| RAM / storage | 8 or 16 GB DDR4 / 128 or 256 GB SSD |
| Display | 13.5" 3:2 touch; 1920x1280 on the configuration listed above |
| Ports | 2x USB-C (PD, DisplayPort), 1x USB-A, HDMI, microSD, headset jack |
| Weight | about 1.34 kg |
| UEFI Full ROM | Yes ([MrChromebox](https://docs.mrchromebox.tech/docs/supported-devices.html)) |
| Write protection | CR50: SuzyQ cable, or by disconnecting the battery |

## Before you buy

- **Not enterprise-enrolled.** Many c1030s come from corporate fleets. A managed device can't enter developer
  mode, so nothing below works. Ask the seller.
- **Prefer 16 GB.** Omarchy with a browser is comfortable on 16 GB, workable on 8 GB.
- **Charger:** any 45 W or larger USB-C PD charger.

## 1. Firmware

Follow MrChromebox: [developer mode](https://docs.mrchromebox.tech/docs/boot-modes/developer.html), then
[disable write protection](https://docs.mrchromebox.tech/docs/firmware/wp/disabling.html). On this board that is CR50
write protection, which you can turn off either with a SuzyQ cable through closed-case debugging, or by opening the
bottom cover and unplugging the battery so the laptop runs from the charger. Then run the
[Firmware Utility Script](https://docs.mrchromebox.tech/docs/fwscript.html), **back up the stock firmware**, and
install the UEFI Full ROM.

## 2. Omarchy

Boot the Omarchy installer from USB and install as on any laptop.

## 3. Chromarchy: what to expect

Not yet run on this board. From public reports:

| Feature | Expected | Source |
|---|---|---|
| Audio | Needs the Comet Lake SOF fix (UCM profiles); a Chromarchy fix will cover it | [chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio) supports `cml` |
| Fingerprint | Does not work on Linux today | [chrultrabook OS support data](https://github.com/chrultrabook/docs/blob/main/devices/os-support.json) |
| Everything else | Listed as supported on Linux for Comet Lake | same |

The fingerprint reader is ChromeOS's FPMCU, like Redrix's. The `crfpmoc` libfprint work done for Redrix may apply
here; that is worth testing first.

Sibling hatch boards (akemi, dratini, kohaku, nightfury and others) share the platform, so audio and GPU fixes
proven here should carry over.

## Sources

- [MrChromebox supported devices](https://docs.mrchromebox.tech/docs/supported-devices.html)
- [chrultrabook devices.json and os-support.json](https://github.com/chrultrabook/docs/tree/main/devices) (CC0)
- [HP Elite c1030 specs (LaptopMedia)](https://laptopmedia.com/laptop-specs/hp-elite-c1030-chromebook-7/specs/)
