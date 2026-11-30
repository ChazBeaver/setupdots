#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# backups.sh against fixture folders standing in for ~/Backups and USB drives.
# The real ~/Backups and any real drive are never read or written.
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
home="$fixture/home/Backups"; usb1="$fixture/usb one"; usb2="$fixture/usb2"
mkdir -p "$home/Documents" "$usb1" "$usb2"
printf 'resume\n' > "$home/Documents/resume.txt"
printf 'vault\n' > "$home/passwords.kdbx"
export SETUPDOTS_BACKUPS_DIR="$home" SETUPDOTS_BACKUP_DRIVES="$usb1:$usb2"
run() {
  local expected="$1" status=0; shift
  bash "$repo/backups.sh" "$@" > "$fixture/output" 2>&1 < /dev/null || status=$?
  [[ "$status" == "$expected" ]] || { cat "$fixture/output" >&2; fail "exit $status, expected $expected: $*"; }
}

run 0
grep -Eq '^  [0-9] save ' "$fixture/output" || fail 'no arguments must print help'
run 2 bogus
run 2 save --bogus
# Without a terminal nothing is copied unless --yes is given.
run 2 save
[[ ! -e "$usb1/Backups" && ! -e "$usb2/Backups" ]] || fail 'a save that was not confirmed still created a folder on a drive'
# With several drives and no choice, nothing is copied; --all saves to each.
run 2 save --yes
[[ ! -e "$usb1/Backups" && ! -e "$usb2/Backups" ]] || fail 'save wrote to drives nobody chose'
grep -q 'Several drives are plugged in' "$fixture/output" || fail 'the need to choose a drive was not explained'
# Save goes into a Backups folder on each chosen drive, including paths with spaces.
run 0 save --yes --all
for drive in "$usb1" "$usb2"; do
  [[ "$(cat "$drive/Backups/Documents/resume.txt")" == resume && -f "$drive/Backups/passwords.kdbx" ]] || fail "save did not reach $drive"
done
run 0 save --yes --all
[[ "$(grep -c 'Already up to date' "$fixture/output")" == 2 ]] || fail 'a second save found something to copy'
# Nothing is ever deleted: a file removed here stays on the drive, and is reported.
rm -- "$home/passwords.kdbx"
printf 'new\n' > "$home/new.txt"
sleep 3; printf 'resume v2\n' > "$home/Documents/resume.txt"
run 0 status
grep -q 'save would copy): 2 file' "$fixture/output" || { cat "$fixture/output"; fail 'status miscounted pending files'; }
run 0 save --yes --drive "$usb1"
[[ -f "$usb1/Backups/passwords.kdbx" && "$(cat "$usb1/Backups/Documents/resume.txt")" == 'resume v2' ]] || fail 'save deleted a file or missed an update'
grep -q 'left alone: 1 file' "$fixture/output" || fail 'the file only on the drive was not reported'
[[ ! -e "$usb2/Backups/new.txt" ]] || fail '--drive still wrote to another drive'
# Restore needs one drive, creates the folder, and never deletes local files.
run 2 restore --yes
rm -rf -- "$fixture/home"
run 0 restore --yes --drive "$usb1"
[[ -f "$home/passwords.kdbx" && "$(cat "$home/Documents/resume.txt")" == 'resume v2' ]] || fail 'restore did not recreate the folder'
printf 'local only\n' > "$home/local.txt"
run 3 restore --yes --drive "$usb2"   # the local copy is newer: warned and stopped
run 0 restore --yes --force --drive "$usb2"
[[ -f "$home/local.txt" && "$(cat "$home/Documents/resume.txt")" == 'resume v2' ]] || fail 'restore removed a local file or replaced a newer one'
# Missing pieces are explained.
run 4 restore --yes --drive "$fixture/nope"
mkdir "$fixture/empty-usb"
run 4 restore --yes --drive "$fixture/empty-usb"
SETUPDOTS_BACKUP_DRIVES="$fixture/empty-usb" run 0 status
grep -q 'No Backups folder' "$fixture/output" || fail 'an empty drive was not explained'
# Copying towards a side that holds newer files warns first, in both directions.
warn_home="$fixture/warn/Backups"; warn_usb="$fixture/warn-usb"
mkdir -p "$warn_home" "$warn_usb/Backups"
printf 'old\n' > "$warn_home/note.txt"; printf 'same\n' > "$warn_home/same.txt"
cp -p "$warn_home/same.txt" "$warn_usb/Backups/same.txt"
sleep 3; printf 'newer on the drive\n' > "$warn_usb/Backups/note.txt"
warn() { local expected="$1"; shift; SETUPDOTS_BACKUPS_DIR="$warn_home" SETUPDOTS_BACKUP_DRIVES="$warn_usb" run "$expected" "$@"; }
warn 3 save --yes
grep -q 'WARNING: 1 file(s) at the destination are NEWER' "$fixture/output" || { cat "$fixture/output"; fail 'saving over a newer drive did not warn'; }
grep -q 'backups.sh restore' "$fixture/output" || fail 'the warning did not name the other direction'
[[ "$(cat "$warn_usb/Backups/note.txt")" == 'newer on the drive' ]] || fail 'a newer file on the drive was overwritten'
warn 0 save --yes --force
[[ "$(cat "$warn_usb/Backups/note.txt")" == 'newer on the drive' ]] || fail '--force overwrote a newer file'
warn 0 restore --yes
[[ "$(cat "$warn_home/note.txt")" == 'newer on the drive' ]] || fail 'restore in the right direction did not copy'
sleep 3; printf 'newer here\n' > "$warn_home/note.txt"
warn 3 restore --yes
grep -q 'WARNING: 1 file(s) at the destination are NEWER' "$fixture/output" && grep -q 'backups.sh save' "$fixture/output" || { cat "$fixture/output"; fail 'restoring over a newer local folder did not warn'; }
[[ "$(cat "$warn_home/note.txt")" == 'newer here' ]] || fail 'a newer local file was overwritten'
warn 0 save --yes
grep -q 'WARNING' "$fixture/output" && fail 'a save in the right direction warned'
# At a terminal the warning asks again; answering no copies nothing.
printf 'added\n' > "$warn_usb/Backups/added.txt"
sleep 3; printf 'newest here\n' > "$warn_home/note.txt"
SETUPDOTS_BACKUPS_DIR="$warn_home" SETUPDOTS_BACKUP_DRIVES="$warn_usb" python3 -I "$repo/tests/terminal.py" "$repo/backups.sh" 'n\n' restore > "$fixture/session" 2>&1 && fail 'declining the warning reported success'
grep -q 'Continue in this direction anyway' "$fixture/session" && [[ ! -e "$warn_home/added.txt" ]] || { cat "$fixture/session"; fail 'declining the warning still copied'; }
SETUPDOTS_BACKUPS_DIR="$warn_home" SETUPDOTS_BACKUP_DRIVES="$warn_usb" python3 -I "$repo/tests/terminal.py" "$repo/backups.sh" 'y\ny\n' restore > "$fixture/session" 2>&1 || { cat "$fixture/session"; fail 'accepting the warning failed'; }
[[ -f "$warn_home/added.txt" && "$(cat "$warn_home/note.txt")" == 'newest here' ]] || fail 'accepting the warning did not copy the rest, or overwrote the newer file'

# --mirror removes what exists only at the destination, after the copy, and
# only with its own confirmation.
mirror_home="$fixture/mirror/Backups"; mirror_usb="$fixture/mirror-usb"
mkdir -p "$mirror_home/Docs" "$mirror_usb/Backups/Old"
for name in a b c d; do printf '%s\n' "$name" > "$mirror_home/Docs/$name.txt"; done
cp -p "$mirror_home/Docs/"*.txt "$mirror_usb/Backups/" 2>/dev/null; rm -f -- "$mirror_usb/Backups/"*.txt
mkdir -p "$mirror_usb/Backups/Docs"; cp -p "$mirror_home/Docs/a.txt" "$mirror_home/Docs/b.txt" "$mirror_home/Docs/c.txt" "$mirror_usb/Backups/Docs/"
printf 'stray\n' > "$mirror_usb/Backups/Old/stray.txt"
mirror() { local expected="$1"; shift; SETUPDOTS_BACKUPS_DIR="$mirror_home" SETUPDOTS_BACKUP_DRIVES="$mirror_usb" run "$expected" "$@"; }
# Without --mirror the stray file stays, as before.
mirror 0 save --yes
[[ -f "$mirror_usb/Backups/Old/stray.txt" && -f "$mirror_usb/Backups/Docs/d.txt" ]] || fail 'a plain save deleted a file or did not copy'
# --yes alone never deletes.
mirror 3 save --yes --mirror
grep -q 'Stopped before deleting' "$fixture/output" && [[ -f "$mirror_usb/Backups/Old/stray.txt" ]] || { cat "$fixture/output"; fail '--yes alone allowed a mirror deletion'; }
grep -q 'delete: Old/stray.txt' "$fixture/output" || fail 'the file to be deleted was not listed'
# With the explicit flag the extra file and its empty folder are removed, and the rest is untouched.
mirror 0 save --yes --mirror --delete-extras
[[ ! -e "$mirror_usb/Backups/Old" && "$(find "$mirror_usb/Backups" -type f | wc -l | tr -d ' ')" == 4 ]] || fail 'mirror did not leave exactly the source files'
mirror 0 save --yes --mirror --delete-extras
grep -q 'nothing extra at the destination' "$fixture/output" || fail 'a clean mirror still found extras'
# The same in the restore direction.
printf 'local stray\n' > "$mirror_home/local-stray.txt"
mirror 0 restore --yes --mirror --delete-extras
[[ ! -e "$mirror_home/local-stray.txt" && -f "$mirror_home/Docs/a.txt" ]] || fail 'restore --mirror did not remove the local extra'
# Refused when most of the destination would go, or the source is empty.
for name in 1 2 3 4 5 6; do printf 'x\n' > "$mirror_usb/Backups/extra-$name.txt"; done
mirror 3 save --yes --mirror --delete-extras
grep -q 'would delete most of the destination' "$fixture/output" && [[ -f "$mirror_usb/Backups/extra-1.txt" ]] || { cat "$fixture/output"; fail 'a mirror that deletes most of the drive was allowed'; }
mkdir -p "$fixture/empty-src/Backups"
SETUPDOTS_BACKUPS_DIR="$fixture/empty-src/Backups" SETUPDOTS_BACKUP_DRIVES="$mirror_usb" run 3 save --yes --mirror --delete-extras
grep -q 'source is empty' "$fixture/output" && [[ -f "$mirror_usb/Backups/Docs/a.txt" ]] || { cat "$fixture/output"; fail 'mirroring from an empty source was allowed'; }
rm -f -- "$mirror_usb/Backups/"extra-*.txt
# At a terminal: the copy question, then a separate typed confirmation for deleting.
printf 'stray again\n' > "$mirror_usb/Backups/stray2.txt"; printf 'e\n' > "$mirror_home/Docs/e.txt"
SETUPDOTS_BACKUPS_DIR="$mirror_home" SETUPDOTS_BACKUP_DRIVES="$mirror_usb" python3 -I "$repo/tests/terminal.py" "$repo/backups.sh" 'y\n\n' save --mirror > "$fixture/session" 2>&1 || { cat "$fixture/session"; fail 'keeping the extras at the prompt failed'; }
[[ -f "$mirror_usb/Backups/stray2.txt" && -f "$mirror_usb/Backups/Docs/e.txt" ]] || fail 'pressing Enter at the delete prompt still deleted, or the copy did not happen'
grep -q 'Kept; nothing was deleted' "$fixture/session" || fail 'keeping the extras was not confirmed'
SETUPDOTS_BACKUPS_DIR="$mirror_home" SETUPDOTS_BACKUP_DRIVES="$mirror_usb" python3 -I "$repo/tests/terminal.py" "$repo/backups.sh" 'y\n' save --mirror > "$fixture/session" 2>&1 || true
[[ -f "$mirror_usb/Backups/stray2.txt" ]] || fail 'answering y instead of typing delete removed files'
SETUPDOTS_BACKUPS_DIR="$mirror_home" SETUPDOTS_BACKUP_DRIVES="$mirror_usb" python3 -I "$repo/tests/terminal.py" "$repo/backups.sh" 'delete\n' save --mirror > "$fixture/session" 2>&1 || { cat "$fixture/session"; fail 'typing delete failed'; }
[[ ! -e "$mirror_usb/Backups/stray2.txt" ]] || { cat "$fixture/session"; fail 'typing delete did not remove the extra'; }
# A mirror towards a side with newer files stops at the warning, before deleting.
sleep 3; printf 'newer on drive\n' > "$mirror_usb/Backups/Docs/a.txt"; printf 'stray 3\n' > "$mirror_usb/Backups/stray3.txt"
mirror 3 save --yes --mirror --delete-extras
[[ -f "$mirror_usb/Backups/stray3.txt" && "$(cat "$mirror_usb/Backups/Docs/a.txt")" == 'newer on drive' ]] || fail 'a mirror in the wrong direction deleted or overwrote'

# A read-only drive is never saved to, and is not offered as a choice.
mkdir "$fixture/locked"
chmod 555 "$fixture/locked"
if [[ ! -w "$fixture/locked" ]]; then
  SETUPDOTS_BACKUP_DRIVES="$fixture/locked" run 4 save --yes
  grep -q 'read-only' "$fixture/output" || fail 'a read-only drive was not explained'
  SETUPDOTS_BACKUP_DRIVES="$fixture/locked:$usb1" run 0 save --yes
  grep -q "Skipping $fixture/locked" "$fixture/output" && [[ ! -e "$fixture/locked/Backups" ]] || fail 'a read-only drive was not skipped'
  SETUPDOTS_BACKUP_DRIVES="$fixture/locked" run 0 status
  grep -q 'READ-ONLY' "$fixture/output" || fail 'status did not mark the read-only drive'
fi
chmod 755 "$fixture/locked"
# At a terminal, several drives are listed and chosen by number.
choose() { # ANSWERS then backups.sh arguments; prints the session
  python3 -I "$repo/tests/terminal.py" "$repo/backups.sh" "$@"
}
printf 'picked\n' > "$home/picked.txt"
choose '2\ny\n' save > "$fixture/session" 2>&1 || { cat "$fixture/session"; fail 'choosing a drive by number failed'; }
grep -q '1) .*usb one' "$fixture/session" && grep -q '2) .*usb2' "$fixture/session" || { cat "$fixture/session"; fail 'the drives were not listed for choosing'; }
[[ -f "$usb2/Backups/picked.txt" && ! -e "$usb1/Backups/picked.txt" ]] || fail 'the chosen drive was not the only one written'
choose '\n' save > "$fixture/session" 2>&1 || fail 'cancelling the choice was treated as an error'
grep -q 'Cancelled' "$fixture/session" && [[ ! -e "$usb1/Backups/picked.txt" ]] || fail 'pressing Enter did not cancel'
if choose '9\n' save > "$fixture/session" 2>&1; then fail 'a number that is not listed was accepted'; fi
if choose '1 2\n' restore > "$fixture/session" 2>&1; then fail 'restore accepted two drives'; fi
choose 'a\ny\ny\n' save > "$fixture/session" 2>&1 || { cat "$fixture/session"; fail 'choosing all drives failed'; }
[[ -f "$usb1/Backups/picked.txt" ]] || fail 'choosing all did not reach every drive'
printf '%s\n' 'PASS: backups status, choosing among several drives, save, restore, newer-destination warnings, mirror, confirmation, and never deleting by default'
