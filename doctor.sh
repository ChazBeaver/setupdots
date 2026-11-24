#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
source "$root/lib/common.sh"
state="${XDG_STATE_HOME:-$HOME/.local/state}/setupdots"
repos="${SETUPDOTS_REPOSITORY_ROOT:-$HOME/Projects/home}"
registry="${SETUPDOTS_REGISTRY_FILE:-$HOME/.dotfiles-env.sh}"
[[ $# == 0 ]] || { echo 'Usage: ./doctor.sh' >&2; exit 2; }
[[ -r "$state/last-selection" ]] || { echo 'No prior selection; run ./install.sh first.' >&2; exit 1; }
selection=''
while IFS= read -r name; do
  [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]] || { echo 'Invalid saved selection.' >&2; exit 1; }
  if [[ -n "$selection" ]]; then selection+=","; fi
  selection+="$name"
done < "$state/last-selection"
[[ -n "$selection" ]] || { echo 'Empty saved selection.' >&2; exit 1; }
plan="$("$root/plan.sh" --non-interactive --select "$selection")" || exit $?
selected="|$(printf '%s\n' "$plan" | awk '$2 == "selected" {printf "%s|", $1}')"
export DOTFILES_REGISTRY_FILE="$registry"
failed=0
while IFS=$'\t' read -r name source platform policy install doctor; do
  [[ "$selected" == *"|$name|"* ]] || continue
  dir="$repos/$name"
  if ! sd_checkout "$dir" "$source"; then
    printf 'Checkout check failed: %s\n' "$name" >&2; failed=1; continue
  fi
  if [[ "$doctor" == - ]]; then
    if sd_registration "$name" "$dir" "$registry"; then
      printf '%s: registration verified; no standalone doctor\n' "$name"
    else
      printf 'Registration failed: %s\n' "$name" >&2; failed=1
    fi
  elif ! sd_script "$dir" "$doctor" || ! (cd "$dir" && "$doctor" </dev/null); then
    printf 'Doctor failed: %s\n' "$name" >&2; failed=1
  fi
done < "$root/config/repositories.tsv"
if ! sd_registration setupdots "$root" "$registry"; then
  echo 'Setupdots registration is missing; rerun ./install.sh.' >&2; failed=1
fi
if [[ -e "$state/initial-preferences-requested" ]] &&
   [[ ! -e "$state/theme-complete" || ! -e "$state/gaps-complete" ]]; then
  echo 'Initial preferences are incomplete; rerun ./install.sh --guided --initialize with Hyprdots selected.' >&2
  failed=1
fi
if (( failed )); then echo 'Setupdots checks failed.' >&2; exit 1; fi
echo 'Selected component checks passed.'
