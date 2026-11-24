#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
[[ $# == 0 ]] || { echo 'Usage: ./prepare-system.sh (interactive Omarchy update only)' >&2; exit 2; }
[[ "$(uname -s)" == Linux && -t 0 ]] || { echo 'Run OS preparation from a terminal on Omarchy Linux.' >&2; exit 4; }
[[ -f "${SETUPDOTS_SYSTEM_ROOT:-/}/usr/share/omarchy/default/hypr/bootstrap.lua" ]] || { echo 'Omarchy Quattro is required.' >&2; exit 4; }
[[ "$(id -u)" != 0 ]] || { echo 'Run as the desktop user, not root.' >&2; exit 4; }
exec python3 -B "$root/lib/prepare.py"
