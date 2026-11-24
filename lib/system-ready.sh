#!/usr/bin/env bash
# Read-only OS checkpoint. Explicit roots keep fixtures away from the workstation.
set -euo pipefail
IFS=$'\n\t'
user_root="${SETUPDOTS_USER_ROOT:-$HOME}"
system_root="${SETUPDOTS_SYSTEM_ROOT:-/}"
[[ "$(id -u)" != 0 ]] || { echo 'Run Setupdots as the target user, not root.' >&2; exit 4; }
[[ -f "$system_root/usr/share/omarchy/default/hypr/bootstrap.lua" ]] || { echo 'Omarchy Quattro is required.' >&2; exit 4; }
[[ ! -e "$system_root/var/lib/pacman/db.lck" ]] || { echo 'A package transaction is active; wait for it to finish.' >&2; exit 4; }
[[ ! -e "$user_root/.local/state/omarchy/reboot-required" ]] || { echo 'Reboot before installing repositories.' >&2; exit 3; }
for executable in pacman uname pgrep readlink; do
  command -v "$executable" >/dev/null || { printf 'Missing system check prerequisite: %s\n' "$executable" >&2; exit 4; }
done
seen=false; matched=false
running="$(uname -r)"
for image in "$system_root"/usr/lib/modules/*/vmlinuz; do
  [[ -f "$image" ]] || continue
  pacman -Qo "$image" >/dev/null 2>&1 || continue
  seen=true
  [[ "$(basename "$(dirname "$image")")" != "$running" ]] || matched=true
done
if [[ "$seen" == true && "$matched" == false ]]; then
  echo 'Reboot into the installed kernel before installing repositories.' >&2; exit 3
fi
for pid in $(pgrep -x Hyprland || true); do
  executable="$(readlink "$system_root/proc/$pid/exe" 2>/dev/null || true)"
  if [[ "$executable" == *' (deleted)' ]]; then
    echo 'Restart the desktop session before installing repositories.' >&2; exit 3
  fi
done
status=0
pending="$(pacman -Qu 2>&1)" || status=$?
if [[ -n "$pending" || "$status" -gt 1 ]]; then
  echo 'Package updates remain or the package database could not be checked; complete omarchy update first.' >&2
  exit 4
fi
printf '%s\n' 'No known package/reboot blockers. This check uses cached package databases; it does not prove remote freshness.'
