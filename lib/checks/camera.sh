# shellcheck shell=bash
# Camera: MIPI sensors behind Intel IPU (libcamera + PipeWire) or USB (UVC).

check_camera() {
  local cam
  cam=$(jq -r '.components.camera // ""' <<<"$ID_JSON")
  if [[ -z $cam ]]; then
    res camera device absent "No camera found (no MIPI sensor in ACPI, no USB video device)" \
      "If this model has a camera, report it: the sensor may need adding to Chromarchy."
    return 0
  fi

  if has_tag uvc_camera; then
    res camera uvc ok "USB (UVC) camera: works with standard drivers"
  fi

  if has_tag mipi_camera; then
    local sensor
    sensor=$(tr ',' '\n' <<<"$cam" | grep -v uvc | head -1 | tr -d ' ')
    res camera sensor info "MIPI camera sensor: ${sensor} (needs libcamera)"
    if compgen -G "$R/sys/bus/pci/drivers/intel-ipu6*" >/dev/null || module_loaded intel_ipu6; then
      res camera ipu ok "Intel IPU6 driver loaded"
    else
      res camera ipu unknown "Intel IPU6 driver not loaded (this platform may use a different IPU)" \
        "See journalctl -k -b | grep -i ipu"
    fi
    if have pacman; then
      if pacman -Q pipewire-libcamera >/dev/null 2>&1; then
        res camera libcamera ok "pipewire-libcamera installed"
      else
        res camera libcamera fail "pipewire-libcamera not installed: apps cannot see the camera" \
          "Experimental fix available: camera-libcamera (proven on redrix; see chromarchy plan)."
      fi
    fi
    if [[ -e $R/dev/dma_heap/system ]]; then
      if [[ -r $R/dev/dma_heap/system && -w $R/dev/dma_heap/system ]]; then
        res camera dma-heap ok "/dev/dma_heap/system is accessible (software ISP buffers)"
      else
        res camera dma-heap fail "/dev/dma_heap/system is not accessible to you" \
          "libcamera's software ISP needs it. Fix: camera-libcamera (a udev uaccess rule); log out and in after."
      fi
    fi
    local dir tuning=""
    for dir in /etc/libcamera/ipa/simple /usr/share/libcamera/ipa/simple; do
      [[ -f $R$dir/$sensor.yaml ]] && { tuning=$dir/$sensor.yaml; break; }
    done
    if [[ -n $tuning ]]; then
      res camera tuning ok "Colour tuning file: $tuning"
    else
      res camera tuning warn "No ${sensor}.yaml tuning: libcamera falls back to uncalibrated.yaml (flat, green image)" \
        "Works, but colours are off. A tuning file for this sensor would be a good contribution."
    fi
    # Browsers must use PipeWire for the camera, not the raw IPU nodes.
    local cfg=${XDG_CONFIG_HOME:-$HOME/.config} f label line
    for f in chromium:chromium-flags.conf google-chrome-stable:chrome-flags.conf; do
      have "${f%%:*}" || continue
      label=${f%%:*}; label=${label/google-chrome-stable/Chrome}; label=${label/chromium/Chromium}
      line=$(grep '^--enable-features=' "$cfg/${f#*:}" 2>/dev/null | tail -n1)
      if [[ $line == *WebRtcPipeWireCamera* ]]; then
        res camera browser ok "$label: PipeWire camera enabled"
      else
        res camera browser fail "$label: WebRtcPipeWireCamera not enabled, so the browser gets no picture" \
          "Fix available: browser-video-flags."
      fi
    done
  fi

  # Camera access denied in the portal (an earlier "Deny" click sticks).
  if have busctl; then
    local perms
    perms=$(busctl --user call org.freedesktop.impl.portal.PermissionStore /org/freedesktop/impl/portal/PermissionStore \
      org.freedesktop.impl.portal.PermissionStore Lookup ss devices camera 2>/dev/null)
    if [[ $perms =~ \"([A-Za-z0-9._-]*)\"\ 1\ \"no\" ]]; then
      res camera portal warn "The camera portal denies '${BASH_REMATCH[1]:-host apps}'" \
        "That app cannot use the camera. Re-allow it: busctl --user call org.freedesktop.impl.portal.PermissionStore /org/freedesktop/impl/portal/PermissionStore org.freedesktop.impl.portal.PermissionStore SetPermission sbssas devices true camera '${BASH_REMATCH[1]}' 1 yes"
    fi
  fi
}
