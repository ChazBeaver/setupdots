#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
mkdir -p "$fixture/bin" "$fixture/config"
cp "$root/plan.sh" "$fixture/plan.sh"
cp "$root/config/repositories.tsv" "$fixture/config/repositories.tsv"
cp "$root/config/builds.tsv" "$fixture/config/builds.tsv"
printf '#!/bin/sh\nprintf "Darwin\\n"\n' > "$fixture/bin/uname"
chmod +x "$fixture/bin/uname"
PATH="$fixture/bin:$PATH" bash "$fixture/plan.sh" --non-interactive > "$fixture/out"
grep -Eq '^appdots[[:space:]]+selected full -$' "$fixture/out"
grep -Eq '^wikinotes[[:space:]]+selected full -$' "$fixture/out"
grep -Fxq 'Build: macos-full' "$fixture/out"
grep -Eq '^hyprdots[[:space:]]+platform skip$' "$fixture/out"
if PATH="$fixture/bin:$PATH" bash "$fixture/plan.sh" --non-interactive --select hyprdots > /dev/null 2>&1; then
  printf '%s\n' 'FAIL: macOS accepted a Linux-only selection' >&2; exit 1
fi
sed 's/\(hyprdots[^[:space:]]*[[:space:]][^[:space:]]*[[:space:]]\)linux/\1all/' "$fixture/config/repositories.tsv" > "$fixture/config/altered"
mv "$fixture/config/altered" "$fixture/config/repositories.tsv"
if PATH="$fixture/bin:$PATH" bash "$fixture/plan.sh" --non-interactive > /dev/null 2>&1; then
  printf '%s\n' 'FAIL: Linux-only platform policy can be disabled' >&2; exit 1
fi
cp "$root/config/repositories.tsv" "$fixture/config/repositories.tsv"
printf 'bad\trow\n' >> "$fixture/config/repositories.tsv"
if PATH="$fixture/bin:$PATH" bash "$fixture/plan.sh" --non-interactive > /dev/null 2>&1; then
  printf '%s\n' 'FAIL: malformed manifest accepted' >&2; exit 1
fi
printf '%s\n' 'PASS: macOS selection, Linux-only policy, and malformed manifest rejection'

# Exercise the guided coordinator against local fake owner repositories.
mkdir -p "$fixture/repos/appdots" "$fixture/repos/wikinotes" "$fixture/state"
for name in appdots wikinotes; do
  git -C "$fixture/repos/$name" init -q
  git -C "$fixture/repos/$name" remote add origin "git@github.com:ChazBeaver/$name.git"
done
cat > "$fixture/repos/appdots/install.sh" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --list ]]; then printf 'default\tfull\nprofile\tfull\t\nprofile\tlite\t\ngroup\tdevops\t\n'; exit 0; fi
[[ "${1:-}" != --check ]] || exit 0
printf 'appdots\n' >> "$SD_TEST_LOG"
if [[ "${SD_TEST_DETACHED:-0}" == 1 ]]; then
  [[ ! -t 0 ]] || exit 30
  if (exec 3<>/dev/tty) 2>/dev/null; then exit 31; fi
fi
exit "${SD_TEST_APP_EXIT:-0}"
EOF
cat > "$fixture/repos/appdots/doctor.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat > "$fixture/repos/wikinotes/install.sh" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --list ]]; then printf 'default\tfull\nprofile\tfull\t\nprofile\tlite\t\ngroup\tdevops\t\n'; exit 0; fi
[[ "${1:-}" != --check ]] || exit 0
printf 'wikinotes\n' >> "$SD_TEST_LOG"
printf 'export WIKINOTES_DIR="%s"\nalias wikinotes="cd \\$WIKINOTES_DIR"\nalias w="\\$WIKINOTES_DIR/scripts/wiki.sh"\n' "$PWD" > "$SETUPDOTS_REGISTRY_FILE"
EOF
cp "$fixture/repos/appdots/doctor.sh" "$fixture/repos/wikinotes/doctor.sh"
chmod +x "$fixture/repos/wikinotes/doctor.sh"
chmod +x "$fixture/repos/appdots/install.sh" "$fixture/repos/appdots/doctor.sh" "$fixture/repos/wikinotes/install.sh"
# Guided runs are attended and ask for sudo once; keep the real sudo out of it.
printf '#!/bin/sh\nexit 0\n' > "$fixture/bin/sudo"
chmod +x "$fixture/bin/sudo"
run_guided() {
  PATH="$fixture/bin:$PATH" XDG_STATE_HOME="$fixture/state" SETUPDOTS_REPOSITORY_ROOT="$fixture/repos" \
    SETUPDOTS_REGISTRY_FILE="$fixture/registry" SD_TEST_LOG="$fixture/log" SD_TEST_APP_EXIT="${1:-0}" \
    python3 - "$root/install.sh" <<'PY'
import os, pty, sys
pid, fd = pty.fork()
if pid == 0:
    os.execv('/bin/bash', ['/bin/bash', sys.argv[1], '--guided'])
os.write(fd, b'y\n')
try:
    while os.read(fd, 65536):
        pass
except OSError:
    pass
_, status = os.waitpid(pid, 0)
sys.exit(os.waitstatus_to_exitcode(status))
PY
}
run_guided 0 || { echo 'FAIL: guided fixture failed' >&2; exit 1; }
grep -Fxq appdots "$fixture/log"
grep -Fxq wikinotes "$fixture/log"
PATH="$fixture/bin:$PATH" XDG_STATE_HOME="$fixture/state" SETUPDOTS_REPOSITORY_ROOT="$fixture/repos" \
  SETUPDOTS_REGISTRY_FILE="$fixture/registry" "$root/doctor.sh" >/dev/null
: > "$fixture/log"
if run_guided 1; then echo 'FAIL: failed installer reported success' >&2; exit 1; fi
grep -Fxq wikinotes "$fixture/log" || { echo 'FAIL: independent Wikinotes stage did not run' >&2; exit 1; }
printf '%s\n' 'PASS: guided installation, registration, doctor, and independent failure handling'

printf '#!/bin/sh\nexit 0\n' > "$fixture/bin/sudo"
printf '#!/bin/sh\nexit 0\n' > "$fixture/bin/brew"
printf '#!/bin/sh\nprintf "UserShell: /bin/zsh\\n"\n' > "$fixture/bin/dscl"
chmod +x "$fixture/bin/sudo" "$fixture/bin/brew" "$fixture/bin/dscl"
: > "$fixture/log"
PATH="$fixture/bin:$PATH" XDG_STATE_HOME="$fixture/state" SETUPDOTS_REPOSITORY_ROOT="$fixture/repos" \
  SETUPDOTS_REGISTRY_FILE="$fixture/registry" SD_TEST_LOG="$fixture/log" SD_TEST_DETACHED=1 \
  python3 - "$root/install.sh" <<'PY'
import os, pty, sys
pid, fd = pty.fork()
if pid == 0:
    os.execv('/bin/bash', ['/bin/bash', sys.argv[1], '--non-interactive'])
try:
    while os.read(fd, 65536):
        pass
except OSError:
    pass
_, status = os.waitpid(pid, 0)
sys.exit(os.waitstatus_to_exitcode(status))
PY
grep -Fxq appdots "$fixture/log"
grep -Fxq wikinotes "$fixture/log"
printf '%s\n' 'PASS: macOS non-interactive owner commands have no controlling terminal'

# A completed initial preference must not be reapplied after the user changes it.
theme_home="$fixture/theme-home"
theme_state="$fixture/theme-state"
mkdir -p "$theme_home/.local/state/omarchy/current" "$theme_home/.config/omarchy/themes/purple-jellyfish" \
  "$theme_state" "$fixture/theme-owner/doctor"
printf 'stock\n' > "$theme_home/.local/state/omarchy/current/theme.name"
cat > "$fixture/bin/omarchy" <<'EOF'
#!/usr/bin/env bash
set -e
if [[ "$1 $2" == 'theme set' ]]; then
  printf '%s\n' "$3" > "$SD_THEME_HOME/.local/state/omarchy/current/theme.name"
elif [[ "$1 $2 $3 $4" == 'hyprland toggle window-no-gaps on' ]]; then
  mkdir -p "$SD_THEME_HOME/.local/state/omarchy/toggles/hypr"
  : > "$SD_THEME_HOME/.local/state/omarchy/toggles/hypr/window-no-gaps.lua"
else exit 1; fi
EOF
cat > "$fixture/bin/hyprctl" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == configerrors ]]; then echo ok; else echo '{"int":0}'; fi
EOF
printf '#!/usr/bin/env bash\nexit 0\n' > "$fixture/theme-owner/themes.sh"
cp "$fixture/theme-owner/themes.sh" "$fixture/theme-owner/doctor/themes.sh"
chmod +x "$fixture/bin/omarchy" "$fixture/bin/hyprctl" "$fixture/theme-owner/themes.sh" "$fixture/theme-owner/doctor/themes.sh"
PATH="$fixture/bin:$PATH" SD_THEME_HOME="$theme_home" HYPRLAND_INSTANCE_SIGNATURE=test WAYLAND_DISPLAY=test \
  "$root/scripts/initial-preferences.sh" "$fixture/theme-owner" "$theme_state" "$theme_home"
[[ -f "$theme_state/theme-complete" && -f "$theme_state/gaps-complete" ]]
printf 'user-choice\n' > "$theme_home/.local/state/omarchy/current/theme.name"
PATH="$fixture/bin:$PATH" SD_THEME_HOME="$theme_home" "$root/scripts/initial-preferences.sh" "$fixture/theme-owner" "$theme_state" "$theme_home"
grep -Fxq user-choice "$theme_home/.local/state/omarchy/current/theme.name"
printf '%s\n' 'PASS: initial appearance is verified once and later theme choices survive'

bash "$root/tests/unattended-sudo.sh"
bash "$root/tests/backup.sh"
bash "$root/tests/backup-collect.sh"
bash "$root/tests/backup-prepare.sh"
bash "$root/tests/backup-write-image.sh"

python3 -B "$root/tests/coordinator.py"
