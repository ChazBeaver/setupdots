#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$root/lib/common.sh"
action="${1:-}"; shift
case "$action" in
  validate)
    sd_checkout "$1" "$2"
    sd_script "$1" "$3"
    [[ "$4" == - ]] || sd_script "$1" "$4"
    ;;
  registration) sd_registration "$1" "$2" "$3" ;;
  register) sd_register_setupdots "$root" "$1" ;;
  *) printf 'Unknown coordinator stage: %s\n' "$action" >&2; exit 2 ;;
esac
