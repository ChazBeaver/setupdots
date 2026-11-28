#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
mode=''; initialize=false; system_ready=false; args=()
while (($#)); do
  case "$1" in
    --initialize) initialize=true ;;
    --system-ready) system_ready=true ;;
    --guided|--non-interactive) mode="$1"; args+=("$1") ;;
    --select) (($# >= 2)) || { echo 'Missing --select value' >&2; exit 2; }; args+=("$1" "$2"); shift ;;
    --help) printf '%s\n' 'Usage: ./install.sh --guided|--non-interactive [--select repo,repo] [--initialize] [--system-ready]' 'Without --select, unattended mode includes required and platform-default repositories.' 'On Linux, complete ./prepare-system.sh in a terminal, reboot if required, then acknowledge preparation with --system-ready.'; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
  shift
done
plan="$("$root/plan.sh" "${args[@]}")" || exit $?
printf '%s\n' "$plan" | sed '/^Preview only:/d'
selected="$(printf '%s\n' "$plan" | awk '$2 == "selected" {print $1}')"
platform="$(printf '%s\n' "$plan" | awk '$1 == "Platform:" {print $2}')"
[[ "$initialize" != true || "$selected" == *hyprdots* ]] || { echo '--initialize requires Hyprdots.' >&2; exit 2; }
command -v python3 >/dev/null || { echo 'Python 3 is required.' >&2; exit 4; }
exec python3 -B "$root/lib/install.py" "$platform" "$initialize" "$system_ready" "$selected"
