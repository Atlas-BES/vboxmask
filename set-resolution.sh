#!/usr/bin/env bash
# Change only the display resolution of a VirtualBox VM (EFI firmware).
# Does not touch the hardware spoof settings. The VM must be powered off.
#
# Usage:
#   ./set-resolution.sh                 # TUI menu: pick installed VM, then resolution
#   ./set-resolution.sh -r 1280x720     # set a specific resolution
#   ./set-resolution.sh -r host         # use the host display's current resolution
#   ./set-resolution.sh -v "Windows 11" # pick the VM explicitly (skip VM menu)
#   ./set-resolution.sh -m              # force the TUI resolution menu even without a TTY
#   ./set-resolution.sh --help
set -euo pipefail
VM=""
VM_ARG=""
EFI="VBoxInternal/Devices/efi/0/Config"
RESOLUTION=""
FORCE_MENU=0

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Changes the display resolution of a VirtualBox VM.
The VM must be powered off.

Options:
  -v, --vm NAME          Use the VirtualBox VM named NAME (skip the VM menu)
  -r, --resolution R     Set resolution without showing the TUI menu.
                         R is WxH (e.g. 1280x720, 1366x768, 1920x1080) or
                         "host" to use the host display's current resolution.
  -m, --menu             Force the interactive resolution menu
  -h, --help             Show this help

Installed VirtualBox VMs are detected with 'VBoxManage list vms'. On an
interactive terminal a VM selection menu is shown first. With no options and
an interactive terminal, a resolution menu is shown after that.
If nothing is selected, the current resolution is left unchanged.
EOF
}

# Built-in common resolutions (WxH + description) - same list as spoof.sh
RES_OPTIONS=(
  "1280x720   720p 16:9"
  "1366x768   768p 16:9 laptop"
  "1600x900   900p 16:9 laptop"
  "1920x1080  1080p 16:9"
  "1360x768   16:9 (older TV/laptop)"
  "2560x1440  1440p 16:9"
  "3840x2160  4K UHD 16:9"
  "1280x800   16:10 laptop"
  "1440x900   16:10 laptop"
  "1680x1050  16:10 laptop"
  "1920x1200  16:10 laptop"
  "1024x768   4:3"
  "1280x1024  5:4"
  "1600x1200  4:3"
)

valid_res() { [[ "$1" =~ ^[0-9]+x[0-9]+$ ]]; }

# Returns the host display's current resolution as WxH, or nothing on failure.
detect_host_resolution() {
  local res="" w h
  # KDE Plasma (Wayland or X11)
  if command -v kscreen-doctor >/dev/null 2>&1; then
    res=$(kscreen-doctor -o 2>/dev/null | sed -e 's/\x1b\[[0-9;]*m//g' | awk '
      /^Output:/ { Seen = 0 }
      /enabled/ { Seen = 1 }
      /Geometry:/ && Seen {
        for (i = 1; i <= NF; i++)
          if ($i ~ /^[0-9]+x[0-9]+$/) { print $i; exit }
      }')
  fi
  # X11
  if [ -z "$res" ] && command -v xrandr >/dev/null 2>&1; then
    res=$(xrandr --current 2>/dev/null | awk '/\*/ { print $1; exit }')
  fi
  # Sway / wlroots
  if [ -z "$res" ] && command -v swaymsg >/dev/null 2>&1; then
    local out
    out=$(swaymsg -t get_outputs -r 2>/dev/null | tr -d '\n')
    w=$(printf '%s' "$out" | grep -oE '"current_mode"[^}]*' | grep -oE '"width"[[:space:]]*:[[:space:]]*[0-9]+' | head -1 | grep -oE '[0-9]+$')
    h=$(printf '%s' "$out" | grep -oE '"current_mode"[^}]*' | grep -oE '"height"[[:space:]]*:[[:space:]]*[0-9]+' | head -1 | grep -oE '[0-9]+$')
    [ -n "$w" ] && [ -n "$h" ] && res="${w}x${h}"
  fi
  if [ -z "$res" ] && command -v wlr-randr >/dev/null 2>&1; then
    res=$(wlr-randr 2>/dev/null | awk '/current/ { print $1; exit }')
  fi
  # Fallback: DRM preferred mode of connected outputs
  if [ -z "$res" ]; then
    local f
    for f in /sys/class/drm/card*-*/modes; do
      [ -f "$f" ] || continue
      [ -s "$f" ] || continue
      res=$(head -1 "$f")
      [ -n "$res" ] && break
    done
  fi
  valid_res "$res" 2>/dev/null && printf '%s\n' "$res"
}

vm_state() {
  VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null \
    | sed -n 's/^VMState="\(.*\)"$/\1/p' || true
}

detect_vms() {
  VBoxManage list vms 2>/dev/null | sed -n 's/^"\(.*\)" {[0-9a-fA-F-]*}$/\1/p'
}

choose_vm() {
  local -a vms=()
  local i choice st
  mapfile -t vms < <(detect_vms)
  if [ "${#vms[@]}" -eq 0 ]; then
    echo "error: no VirtualBox VMs registered" >&2
    exit 1
  fi
  while true; do
    echo
    echo "Select VirtualBox VM:"
    for i in "${!vms[@]}"; do
      st=$(VBoxManage showvminfo "${vms[$i]}" --machinereadable 2>/dev/null | sed -n 's/^VMState="\(.*\)"$/\1/p' || true)
      printf '  %2d) %s (%s)\n' "$((i + 1))" "${vms[$i]}" "${st:-unknown}"
    done
    echo "   0) Quit"
    if ! read -r -p "Choice: " choice; then echo; exit 0; fi
    case "$choice" in
      0) echo "Aborted."; exit 0 ;;
      ''|*[!0-9]*) echo "Invalid choice."; continue ;;
    esac
    if [ "$choice" -ge 1 ] && [ "$choice" -le "${#vms[@]}" ]; then
      VM="${vms[$((choice - 1))]}"
      return 0
    fi
    echo "Invalid choice."
  done
}

current_resolution() {
  VBoxManage getextradata "$VM" "$EFI/GraphicsResolution" 2>/dev/null \
    | sed -n 's/^Value: //p' || true
}

choose_resolution() {
  local i choice custom total host_res host_label current
  total=${#RES_OPTIONS[@]}
  current=$(current_resolution)
  host_res=$(detect_host_resolution || true)
  host_label="Host resolution"
  [ -n "$host_res" ] && host_label="Host resolution ($host_res)"
  while true; do
    echo
    echo "Select display resolution (current: ${current:-unknown}):"
    for i in "${!RES_OPTIONS[@]}"; do
      printf '  %2d) %s\n' "$((i + 1))" "${RES_OPTIONS[$i]}"
    done
    printf '  %2d) %s\n' "$((total + 1))" "$host_label"
    printf '  %2d) Custom resolution\n' "$((total + 2))"
    printf '  %2d) Keep current (%s)\n' "$((total + 3))" "${current:-unknown}"
    echo "   0) Quit"
    if ! read -r -p "Choice: " choice; then echo; return 0; fi
    case "$choice" in
      0) echo "Aborted."; exit 0 ;;
      ''|*[!0-9]*) echo "Invalid choice."; continue ;;
    esac
    if [ "$choice" -ge 1 ] && [ "$choice" -le "$total" ]; then
      RESOLUTION="${RES_OPTIONS[$((choice - 1))]%% *}"
      return 0
    elif [ "$choice" -eq "$((total + 1))" ]; then
      if [ -z "$host_res" ]; then
        echo "Could not detect host resolution."
        continue
      fi
      RESOLUTION="$host_res"
      return 0
    elif [ "$choice" -eq "$((total + 2))" ]; then
      if ! read -r -p "Enter resolution WxH (e.g. 1440x900): " custom; then echo; return 0; fi
      if valid_res "$custom"; then
        RESOLUTION="$custom"
        return 0
      fi
      echo "Invalid format; expected WIDTHxHEIGHT (e.g. 1280x720)."
    elif [ "$choice" -eq "$((total + 3))" ]; then
      return 0
    else
      echo "Invalid choice."
    fi
  done
}

while [ $# -gt 0 ]; do
  case "$1" in
    -v|--vm)
      [ $# -ge 2 ] || { echo "error: $1 requires a VM name" >&2; exit 2; }
      VM_ARG="$2"; shift 2 ;;
    --vm=*) VM_ARG="${1#*=}"; shift ;;
    -r|--resolution)
      [ $# -ge 2 ] || { echo "error: $1 requires WxH or 'host'" >&2; exit 2; }
      RESOLUTION="$2"; shift 2 ;;
    --resolution=*)
      RESOLUTION="${1#*=}"; shift ;;
    -m|--menu) FORCE_MENU=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

# --- Select the VirtualBox VM ---
if [ -n "$VM_ARG" ]; then
  VM="$VM_ARG"
  if ! VBoxManage showvminfo "$VM" >/dev/null 2>&1; then
    echo "error: VirtualBox VM not found: $VM" >&2
    exit 2
  fi
else
  mapfile -t ALL_VMS < <(detect_vms)
  if [ "${#ALL_VMS[@]}" -eq 0 ]; then
    echo "error: no VirtualBox VMs registered" >&2
    exit 1
  fi
  if [ -t 0 ]; then
    choose_vm
  elif [ "${#ALL_VMS[@]}" -eq 1 ]; then
    VM="${ALL_VMS[0]}"
  else
    echo "error: multiple VirtualBox VMs found; select one with -v NAME" >&2
    printf '  %s\n' "${ALL_VMS[@]}" >&2
    exit 2
  fi
fi
echo "Using VM: $VM"

state=$(vm_state)
if [ "$state" != "poweroff" ]; then
  echo "error: VM '$VM' must be powered off (current state: ${state:-unknown})" >&2
  exit 1
fi

if [ "${RESOLUTION,,}" = "host" ]; then
  RESOLUTION=$(detect_host_resolution) || true
  if [ -z "$RESOLUTION" ]; then
    echo "error: could not detect host resolution" >&2
    exit 2
  fi
  echo "Host resolution: $RESOLUTION"
elif [ -z "$RESOLUTION" ]; then
  if [ "$FORCE_MENU" -eq 1 ] || [ -t 0 ]; then
    choose_resolution
  else
    echo "Current resolution: $(current_resolution)"
    exit 0
  fi
fi

if [ -z "$RESOLUTION" ]; then
  echo "Keeping current resolution: $(current_resolution)"
  exit 0
fi

valid_res "$RESOLUTION" || { echo "error: invalid resolution '$RESOLUTION' (expected WxH, e.g. 1280x720, or 'host')" >&2; exit 2; }
rw=$((10#${RESOLUTION%x*})); rh=$((10#${RESOLUTION#*x}))
if (( rw <= 0 || rh <= 0 || rw * rh * 4 > 128 * 1024 * 1024 )); then
  echo "error: resolution $RESOLUTION does not fit in 128 MB VRAM" >&2
  exit 2
fi

# Register the mode in the firmware's VBE custom mode list so resolutions not in the
# built-in GOP table (e.g. 1366x768, 1360x768) work instead of falling back to 1024x768.
VBoxManage setextradata "$VM" "CustomVideoMode1" "${RESOLUTION}x32"
for i in $(seq 2 16); do VBoxManage setextradata "$VM" "CustomVideoMode$i"; done
VBoxManage setextradata "$VM" "$EFI/GraphicsResolution" "$RESOLUTION"

echo "Resolution set to $RESOLUTION. Start '$VM' to apply."
