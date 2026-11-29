#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# scripts/unattended-sudo.sh against a fixture system root with stubbed id,
# visudo, and sudo. The real /etc/sudoers.d is never read or written.
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
mkdir -p "$fixture/bin" "$fixture/system/etc/sudoers.d"
export SETUPDOTS_SYSTEM_ROOT="$fixture/system" FIXTURE_UID=0
rule="$fixture/system/etc/sudoers.d/90-setupdots-unattended"
printf '%s\n' '#!/usr/bin/env bash' '[[ "${1:-}" != -u ]] || { printf "%s\n" "$FIXTURE_UID"; exit; }' \
  '[[ "$1" == fixture-user || "$1" == other-user ]]' > "$fixture/bin/id"
printf '%s\n' '#!/usr/bin/env bash' '[[ "$1" == -cf && -r "$2" ]] || exit 2' 'exit "${VISUDO_EXIT:-0}"' > "$fixture/bin/visudo"
printf '%s\n' '#!/usr/bin/env bash' 'exit "${SUDO_EXIT:-1}"' > "$fixture/bin/sudo"
chmod +x "$fixture/bin/"*
export PATH="$fixture/bin:$PATH"
run() {
  local expected="$1" status=0; shift
  bash "$repo/scripts/unattended-sudo.sh" "$@" > "$fixture/output" 2>&1 || status=$?
  [[ "$status" == "$expected" ]] || { cat "$fixture/output" >&2; fail "exit $status, expected $expected: $*"; }
}

run 0 status
grep -q 'Not enabled by Setupdots' "$fixture/output" && grep -q 'needs a password' "$fixture/output" || fail 'status did not report the starting state'
# Only root may change the rule, and nothing is written otherwise.
FIXTURE_UID=1000 run 4 enable fixture-user
FIXTURE_UID=1000 run 4 disable
[[ ! -e "$rule" ]] || fail 'a non-root call wrote the rule'
# The user must be named (or come from sudo), must exist, and cannot be root.
run 2 enable
run 2 enable root
run 2 enable 'bad name'
run 2 enable 'x;y'
run 2 enable missing-user
run 2
run 2 enable fixture-user extra
[[ -z "$(find "$fixture/system/etc/sudoers.d" -mindepth 1)" ]] || fail 'a rejected request left a file behind'
# A rule the system checker rejects is never installed.
VISUDO_EXIT=1 run 1 enable fixture-user
[[ -z "$(find "$fixture/system/etc/sudoers.d" -mindepth 1)" ]] || fail 'a rule that failed visudo was left in place'
# Enable writes exactly one read-only rule for that user.
run 0 enable fixture-user
[[ "$(grep -v '^#' "$rule")" == 'fixture-user ALL=(ALL:ALL) NOPASSWD: ALL' ]] || fail 'unexpected rule content'
[[ "$(stat -c %a "$rule" 2>/dev/null || stat -f %Lp "$rule")" == 440 ]] || fail 'rule file is not mode 0440'
[[ "$(find "$fixture/system/etc/sudoers.d" -mindepth 1 | wc -l | tr -d ' ')" == 1 ]] || fail 'enable left a temporary file'
SUDO_USER=other-user run 0 enable
grep -q '^other-user ' "$rule" || fail 'the invoking sudo user was not used'
SUDO_EXIT=0 run 0 status
grep -q 'other-user' "$fixture/output" && grep -q 'works without a password' "$fixture/output" || fail 'status did not report the enabled state'
# Disable removes only its own rule.
: > "$fixture/system/etc/sudoers.d/10-someone-else"
run 0 disable
[[ ! -e "$rule" && -e "$fixture/system/etc/sudoers.d/10-someone-else" ]] || fail 'disable removed the wrong file'
run 0 disable
grep -q 'Nothing to remove' "$fixture/output" || fail 'a second disable did not say there was nothing to remove'
printf '%s\n' 'PASS: unattended sudo status, enable, disable, validation, and rejected requests'
