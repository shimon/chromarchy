# Third-party components

Chromarchy is MIT-licensed (see `LICENSE`). Apart from the libfprint patch below, no third-party files are stored in
this repository: `packages/chromebook-audio` fetches them at build time, pinned to the commits below, and installs
their licences under `/usr/share/licenses/<package>/`.

| Project | Commit | Licence | Used for |
|---|---|---|---|
| [WeirdTreeThing/alsa-ucm-conf-cros](https://github.com/WeirdTreeThing/alsa-ucm-conf-cros) | `109a49349d5a9cd1a3a3e42c88da67453bc35ce9` | BSD-3-Clause | ChromeOS-derived ALSA UCM profiles (`ucm2/`), in `chromebook-audio-ucm` |
| [WeirdTreeThing/chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio) | `84b700e271145df82ae71d0497af11705a2bb166` | BSD-3-Clause | `conf/common/51-*.conf` (WirePlumber), `conf/sof/adl-sof.conf` and `conf/sof/snd-sof.conf` (modprobe), and the downstream SOF topologies `blobs/adl/sof-adl-rt1019-rt5682.tplg`, `blobs/mtl/sof-mtl-rt5650.tplg`, `blobs/mtl/sof-mtl-rt1019-rt5682.tplg` (installed under `/usr/lib/firmware/updates/`) |

The MAX98357A speaker guard (`packages/chromebook-speaker-guard`) carries the one-line rule from
chromebook-linux-audio's `conf/avs/avs-max98357a.conf`. `packages/chromebook-audio/sof-rt5682-dmic-switch.patch`
is Chromarchy's own change to alsa-ucm-conf-cros's `sof-rt5682` profile (it turns on the Meteor Lake
`Dmic0 Capture Switch` when the internal mics are used); the patched file stays under BSD-3-Clause. The platform detection table and ACPI codec IDs in
`lib/identify.sh` follow chromebook-linux-audio's `setup-audio`.

All of this audio work is WeirdTreeThing's. His tools do not support Omarchy, so please report Omarchy audio problems
to [Chromarchy](https://github.com/shimon/chromarchy/issues), never to his repositories.

`packages/chromebook-gsc-firmware-mtl` fetches Intel's GSC firmware for the Meteor Lake GPU at build time, as
ChromeOS ships it (`mtl_gsc_1.bin`, release 102.1.15.2024), from the file MrChromebox attached to
[MrChromebox/firmware#1017](https://github.com/MrChromebox/firmware/issues/1017), pinned by SHA-256. It is Intel's,
redistributable in binary form under `LICENSE.i915`, which the package fetches from
[linux-firmware](https://gitlab.com/kernel-firmware/linux-firmware) at commit
`e0ee2f91c92b78e6537cb28fc20f42f827cd133e` and installs under `/usr/share/licenses/chromebook-gsc-firmware-mtl/`.

The camera udev rule in `packages/chromebook-camera` mirrors one shipped by [Omarchy](https://github.com/omacom/omarchy)
(MIT). The OV5675 tuning file's structure follows libcamera's `uncalibrated.yaml` (CC0-1.0).

`packages/libfprint-crfpmoc/crfpmoc-v1.94.100.patch` is a patch to
[libfprint](https://gitlab.freedesktop.org/libfprint/libfprint) (LGPL-2.1-or-later) and is distributed under that
licence, not MIT. It contains the commits of libfprint
[MR !512](https://gitlab.freedesktop.org/libfprint/libfprint/-/merge_requests/512) (authors include Abhinav Baid and
Marco Trevisan) rebased onto v1.94.100 (`80a4b5ec612892c5c056c48dddaa561452cf37ec`), plus three fixes first made in
[omarchy-redrix](https://github.com/shimon/omarchy-redrix), also LGPL-2.1-or-later.

The packages and fixes from omarchy-redrix (now chromebook-thermald-guard, chromebook-camera, the charge limit, hybrid sleep, the browser
flags and top-row bindings) come from that project, which is also MIT-licensed.
