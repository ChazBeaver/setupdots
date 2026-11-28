#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# Read-only build preview. No manifest field is interpreted as shell code.
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
manifest="$root/config/repositories.tsv"
mode=''
selection=''

usage() {
  printf '%s\n' 'Usage: ./plan.sh --guided | --non-interactive [--select repo,repo]'
  printf '%s\n' 'Without --select, unattended mode includes required and platform-default repositories.'
}
while (($#)); do
  case "$1" in
    --guided|--non-interactive)
      [[ -z "$mode" ]] || { usage >&2; exit 2; }
      mode="$1" ;;
    --select)
      (($# >= 2)) || { usage >&2; exit 2; }
      [[ -z "$selection" && -n "$2" ]] || { usage >&2; exit 2; }
      selection="$2"; shift ;;
    --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done
[[ -n "$mode" ]] || { usage >&2; exit 2; }
[[ "$mode" != --guided || -z "$selection" ]] || { usage >&2; exit 2; }
case "$(uname -s)" in
  Darwin) os=macos ;;
  Linux)
    [[ -f "${SETUPDOTS_SYSTEM_ROOT:-/}/usr/share/omarchy/default/hypr/bootstrap.lua" ]] || {
      printf '%s\n' 'Setupdots requires Omarchy Quattro on Linux.' >&2; exit 1;
    }
    os=linux ;;
  *) printf '%s\n' 'Unsupported operating system.' >&2; exit 1 ;;
esac
[[ -r "$manifest" ]] || { printf '%s\n' 'Manifest is missing.' >&2; exit 1; }
awk -F '\t' 'NF && $0 !~ /^#/ && (NF != 6 || $0 ~ /\r/ || $0 ~ /\t\t/ || $0 ~ /\t$/) {exit 1}' "$manifest" || {
  printf '%s\n' 'Malformed manifest row.' >&2; exit 1;
}
names='|'
required='|'
defaults='|'
eligible='|'
while IFS=$'\t' read -r name source platform policy install doctor; do
  [[ -z "$name" || "$name" == \#* ]] && continue
  [[ "$name" =~ ^[a-z][a-z0-9-]*$ && "$name" != setupdots && "$names" != *"|$name|"* ]] || { printf 'Invalid repository: %s\n' "$name" >&2; exit 1; }
  [[ "$source" =~ ^git@github\.com:[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.git$ || "$source" =~ ^https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.git$ ]] || { printf 'Invalid source: %s\n' "$name" >&2; exit 1; }
  [[ "$platform" == all || "$platform" == linux ]] && [[ "$policy" == required || "$policy" == default || "$policy" == optional ]] || { printf 'Invalid policy: %s\n' "$name" >&2; exit 1; }
  case "$name" in
    appdots|wikinotes) [[ "$platform" == all && "$policy" == required ]] || { printf 'Required platform policy violated: %s\n' "$name" >&2; exit 1; } ;;
    hyprdots|agentdots|omarchy-theme-vault) [[ "$platform" == linux ]] || { printf 'Linux-only platform policy violated: %s\n' "$name" >&2; exit 1; } ;;
  esac
  for path in "$install" "$doctor"; do
    [[ "$path" == - && "$path" == "$doctor" ]] && continue
    [[ "$path" =~ ^\./[A-Za-z0-9_/-]+\.sh$ && "$path" != *//* && "$path" != *'/../'* ]] || { printf 'Invalid script path: %s\n' "$name" >&2; exit 1; }
  done
  [[ "$install" != - ]] || { printf 'Missing installer: %s\n' "$name" >&2; exit 1; }
  names+="$name|"
  if [[ "$platform" == all || "$os" == linux ]]; then
    eligible+="$name|"
    [[ "$policy" != required ]] || required+="$name|"
    [[ "$policy" != default ]] || defaults+="$name|"
  fi
done < "$manifest"
[[ "$required" == *'|appdots|'* && "$required" == *'|wikinotes|'* ]] || { printf '%s\n' 'Manifest must require Appdots and Wikinotes.' >&2; exit 1; }
[[ "$mode" != --guided || -t 0 ]] || { printf '%s\n' 'Guided mode requires a terminal.' >&2; exit 1; }
selected="$required"
if [[ "$mode" == --non-interactive && -z "$selection" ]]; then
  selected+="${defaults#|}"
elif [[ "$mode" == --non-interactive ]]; then
  [[ "$selection" != ,* && "$selection" != *, && "$selection" != *,,* ]] || { printf '%s\n' 'Invalid selection.' >&2; exit 2; }
  old_ifs="$IFS"; IFS=',' read -r -a choices <<< "$selection"; IFS="$old_ifs"
  for name in "${choices[@]}"; do
    [[ "$eligible" == *"|$name|"* && "$name" =~ ^[a-z][a-z0-9-]*$ ]] || { printf 'Ineligible or unknown repository: %s\n' "$name" >&2; exit 1; }
    [[ "$selected" == *"|$name|"* ]] || selected+="$name|"
  done
elif [[ "$mode" == --guided ]]; then
  while IFS=$'\t' read -r name source platform policy install doctor; do
    [[ "$policy" != required && "$eligible" == *"|$name|"* ]] || continue
    while :; do
      printf 'Install %s? [y/N] ' "$name" >&2
      IFS= read -r answer </dev/tty || { printf '\nSelection cancelled.\n' >&2; exit 1; }
      case "$answer" in y|Y|yes|YES) selected+="$name|"; break;; ''|n|N|no|NO) break;; *) printf '%s\n' 'Enter y or n.' >&2;; esac
    done
  done < "$manifest"
fi
printf 'Platform: %s\n' "$os"
while IFS=$'\t' read -r name source platform policy install doctor; do
  [[ -z "$name" || "$name" == \#* ]] && continue
  if [[ "$eligible" != *"|$name|"* ]]; then status='platform skip'
  elif [[ "$selected" == *"|$name|"* ]]; then status='selected'
  else status='not selected'; fi
  printf '%-22s %s\n' "$name" "$status"
done < "$manifest"
printf '%s\n' 'Preview only: no repositories were cloned or installed.'
