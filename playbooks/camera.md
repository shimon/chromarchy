# Playbook: camera

How to debug the built-in webcam on a Chromebook running Omarchy on MrChromebox UEFI firmware. Written for owners
and their coding agents. Work through the steps in order and write down what you find: the report needs it.

**Status of this playbook:** first draft (December 2026), from redrix (Alder Lake, OV5675) and screebo (Meteor
Lake, OVTI08F4/ov08x40). Add what you learn.

## Safety first

- **Never restart WirePlumber casually on a Meteor Lake board.** On screebo a `systemctl --user restart wireplumber`
  once crashed the SOF audio driver (NULL dereference in `mtl_ipc_send_msg`, in the audio DSP's interrupt thread).
  Internal audio stayed dead and the next WirePlumber hung in the kernel until a reboot. To make WirePlumber
  re-read its config, ask the owner to log out and back in, or reboot. If you must restart it, check
  `journalctl -k -b | grep -i sof` afterwards.
- Everything permanent goes in a pacman package. Per-user test overrides under `~/.config/wireplumber/` are fine
  for a quick experiment; delete them afterwards and say so in the journal.

## What "working" means

1. `wpctl status` lists the camera under Video as a `[libcamera]` device (MIPI sensors) or a `[v4l2]` UVC device,
   and nothing else that claims to be the webcam.
2. A frame grab shows a real, upright picture with plausible colours:
   `gst-launch-1.0 -q pipewiresrc target-object=<node.name> num-buffers=60 ! videoconvert ! pngenc ! multifilesink location=frame-%02d.png`
   (take the node name from `pw-cli info <id>`; look at the last frame, as exposure settles over the first ones).
3. The browser (Chrome or Chromium with WebRtcPipeWireCamera, see the browser-video-flags fix) and a native
   app both show it, and it still works after suspend and resume.

## How the camera stack fits together (MIPI sensors)

Sensor (I2C, kernel driver such as `ov5675` or `ov08x40`) -> Intel IPU6 ISYS (`intel_ipu6_isys`, raw Bayer on
`/dev/video*`) -> libcamera's simple pipeline with its software ISP (needs `/dev/dma_heap/system`, colour tuning
from `/usr/share/libcamera/ipa/simple/<driver name>.yaml`) -> PipeWire via WirePlumber's libcamera monitor ->
apps through the camera portal. The raw IPU `/dev/video*` nodes are useless to apps.

## Steps

1. **Run `chromarchy check`** and read the Camera section. Apply what `chromarchy plan` offers (camera-libcamera,
   browser-video-flags, camera-ipu7-stack-guard) before working by hand.
2. **Kernel side.** `media-ctl -p -d /dev/media0`: the sensor entity (for example `ov08x40 4-0036`) must exist and be
   linked `[ENABLED]` to an `Intel IPU6 CSI2 N` pad. No sensor entity: the sensor driver did not load or bind
   (`lsmod`, `ls /sys/bus/i2c/devices/`, look for a modprobe blacklist under `/usr/lib/modprobe.d/`).
3. **What PipeWire offers.** `wpctl status`, Video section. If there is no `[libcamera]` device, look for something
   turning the libcamera monitor off: `grep -r monitor.libcamera /usr/share/wireplumber /etc/wireplumber ~/.config/wireplumber`.
   A file overrides one of the same name in a lower-priority directory (user config, then /etc, then /usr/share).
4. **Look for a second camera stack.** `pacman -Qs 'ipu7|icamera|relayd|v4l2loopback'`,
   `systemctl list-units --all | grep -iE 'relay|camera'`. A v4l2loopback device ("Hardware ISP Camera",
   `/dev/video50`) fed by `v4l2-relayd` belongs to Intel's camera HAL and works only on the IPU it was built for.
5. **Grab a frame** (see above). Dark or noisy in a dim room is normal for these small sensors; green and flat
   means libcamera found no tuning for the sensor's driver name.

## Known issues

- **Omarchy's IPU7 camera stack on IPU6 Chromebooks (confirmed on screebo).** Omarchy installs `intel-ipu7-camera`
  (with `linux-omarchy-ipu7`, `v4l2loopback`, `v4l2-relayd`) on any machine with an `OVTI08F4` sensor
  (`/usr/share/omarchy/install/hardware/intel/ipu7-camera.sh`), without checking for an IPU7. On a Meteor Lake
  Chromebook it turns WirePlumber's libcamera monitor off (`disable-libcamera.conf`), blacklists `ov08x40` (loaded
  later by `camera-init.service`) and runs `v4l2-relayd@ipu7`, whose "Hardware ISP Camera" never streams. Apps see a
  camera that gives no picture. Fix: `camera-ipu7-stack-guard` (overrides those files by name, skips the relay on
  IPU6). This is worth reporting to Omarchy too, with the owner's go-ahead: the installer should check for an IPU7.
- **The sensor's part name and its driver name differ.** ACPI `OVTI08F4` is driven by `ov08x40`, and libcamera looks
  up tuning by the driver name: `ov08x40.yaml`, which libcamera 0.7 ships. Chromarchy's check reads the name from
  the sensor's v4l-subdev.
- **OV5675 (redrix)** has no upstream tuning; chromebook-camera ships one.
- **"Camera is loading" for half a minute after resume can be audio (screebo).** After a suspend, Meet waited about
  37 s before opening the camera. The camera itself opened at once; the wait was the internal speaker sink failing to
  start (`spa.alsa: set_hw_params: Connection timed out`, then `Invalid argument`, in `journalctl --user`). Read the
  user journal before blaming the camera: libcamera logs `configuring streams` the moment an app really opens it.
- **The camera survives suspend.** On screebo an app that reopens the camera after resume gets a picture at once; a
  stream left running needs no special handling (Meet closes its own stream before sleep).
