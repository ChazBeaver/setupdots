#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
[[ $# == 2 || $# == 3 ]] || { echo 'Usage: initial-preferences.sh HYPRDOTS STATE [USER_HOME]' >&2; exit 2; }
hyprdots="$1"
state="$2"
user_home="${3:-$HOME}"
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
theme="$(cat "$root/config/initial-theme")"
[[ "$theme" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo 'Invalid initial theme.' >&2; exit 1; }
current_file="$user_home/.local/state/omarchy/current/theme.name"
flag_file="$user_home/.local/state/omarchy/toggles/hypr/window-no-gaps.lua"
[[ ! -e "$state/theme-complete" || ! -e "$state/gaps-complete" ]] || exit 0
[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" && -n "${WAYLAND_DISPLAY:-}" ]] || { echo 'A live Hyprland session is required.' >&2; exit 1; }
if [[ ! -e "$state/theme-complete" ]]; then
  [[ -d "$user_home/.config/omarchy/themes/$theme" ]] || { printf 'Theme is not installed: %s\n' "$theme" >&2; exit 1; }
  [[ -r "$current_file" ]] || { echo 'Cannot determine the current theme.' >&2; exit 1; }
  current="$(cat "$current_file")"
  if [[ -e "$state/theme-pending" ]]; then
    previous="$(cat "$state/theme-pending")"
    [[ "$current" == "$previous" || "$current" == "$theme" ]] || { echo 'Theme selection changed during an interrupted initialization; resolve the conflict manually.' >&2; exit 1; }
  else
    printf '%s\n' "$current" > "$state/theme-pending.tmp"
    mv "$state/theme-pending.tmp" "$state/theme-pending"
  fi
  if [[ "$current" != "$theme" ]]; then
    HYPRDOTS_THEME_AUTOPIN=0 OMARCHY_THEME_WAIT=1 omarchy theme set "$theme"
  fi
  [[ "$(cat "$current_file")" == "$theme" ]] || { echo 'Theme selection changed.' >&2; exit 1; }
  (cd "$hyprdots" && HYPRDOTS_THEME_AUTOPIN=0 OMARCHY_THEME_WAIT=1 ./themes.sh sync)
  (cd "$hyprdots" && ./doctor/themes.sh)
  [[ "$(cat "$current_file")" == "$theme" ]] || { echo 'Theme selection changed during verification.' >&2; exit 1; }
  printf 'verified\n' > "$state/theme-complete.tmp"
  mv "$state/theme-complete.tmp" "$state/theme-complete"
  rm -f "$state/theme-pending"
fi
if [[ ! -e "$state/gaps-complete" ]]; then
  omarchy hyprland toggle window-no-gaps on
  [[ -f "$flag_file" ]] || { echo 'Gapless toggle did not persist.' >&2; exit 1; }
  for option in general:gaps_in general:gaps_out general:border_size; do
    hyprctl -j getoption "$option" | python3 -c 'import json,re,sys; d=json.load(sys.stdin); v=d.get("custom",d.get("int")); sys.exit(0 if v is not None and re.fullmatch(r"\s*0(?:\s+0){0,3}\s*",str(v)) else 1)' || { printf 'Option is not zero: %s\n' "$option" >&2; exit 1; }
  done
  errors="$(hyprctl configerrors)" || exit 1
  [[ -z "$errors" || "$errors" == ok ]] || { printf '%s\n' "$errors" >&2; exit 1; }
  printf 'verified\n' > "$state/gaps-complete.tmp"
  mv "$state/gaps-complete.tmp" "$state/gaps-complete"
fi
