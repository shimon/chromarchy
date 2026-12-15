# drawcia: HP Chromebook x360 11 G4 EE

**Support level: untested (grey).** No Chromarchy reports yet. Everything below comes from public sources:
MrChromebox's firmware data, the chrultrabook (CoolStar) docs, and HP's spec sheets.

![Illustration of drawcia](illustration.svg)

*Illustration, not a photo. Owner photos are welcome (CC BY).*

A rugged 11.6" school convertible: the "new lease on life" end of the gallery. Schools retire these in bulk, so they
are among the cheapest x86 Chromebooks with current firmware support. Expect a small, slow, sturdy machine for
writing, terminals and light browsing, not a daily workstation.

| | |
|---|---|
| Board / family / platform | `DRAWCIA` / dedede / Intel Jasper Lake |
| Sold as | HP Chromebook x360 11 G4 EE, HP Fortis x360 11 G3 J Chromebook |
| CPU | Intel Celeron N4500, 2 cores ([HP specs](https://www.hp.com/ie-en/products/laptops/product-details/product-specifications/2100794908)); other configurations exist |
| RAM / storage | 4 GB LPDDR4x, soldered / 32 GB eMMC on that configuration |
| Display | 11.6" 1366x768 touch, 220 nits |
| Cameras | 720p front; 8 MP rear (world-facing) on some configurations |
| Ports | 2x USB-C (PD, DisplayPort), 2x USB-A, microSD, headset jack |
| Wi-Fi | Intel AX201 (Wi-Fi 6), Bluetooth 5.2 |
| UEFI Full ROM | Yes ([MrChromebox](https://docs.mrchromebox.tech/docs/supported-devices.html)) |
| Write protection | CR50 (SuzyQ), or a jumper on the board ([photo](https://docs.chrultrabook.com/images/wp/Drawcia_wp.jpg)) |

## Before you buy

- **Not enterprise- or school-enrolled.** Ex-school units are often still managed, which blocks developer mode.
- **RAM is the real limit.** 4 GB is soldered and cannot be upgraded. Omarchy runs, but a modern browser will
  swap. Look for 8 GB units if you can find them.
- **32 GB eMMC is tight** for Omarchy plus updates. Keep an eye on free space.

## 1. Firmware

Follow MrChromebox: [developer mode](https://docs.mrchromebox.tech/docs/boot-modes/developer.html), then
[disable write protection](https://docs.mrchromebox.tech/docs/firmware/wp/disabling.html), either with a SuzyQ
cable or by removing the write-protect jumper shown in the chrultrabook photo above. Then run the
[Firmware Utility Script](https://docs.mrchromebox.tech/docs/fwscript.html), **back up the stock firmware**, and
install the UEFI Full ROM.

## 2. Omarchy

Boot the Omarchy installer from USB and install as on any laptop.

## 3. Chromarchy: what to expect

Not yet run on this board. From public reports:

| Feature | Expected | Source |
|---|---|---|
| Audio | Needs the Jasper Lake SOF fix (UCM profiles); a Chromarchy fix will cover it | [chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio) supports `jsl` |
| Cameras | Untested on Linux | [chrultrabook OS support data](https://github.com/chrultrabook/docs/blob/main/devices/os-support.json) |
| Everything else | Listed as supported on Linux for Jasper Lake | same |

dedede is the largest Chromebook family MrChromebox supports (46 boards, including boten, galith, kracko, magpie and
storo), so a Jasper Lake fix proven here reaches many cheap models.

## Sources

- [MrChromebox supported devices](https://docs.mrchromebox.tech/docs/supported-devices.html)
- [chrultrabook devices.json and os-support.json](https://github.com/chrultrabook/docs/tree/main/devices) (CC0)
- [HP Chromebook x360 11 G4 EE specs (HP)](https://www.hp.com/ie-en/products/laptops/product-details/product-specifications/2100794908)
