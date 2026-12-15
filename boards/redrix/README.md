# redrix: HP Elite Dragonfly Chromebook

**The first board Chromarchy grew from.** A 2022 flagship business convertible: 12th-gen Intel Core, a 13.5" 3:2
touchscreen, pen, fingerprint reader and a 5 MP camera, for a fraction of its original price used.

![Illustration of redrix](illustration.svg)

*Illustration, not a photo. Owner photos are welcome (CC BY).*

| | |
|---|---|
| Board / family / platform | `REDRIX` / brya / Intel Alder Lake |
| Tested CPU | Core i5-1245U, 16 GB |
| Camera | OV5675 or Hi-556 (varies by unit) |
| UEFI Full ROM | Yes ([MrChromebox](https://docs.mrchromebox.tech/docs/supported-devices.html)) |
| Write protection | CR50, SuzyQ cable |

Today the fixes live in [omarchy-redrix](https://github.com/shimon/omarchy-redrix): audio, webcam and colour tuning,
sustained performance (thermald), browser video acceleration and camera flags, top-row keys, fingerprint
(experimental), charge limit and hybrid sleep. Its
[buying-to-working guide](https://github.com/shimon/omarchy-redrix/blob/main/docs/best-value-omarchy-machine.md)
covers every step from an eBay listing to firmware to Omarchy.

They are being moved into Chromarchy. Until then this board shows **yellow**: everything core works, but only with
manual steps. Once `chromarchy fix` applies the same fixes, it turns green.
