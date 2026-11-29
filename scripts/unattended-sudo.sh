#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# Allow or stop fully unattended installs on this machine.
#
#   sudo ./scripts/unattended-sudo.sh enable [USER]   let USER use sudo without a password
#   sudo ./scripts/unattended-sudo.sh disable         remove that permission again
#   ./scripts/unattended-sudo.sh status               show whether it is in place
#
# An unattended run (./install.sh BUILD --non-interactive, for example over
# SSH) never prompts, so wherever packages are installed sudo must work without
# a password. "enable" grants that with one rule file; it is the only step that
# needs a password, once per machine. The rule gives USER full root access with
# no password, so run "disable" when the unattended installs are finished.
# Machines that already allow password-free sudo (Raspberry Pi OS by default)
# need none of this. Nothing here reads or stores a password.

root="${SETUPDOTS_SYSTEM_ROOT:-}"
rule="$root/etc/sudoers.d/90-setupdots-unattended"

usage() { sed -n '4,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2; }
need_root() { [[ "$(id -u)" == 0 ]] || { printf '%s\n' 'Run this with sudo.' >&2; exit 4; }; }

case "${1:-}" in
  status)
    [[ $# == 1 ]] || { usage; exit 2; }
    if [[ -e "$rule" ]]; then
      printf 'Enabled by %s for:%s\n' "$rule" "$(awk '!/^#/ && NF {printf " %s", $1}' "$rule" 2>/dev/null || printf ' (unreadable without sudo)')"
    else
      printf '%s\n' 'Not enabled by Setupdots.'
    fi
    if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
      printf '%s\n' 'sudo works without a password right now: unattended installs can run.'
    else
      printf '%s\n' 'sudo needs a password right now: an unattended install would stop before installing packages.'
    fi
    ;;
  enable)
    [[ $# == 1 || $# == 2 ]] || { usage; exit 2; }
    need_root
    user="${2:-${SUDO_USER:-}}"
    [[ "$user" =~ ^[a-z_][a-z0-9_-]*$ && "$user" != root ]] || { printf '%s\n' 'Name the user to allow: sudo ./scripts/unattended-sudo.sh enable USER' >&2; exit 2; }
    id "$user" >/dev/null 2>&1 || { printf 'No such user: %s\n' "$user" >&2; exit 2; }
    command -v visudo >/dev/null 2>&1 || { printf '%s\n' 'visudo is required to check the rule before installing it.' >&2; exit 4; }
    [[ -d "$root/etc/sudoers.d" ]] || { printf '%s\n' 'This system has no /etc/sudoers.d directory.' >&2; exit 4; }
    candidate="$(mktemp "$root/etc/sudoers.d/.setupdots.XXXXXX")"
    printf '# Written by setupdots scripts/unattended-sudo.sh. Remove with: sudo ./scripts/unattended-sudo.sh disable\n%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$user" > "$candidate"
    chmod 0440 "$candidate"
    # Never install a rule the system's own checker rejects: a broken sudoers file can lock sudo.
    if ! visudo -cf "$candidate" >/dev/null; then
      rm -f -- "$candidate"
      printf '%s\n' 'The rule did not pass visudo; nothing was changed.' >&2
      exit 1
    fi
    mv -f -- "$candidate" "$rule"
    printf 'Enabled: %s can use sudo without a password.\n' "$user"
    printf '%s\n' 'This is full root access. When the unattended installs are done, run: sudo ./scripts/unattended-sudo.sh disable'
    ;;
  disable)
    [[ $# == 1 ]] || { usage; exit 2; }
    need_root
    if [[ -e "$rule" ]]; then
      rm -f -- "$rule"
      printf '%s\n' 'Disabled: the Setupdots rule was removed. Other sudo rules were not touched.'
    else
      printf '%s\n' 'Nothing to remove: Setupdots has no rule on this machine.'
    fi
    ;;
  *) usage; exit 2 ;;
esac
