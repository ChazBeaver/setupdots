#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# backup.sh collect against a fixture home. The real home, browser profile,
# SSH folder, and ~/Backups are never read or written.
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
home="$fixture/home"; backups="$fixture/Backups"
export SETUPDOTS_COLLECT_HOME="$home" SETUPDOTS_BACKUPS_DIR="$backups" GIT_CONFIG_GLOBAL="$fixture/gitconfig" GIT_CONFIG_NOSYSTEM=1
export SETUPDOTS_SYSTEM_ROOT="$fixture/system"
printf '[user]\n\tname = Fixture Person\n\temail = fixture@example.invalid\n' > "$GIT_CONFIG_GLOBAL"

profile="$home/.config/chromium/Default"
mkdir -p "$profile/Extensions/abcdefghijklmnopabcdefghijklmnop/1.0_0/_locales/en" "$profile/Extensions/Temp" \
  "$home/.ssh" "$home/.local/share/fonts/Custom" "$home/Downloads" "$home/Projects/home/example" "$home/Projects/work/deep/tool"
cat > "$profile/Bookmarks" <<'JSON'
{"roots": {
  "bookmark_bar": {"type": "folder", "children": [
    {"type": "url", "name": "Docs & <Guides>", "url": "https://example.invalid/?a=1&b=2", "date_added": "13300000000000000"},
    {"type": "folder", "name": "Work", "children": [
      {"type": "url", "name": "Tracker", "url": "https://tracker.example.invalid/"}]}]},
  "other": {"type": "folder", "children": [{"type": "url", "name": "Later", "url": "https://later.example.invalid/"}]},
  "synced": {"type": "folder", "children": []}}}
JSON
printf '{"name": "__MSG_appName__", "default_locale": "en"}\n' > "$profile/Extensions/abcdefghijklmnopabcdefghijklmnop/1.0_0/manifest.json"
printf '{"appName": {"message": "Example Blocker"}}\n' > "$profile/Extensions/abcdefghijklmnopabcdefghijklmnop/1.0_0/_locales/en/messages.json"
printf 'Host example\n  User fixture\n' > "$home/.ssh/config"
printf 'example.invalid ssh-ed25519 AAAA\n' > "$home/.ssh/known_hosts"
ssh-keygen -q -t ed25519 -N '' -f "$home/.ssh/id_open" -C fixture
ssh-keygen -q -t ed25519 -N 'fixture passphrase' -f "$home/.ssh/id_locked" -C fixture
printf 'font\n' > "$home/.local/share/fonts/Custom/Example.ttf"
printf 'firmware\n' > "$home/Downloads/zsa_voyager_layout.bin"
printf '[user]\n\temail = home@example.invalid\n' > "$home/.gitconfig.home"
for path in "$home/Projects/home/example" "$home/Projects/work/deep/tool"; do git init -q "$path"; done
git init -q --bare "$fixture/origin.git"
git -C "$home/Projects/home/example" remote add origin "$fixture/origin.git"
run() {
  local expected="$1" status=0; shift
  bash "$repo/backup.sh" "$@" > "$fixture/output" 2>&1 < /dev/null || status=$?
  [[ "$status" == "$expected" ]] || { cat "$fixture/output" >&2; fail "exit $status, expected $expected: $*"; }
}
machine_dir() { find "$backups/Machines" -mindepth 1 -maxdepth 1 -type d | head -n 1; }

run 0 collect
# Bookmarks: an importable file that keeps folders and escapes special characters.
html="$backups/Browser/bookmarks-chromium-default.html"
grep -q 'NETSCAPE-Bookmark-file-1' "$html" || fail 'the bookmarks export is not an importable file'
grep -q 'HREF="https://example.invalid/?a=1&amp;b=2"' "$html" && grep -q '>Docs &amp; &lt;Guides&gt;</A>' "$html" || { cat "$html"; fail 'a bookmark was not exported or not escaped'; }
grep -q '<H3[^>]*>Work</H3>' "$html" && grep -q 'tracker.example.invalid' "$html" && grep -q 'later.example.invalid' "$html" || fail 'a folder or the other-bookmarks section is missing'
grep -q '3 bookmark' "$fixture/output" || fail 'the bookmark count was not reported'
# Extensions: the display name and the page to reinstall from.
grep -Fxq $'Example Blocker\thttps://chromewebstore.google.com/detail/abcdefghijklmnopabcdefghijklmnop' "$backups/Browser/extensions-chromium-default.txt" || { cat "$backups/Browser/extensions-chromium-default.txt"; fail 'the extension list is wrong'; }
# Per-machine records.
machine="$(machine_dir)"
grep -Fq "$(printf '~/Projects/home/example\t%s' "$fixture/origin.git")" "$machine/repositories.tsv" || { cat "$machine/repositories.tsv"; fail 'a repository and its remote were not recorded'; }
grep -Fq $'~/Projects/work/deep/tool\t(no remote)' "$machine/repositories.tsv" || fail 'a repository without a remote was not recorded'
grep -Fxq $'user.email\tfixture@example.invalid' "$machine/git-identity.txt" || fail 'the Git identity was not recorded'
[[ -f "$machine/gitconfig.home" ]] || fail 'the identity file was not copied'
# SSH: settings only; no key of any kind is saved.
[[ -f "$machine/ssh/config" && -f "$machine/ssh/known_hosts" ]] || fail 'SSH settings are missing'
[[ -z "$(find "$machine/ssh" -name 'id_*')" ]] || fail 'an SSH key was saved'
# Fonts, firmware, the layout note, and the start page.
[[ -f "$backups/Fonts/Custom/Example.ttf" && -f "$backups/Keyboard/firmware/zsa_voyager_layout.bin" && -f "$backups/Keyboard/layout.txt" ]] || fail 'fonts, firmware, or the layout note are missing'
grep -q 'git clone' "$backups/START-HERE.md" && grep -q 'backup.sh restore' "$backups/START-HERE.md" || fail 'the start page lacks the clone or restore step'
for command in './prepare-system.sh' './install.sh omarchy-full --system-ready' './backup.sh restore' './backup.sh apply'; do
  grep -Fxq "       $command" "$backups/START-HERE.md" || fail "start page is missing $command"
done
# Nothing in the source was changed.
[[ -f "$home/.ssh/id_open" && -f "$profile/Bookmarks" && -z "$(git -C "$home/Projects/home/example" status --short)" ]] || fail 'collect changed the source'

# A key saved by an earlier version is removed on the next collect.
printf 'old key\n' > "$machine/ssh/id_old.pub"
run 0 collect
[[ ! -e "$machine/ssh/id_old.pub" ]] || fail 'a previously saved key was left in the backup'
if bash "$repo/backup.sh" collect --with-ssh-keys > /dev/null 2>&1; then fail 'the removed --with-ssh-keys option is still accepted'; fi
# A second run keeps the user's own layout note and updates generated files.
printf 'https://layout.example.invalid/mine\n' > "$backups/Keyboard/layout.txt"
run 0 collect
grep -q 'layout.example.invalid/mine' "$backups/Keyboard/layout.txt" || fail 'collect overwrote the layout note'
# Records are kept per kind of machine, not per machine name.
[[ "$(basename "$machine")" == omarchy || "$(basename "$machine")" == linux || "$(basename "$machine")" == macos ]] || fail "records are not grouped by machine kind: $machine"
[[ -f "$backups/Browser/bookmarks-chromium-default.json" ]] || fail 'the exact bookmarks file was not saved for apply'

# ---- apply: put it back on a new machine ----
new="$fixture/new-home"
mkdir -p "$new/.config/chromium/Default" "$fixture/stubs"
# Stand-ins for the browser: it is "running" while $fixture/running exists.
# pkill removes it, unless the browser is stuck.
printf '#!/bin/sh\n[ -e "%s/running" ]\n' "$fixture" > "$fixture/stubs/pgrep"
printf '#!/bin/sh\necho "$*" >> "%s/pkill.log"\n[ -e "%s/stuck" ] || rm -f "%s/running"\n' "$fixture" "$fixture" "$fixture" > "$fixture/stubs/pkill"
chmod +x "$fixture/stubs/pgrep" "$fixture/stubs/pkill"
apply() { local expected="$1"; shift; PATH="$fixture/stubs:$PATH" SETUPDOTS_COLLECT_HOME="$new" SETUPDOTS_BROWSER_WAIT=1 run "$expected" apply "$@"; }
# It asks first; without a terminal that means --yes.
apply 2
[[ ! -e "$new/.config/chromium/Default/Bookmarks" && ! -e "$new/.ssh" ]] || fail 'apply changed the machine without confirmation'
# A browser that will not close is never written to.
touch "$fixture/running" "$fixture/stuck"
apply 0 --yes
[[ ! -e "$new/.config/chromium/Default/Bookmarks" ]] || fail 'bookmarks were written while the browser was running'
grep -q 'web apps, such as Gmail' "$fixture/output" && grep -q 'did not close' "$fixture/output" || fail 'the running browser was not explained'
rm -f "$fixture/stuck"
# A running browser is closed first (it stays running for its web apps), then
# the empty profile gets the bookmarks exactly; everything else is filled in.
apply 0 --yes
[[ ! -e "$fixture/running" ]] && grep -qx -- '-TERM -x chromium' "$fixture/pkill.log" || fail 'the running browser was not closed'
grep -q 'chromium closed' "$fixture/output" || fail 'closing the browser was not reported' 
cmp -s "$backups/Browser/bookmarks-chromium-default.json" "$new/.config/chromium/Default/Bookmarks" || fail 'bookmarks were not imported into the empty profile'
[[ -f "$new/.local/share/fonts/Custom/Example.ttf" && -f "$new/.gitconfig.home" && -f "$new/.ssh/config" ]] || fail 'fonts, identity file, or SSH config were not installed'
grep -Fxq 'example.invalid ssh-ed25519 AAAA' "$new/.ssh/known_hosts" || fail 'known hosts were not added'
[[ -z "$(find "$new/.ssh" -name 'id_*')" ]] || fail 'apply installed an SSH key'
grep -q 'missing: ~/Projects/home/example' "$fixture/output" && [[ ! -e "$new/Projects" ]] || fail 'missing repositories were not listed, or were cloned unasked'
grep -q 'Extensions to reinstall by hand (1)' "$fixture/output" || fail 'the extension list was not pointed out'
# Running it again changes nothing and overwrites nothing.
printf 'mine\n' > "$new/.gitconfig.home"; printf 'Host mine\n' > "$new/.ssh/config"
apply 0 --yes
[[ "$(cat "$new/.gitconfig.home")" == mine && "$(cat "$new/.ssh/config")" == 'Host mine' ]] || fail 'apply overwrote files that were already there'
grep -q 'already the same' "$fixture/output" && grep -q 'nothing new' "$fixture/output" || fail 'a second apply did not report that nothing changed'
# Matching bookmarks need nothing, so a running browser is left open.
touch "$fixture/running"; : > "$fixture/pkill.log"
apply 0 --yes
[[ -e "$fixture/running" && ! -s "$fixture/pkill.log" ]] || fail 'the browser was closed although its bookmarks already matched'
rm -f "$fixture/running"
[[ "$(grep -c 'example.invalid' "$new/.ssh/known_hosts")" == 1 ]] || fail 'known hosts were duplicated'
# The saved bookmarks are the source of truth: different ones here are replaced, and kept once.
printf '{"roots": {"bookmark_bar": {"children": [{"type": "url", "name": "Mine", "url": "https://mine.example.invalid/"}]}}}\n' > "$new/.config/chromium/Default/Bookmarks"
printf 'stale\n' > "$new/.config/chromium/Default/Bookmarks.bak"
touch "$fixture/running" "$fixture/stuck"
apply 0 --yes
grep -q 'mine.example.invalid' "$new/.config/chromium/Default/Bookmarks" || fail 'bookmarks were replaced while the browser was running'
rm -f "$fixture/running" "$fixture/stuck"
apply 0 --yes
cmp -s "$backups/Browser/bookmarks-chromium-default.json" "$new/.config/chromium/Default/Bookmarks" || fail 'the saved bookmarks did not replace the existing ones'
grep -q 'mine.example.invalid' "$new/.config/chromium/Default/Bookmarks.before-apply" || fail 'the previous bookmarks were not kept'
[[ ! -e "$new/.config/chromium/Default/Bookmarks.bak" ]] || fail "the browser's stale backup was left to override the new file"
# Repositories are cloned only when asked.
apply 0 --yes --clone-repos
[[ -d "$new/Projects/home/example/.git" ]] || { cat "$fixture/output"; fail '--clone-repos did not clone the missing repository'; }
grep -q 'was local only' "$fixture/output" || fail 'the repository without a remote was not explained'
# A browser that has never been opened still gets the bookmarks.
SETUPDOTS_COLLECT_HOME="$fixture/bare-home" PATH="$fixture/stubs:$PATH" run 0 apply --yes
cmp -s "$backups/Browser/bookmarks-chromium-default.json" "$fixture/bare-home/.config/chromium/Default/Bookmarks" || fail 'bookmarks were not installed for a browser that has not been opened yet'
[[ ! -e "$new/.config/google-chrome" ]] || fail 'a Chrome profile was created outside Omarchy'

# Omarchy shares a lone Default export, in either direction. Each target
# still uses its own process guard, and two separate exports take precedence.
mkdir -p "$SETUPDOTS_SYSTEM_ROOT/usr/share/omarchy/default/hypr"
touch "$SETUPDOTS_SYSTEM_ROOT/usr/share/omarchy/default/hypr/bootstrap.lua"
chromium_export="$backups/Browser/bookmarks-chromium-default.json"
chrome_export="$backups/Browser/bookmarks-google-chrome-default.json"
chrome_target="$new/.config/google-chrome/Default/Bookmarks"
chromium_target="$new/.config/chromium/Default/Bookmarks"
printf '#!/bin/sh\n[ "$2" = chrome ] && [ -e "%s/running" ]\n' "$fixture" > "$fixture/stubs/pgrep"
touch "$fixture/running" "$fixture/stuck"
apply 0 --yes
[[ ! -e "$chrome_target" ]] && grep -Fxq -- '-TERM -x chrome' "$fixture/pkill.log" || fail 'cross-browser restore ignored a running Chrome'
rm "$fixture/running" "$fixture/stuck"
apply 0 --yes
cmp -s "$chromium_export" "$chrome_target" || fail 'Chrome did not receive the Chromium export'
sed 's/Tracker/Another bookmark/g' "$chromium_export" > "$chrome_export"
apply 0 --yes
cmp -s "$chrome_export" "$chrome_target" && cmp -s "$chromium_export" "$chromium_target" || fail 'one default export overwrote the other'
rm "$chromium_export"
apply 0 --yes
cmp -s "$chrome_export" "$chromium_target" || fail 'Chromium did not receive the Chrome export'
printf 'encrypted fixture\n' > "$new/.config/chromium/Default/EncryptedBookmarks2"
cp "$html" "${chrome_export%.json}.html"
rm "$chromium_target"
apply 0 --yes
[[ ! -e "$chromium_target" ]] || fail 'an encrypted profile received an ineffective plaintext replacement'
grep -Fq "Choose ${chrome_export%.json}.html" "$fixture/output" || fail 'missing HTML import direction for encrypted bookmarks'

# A machine with none of it still succeeds and says so.
SETUPDOTS_COLLECT_HOME="$fixture/empty-home" SETUPDOTS_BACKUPS_DIR="$fixture/Backups2" run 0 collect
grep -q 'No Chromium, Chrome, or Brave profile found' "$fixture/output" && grep -q 'No ~/.ssh folder' "$fixture/output" || fail 'missing sources were not reported'
printf '%s\n' 'PASS: collect and apply for bookmarks, extensions, repositories, Git identity, SSH settings, fonts, firmware, and the start page'
