#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# Copy your private ~/Backups folder to and from USB drives, and write
# installer images to them.
# ./backup.sh prints the commands; ./backup.sh help COMMAND explains one,
# and ./backup.sh help all explains everything (see the help section below).
# This is a manual command; ./install.sh never runs it. Nothing from ~/Backups
# is ever written into this repository. Written for Bash 3.2 for macOS too.

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
home_dir="${SETUPDOTS_BACKUPS_DIR:-$HOME/Backups}"
folder=Backups

# ------------------------------------------------------------------- help
# ./backup.sh, help, -h, --help     the short menu
# ./backup.sh help COMMAND          that command in full (or COMMAND --help)
# ./backup.sh help all              everything
# list and --list still print the menu, for anyone used to them.

help_menu() {
  cat <<'MENU'
Backups: copy ~/Backups to and from USB drives

  For a new machine:
  0 write-image  ERASE a USB drive and write an installer image to it
  On this machine:
  1 prepare      ERASE a new USB drive and format it for backups
  2 collect      refresh ~/Backups from this machine
  3 status       show drives and what differs (changes nothing)
  4 save         copy ~/Backups to the USB drive
  On another machine:
  5 restore      copy the USB drive's Backups folder to ~/Backups
  6 apply        put what collect saved onto this machine

Prepare is needed once per drive; after that, run 2 to 4 regularly.
More: ./backup.sh help COMMAND   (or: help all)
MENU
}

help_topic() {
  case "$1" in
    write-image) cat <<'TOPIC'
./backup.sh write-image [--image FILE] [--drive DEVICE]

ERASE one USB drive and write a bootable image (an ISO) to it, to
install a new machine from.

  --image FILE     the image to write (default: the newest Omarchy ISO
                   in ~/Downloads)
  --drive DEVICE   the drive to write: a device such as /dev/sdb, or
                   the folder it is mounted at
  --yes --erase-ok write without asking; warnings also need --force;
                   without --image, --yes also downloads a newer ISO

Without --image it looks for omarchy-VERSION-x86.iso in ~/Downloads
and checks omarchy.org for a newer one, offering to download it. ARM
images, or any other ISO, need --image.

The image is compared with its published SHA-256 (FILE.sha256 beside
it, or the one on iso.omarchy.org) before anything is erased; a
mismatch stops it, and an image with no checksum is a warning. Drives
are chosen and confirmed as in prepare: only safe USB drives, warnings
about what is on them, and nothing erased until you type "erase". An
old installer drive needs no warning: nothing else can be on it.
After writing, the drive is read back and compared with the image.
TOPIC
    ;;
    prepare) cat <<'TOPIC'
./backup.sh prepare [--drive DEVICE] [--label NAME]

ERASE one USB drive and format it for backups: one exFAT partition
(readable on Linux, macOS, and Windows) with an empty Backups folder.

  --drive DEVICE   the drive to prepare: a device such as /dev/sdb, or
                   the folder it is mounted at
  --label NAME     its new name, 1 to 11 letters, digits, - or _
                   (default BACKUP)
  --yes --erase-ok erase without asking; a drive that is not empty
                   also needs --force

Only USB drives this system is not using are listed: never an internal
disk, a drive anything here runs from, a read-only drive, or an empty
card reader. With several, you choose one by number; it never erases
more than one at a time. It shows what is on the drive and warns about
a Backups folder, other files, contents it cannot read, and drives over
1 TB. Nothing is erased until you type "erase". It asks for your sudo
password once. Then run the save command it prints.

Several drives: give each its own name, for example --label BACKUP2,
and write it on the drive. Drives with the same name are mounted as
BACKUP, BACKUP1, ... in the order they are plugged in, so the same
folder can mean a different drive next time.
TOPIC
    ;;
    collect) cat <<'TOPIC'
./backup.sh collect

Refresh ~/Backups from this machine; needs no drive. Run it before save.

  Browser/            bookmarks (importable and exact) and extension
                      lists for Chromium, Chrome, and Brave profiles
  Machines/<kind>/    repositories and their remotes, Git identity, and
                      SSH config and known hosts, per kind of machine
                      (omarchy, macos, linux), not per machine name
  Fonts/              fonts you installed by hand
  Keyboard/           keyboard firmware found in ~/Downloads
  START-HERE.md       the steps for a new machine

SSH keys are never saved; each machine makes its own. It writes only
inside ~/Backups and replaces only files it generated itself.
TOPIC
    ;;
    status) cat <<'TOPIC'
./backup.sh status [--drive PATH]

Show each plugged-in drive (size, free space, whether it has a Backups
folder) and how many files save or restore would copy. Changes nothing.
TOPIC
    ;;
    save|restore) cat <<'TOPIC'
./backup.sh save [--drive PATH] [--all] [--mirror]
./backup.sh restore [--drive PATH] [--mirror]

save copies ~/Backups to the Backups folder on a USB drive; restore
copies a drive's Backups folder to ~/Backups.

  --drive PATH     use this mounted drive (repeatable for save)
  --all            save: write to every drive without choosing
  --yes            do not ask before copying
  --force          with --yes, go ahead when the destination looks newer
  --mirror         after copying, delete files found only at the
                   destination
  --delete-extras  with --yes and --mirror, delete without asking

With one drive plugged in it is used; with several you choose by number.
Only add and update: a newer file is never replaced by an older one, and
a preview comes first. If the side you copy TO has newer files, you are
probably going the wrong way: it says how many and asks again.

Several drives: plain save lists them to choose from, and --all uses
them all, so --drive is rarely needed. If two drives share a name, the
folder a --drive path names depends on which was plugged in first.

--mirror makes the destination identical. It copies first, lists the
files only the destination has, and deletes them after you type
"delete". It refuses when the source is empty or when most of the
destination would go. Deletion is permanent.
TOPIC
    ;;
    apply) cat <<'TOPIC'
./backup.sh apply [--clone-repos]

Put what collect saved onto this machine; run it after restore. It asks
once, then:

  bookmarks     replace the browser's with the saved ones (the old file
                is kept as Bookmarks.before-apply); the browser must be
                closed, and it offers to close it for you
  fonts         installed into ~/.local/share/fonts
  Git, SSH      identity files and SSH config installed if missing;
                known hosts added without duplicates
  repositories  missing ones listed; --clone-repos clones them

On Omarchy, if only Chrome or Chromium has a saved Default profile, its
local bookmarks are restored to both browsers. If both have a backup,
each gets its own. For an encrypted local profile, use the HTML import.
Everything except bookmarks only fills in what is missing.
TOPIC
    ;;
    *) return 1 ;;
  esac
}

help_all() {
  help_menu
  local topic
  for topic in write-image prepare collect status save apply; do
    printf '\n%s\n\n' '------------------------------------------------------------------------'
    help_topic "$topic"
  done
  cat <<'TOPIC'

------------------------------------------------------------------------

Exit codes: 0 done or declined, 1 not enough space or a step failed,
2 wrong arguments or a choice was needed, 3 stopped at a safety check,
4 something missing (drive, folder, tool, or administrator rights).

This is a manual command; ./install.sh never runs it. Nothing from
~/Backups is ever written into this repository.
TOPIC
}

# show_help [TOPIC]: the menu, one command, or everything.
show_help() {
  case "${1:-}" in
    '') help_menu ;;
    all) help_all ;;
    *) help_topic "$1" || { printf 'No help for "%s".\n\n' "$1" >&2; help_menu >&2; exit 2; } ;;
  esac
}
die() { printf '%s\n' "$1" >&2; exit "${2:-1}"; }
case "${1:-}" in write-image|prepare|collect|apply|list|--list|''|help|-h|--help) ;; *) command -v rsync >/dev/null 2>&1 || die 'rsync is required.' 4 ;; esac

# Mounted removable drives, one path per line.
detect_drives() {
  if [[ -n "${SETUPDOTS_BACKUP_DRIVES:-}" ]]; then
    printf '%s\n' "$SETUPDOTS_BACKUP_DRIVES" | tr ':' '\n'
    return
  fi
  case "$(uname -s)" in
    Darwin)
      local volume
      for volume in /Volumes/*; do
        [[ -d "$volume" && ! -L "$volume" ]] || continue
        diskutil info "$volume" 2>/dev/null | grep -Eq 'Removable Media: +Removable|Device Location: +External' && printf '%s\n' "$volume"
      done ;;
    *)
      # Removable or hot-plugged block devices that are mounted.
      lsblk -rno RM,HOTPLUG,MOUNTPOINT 2>/dev/null | awk '($1 == 1 || $2 == 1) && $3 ~ /^\// { $1 = $2 = ""; sub(/^ +/, ""); print }' \
        | sed 's/\\x20/ /g' ;;
  esac
}

action="${1:-}"
(($#)) && shift
case "$action" in
  ''|help|-h|--help) show_help "${1:-}"; exit 0 ;;
  list|--list) help_menu; exit 0 ;;
esac
drives=()
assume_yes=false
all_drives=false
named=false
force=false
mirror=false
delete_ok=false
clone_repos=false
label=BACKUP
erase_ok=false
image=''
while (($#)); do
  case "$1" in
    --drive) [[ $# -ge 2 ]] || die 'Missing value for --drive' 2; drives+=("${2%/}"); named=true; shift ;;
    --all) all_drives=true ;;
    --yes) assume_yes=true ;;
    --force) force=true ;;
    --mirror) mirror=true ;;
    --delete-extras) delete_ok=true ;;
    --clone-repos) clone_repos=true ;;
    --label) [[ $# -ge 2 ]] || die 'Missing value for --label' 2; label="$2"; shift ;;
    --erase-ok) erase_ok=true ;;
    --image) [[ $# -ge 2 ]] || die 'Missing value for --image' 2; image="$2"; shift ;;
    -h|--help) show_help "$action"; exit 0 ;;
    *) printf 'Unknown option: %s\n\n' "$1" >&2; show_help "$action" >&2; exit 2 ;;
  esac
  shift
done
case "$action" in
  status|save|restore) ;;
  collect|apply|prepare|write-image) ;;
  *) printf 'Unknown command: %s\n\n' "$action" >&2; help_menu >&2; exit 2 ;;
esac

confirm() {
  [[ "$assume_yes" != true ]] || return 0
  [[ -t 0 ]] || die 'Not run from a terminal; add --yes to copy without asking.' 2
  local answer
  printf '%s [y/N] ' "$1"
  IFS= read -r answer || return 1
  [[ "$answer" == y || "$answer" == Y || "$answer" == yes ]]
}

# machine_kind: omarchy, macos, or linux. Machines of one kind are meant to be
# identical, so what collect gathers is kept per kind, not per machine name.
machine_kind() {
  case "$(uname -s)" in
    Darwin) echo macos ;;
    *) if [[ -f "${SETUPDOTS_SYSTEM_ROOT:-}/usr/share/omarchy/default/hypr/bootstrap.lua" ]]; then echo omarchy; else echo linux; fi ;;
  esac
}

# browser_base NAME: where a Chromium-family browser keeps its profiles.
# NAME is chromium, google-chrome, or brave-browser.
browser_base() {
  local root="${SETUPDOTS_COLLECT_HOME:-$HOME}"
  if [[ "$(uname -s)" == Darwin ]]; then
    case "$1" in
      chromium) printf '%s\n' "$root/Library/Application Support/Chromium" ;;
      google-chrome) printf '%s\n' "$root/Library/Application Support/Google/Chrome" ;;
      brave-browser) printf '%s\n' "$root/Library/Application Support/BraveSoftware/Brave-Browser" ;;
    esac
  else
    case "$1" in
      chromium) printf '%s\n' "$root/.config/chromium" ;;
      google-chrome) printf '%s\n' "$root/.config/google-chrome" ;;
      brave-browser) printf '%s\n' "$root/.config/BraveSoftware/Brave-Browser" ;;
    esac
  fi
}

# browser_process NAME: the process name to look for and to close.
browser_process() {
  if [[ "$(uname -s)" == Darwin ]]; then
    case "$1" in chromium) echo Chromium ;; google-chrome) echo 'Google Chrome' ;; brave-browser) echo 'Brave Browser' ;; esac
  else
    case "$1" in chromium) echo chromium ;; google-chrome) echo chrome ;; brave-browser) echo brave ;; esac
  fi
}

# close_browser PROCESS: ask the browser to quit, the same way logging out
# does, and wait for it. Its web apps (Gmail and the like) are part of the same
# process, so closing the browser window alone does not stop it.
close_browser() {
  local process="$1" waited=0 limit="${SETUPDOTS_BROWSER_WAIT:-15}"
  pkill -TERM -x "$process" >/dev/null 2>&1 || true
  while pgrep -x "$process" >/dev/null 2>&1; do
    (( waited < limit * 2 )) || return 1
    sleep 0.5
    waited=$((waited + 1))
  done
}

# browser_dir LABEL: the profile folder a collected file belongs to.
browser_dir() {
  local label="$1" profile
  profile="${label#"$(browser_name "$label")"-}"
  [[ -n "$(browser_name "$label")" ]] || return 1
  case "$profile" in
    default) profile=Default ;;
    profile-*) profile="Profile ${profile#profile-}" ;;
    *) return 1 ;;
  esac
  printf '%s/%s\n' "$(browser_base "$(browser_name "$label")")" "$profile"
}

# browser_name LABEL: chromium, google-chrome, or brave-browser.
browser_name() {
  case "$1" in
    chromium-*) echo chromium ;;
    google-chrome-*) echo google-chrome ;;
    brave-browser-*) echo brave-browser ;;
  esac
}

# Restore one saved file into the chosen browser and profile.
apply_bookmarks() {
  local saved="$1" label="$2" target process
  target="$(browser_dir "$label")" || { printf '  %s: unknown browser, skipped\n' "$label"; return 0; }
  process="$(browser_process "$(browser_name "$label")")"
  if [[ -f "$target/EncryptedBookmarks2" ]]; then
    printf '  %s: this profile uses encrypted local bookmarks. Use Import bookmarks in its bookmark manager.\n' "$label"
    if [[ -f "${saved%.json}.html" ]]; then
      printf '      Choose %s\n' "${saved%.json}.html"
    else
      printf '      Export HTML from the source browser first.\n'
    fi
    return 0
  fi
  if [[ -f "$target/Bookmarks" ]] && cmp -s "$saved" "$target/Bookmarks"; then
    printf '  %s: already the same as the saved bookmarks; nothing to do.\n' "$label"
    return 0
  fi
  if pgrep -x "$process" >/dev/null 2>&1; then
    printf '  %s: %s is still running (its web apps, such as Gmail, keep it running\n      after its windows are closed). It must be closed to change its bookmarks.\n' "$label" "$process"
    if ! confirm "  Close $process now? Its windows and web apps will close."; then
      printf '  %s: skipped; nothing was changed.\n' "$label"
      return 0
    fi
    if ! close_browser "$process"; then
      printf '  %s: %s did not close. Quit it, then run apply again.\n' "$label" "$process"
      return 0
    fi
    printf '  %s closed.\n' "$process"
  fi
  # The saved bookmarks are the single source of truth: they replace
  # whatever is here. The previous file is kept once, beside the new one.
  mkdir -p "$target"
  if [[ -f "$target/Bookmarks" ]]; then
    cp -p "$target/Bookmarks" "$target/Bookmarks.before-apply"
    printf '  %s: previous bookmarks kept as Bookmarks.before-apply.\n' "$label"
  fi
  local pending
  pending="$(mktemp "$target/.Bookmarks.XXXXXX")"
  if ! cat "$saved" > "$pending" || ! mv -f -- "$pending" "$target/Bookmarks"; then
    rm -f -- "$pending"
    die "Could not install the bookmarks for $label." 1
  fi
  rm -f -- "$target/Bookmarks.bak"   # the browser's own stale copy must not win
  printf '  %s: saved bookmarks installed. Open %s to see them.\n' "$label" "$process"
}

# ------------------------------------------------------------------ apply
# Put what collect saved back onto this machine. Saved bookmarks replace the
# browser's (they are the single source of truth); everything else only fills
# in what is missing and never overwrites what is already here.
apply() {
  local source="${SETUPDOTS_COLLECT_HOME:-$HOME}" kind out today
  kind="$(machine_kind)"
  out="$home_dir/Machines/$kind"
  today="$(date +%Y-%m-%d)"
  [[ -d "$home_dir" ]] || die "Nothing to apply: $home_dir does not exist. Run ./backup.sh restore first." 4
  printf 'Applying %s to this machine (%s)\n' "$home_dir" "$kind"
  confirm 'Replace local bookmarks with the saved copies and fill in missing settings?' || { printf 'Nothing was changed.\n'; return 0; }

  # Each export goes to its own profile first.
  printf '\nBookmarks\n'
  local saved label peer found=0
  for saved in "$home_dir"/Browser/bookmarks-*.json; do
    [[ -f "$saved" ]] || continue
    found=1
    label="$(basename "$saved" .json)"; label="${label#bookmarks-}"
    apply_bookmarks "$saved" "$label"

    # Older Omarchy backups may have only one of the two default profiles.
    [[ "$kind" == omarchy ]] || continue
    case "$label" in
      chromium-default) peer=google-chrome-default ;;
      google-chrome-default) peer=chromium-default ;;
      *) continue ;;
    esac
    if [[ ! -f "$home_dir/Browser/bookmarks-$peer.json" ]]; then
      printf '  Using %s for %s as well.\n' "$label" "$peer"
      apply_bookmarks "$saved" "$peer"
    fi
  done
  (( found )) || printf '  No saved bookmarks. Run ./backup.sh collect on a machine that has them.\n'

  # Extensions cannot be installed for you; show where the list is.
  local list
  for list in "$home_dir"/Browser/extensions-*.txt; do
    [[ -f "$list" ]] && grep -vq '^#' "$list" 2>/dev/null || continue
    printf '  Extensions to reinstall by hand (%s): %s\n' "$(grep -vc '^#' "$list")" "$list"
  done

  # Fonts.
  printf '\nFonts\n'
  if [[ -d "$home_dir/Fonts" ]] && find "$home_dir/Fonts" -type f | grep -q .; then
    mkdir -p "$source/.local/share/fonts"
    rsync -rt --update "$home_dir/Fonts/" "$source/.local/share/fonts/"
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true
    printf '  Installed into ~/.local/share/fonts.\n'
  else
    printf '  None saved.\n'
  fi

  # Git identity files and SSH settings: only what is missing.
  printf '\nGit identity and SSH\n'
  local item name copied=0
  for item in "$out"/gitconfig.home "$out"/gitconfig.work "$out"/gitconfig-home "$out"/gitconfig-work; do
    [[ -f "$item" ]] || continue
    name=".$(basename "$item")"
    if [[ -e "$source/$name" ]]; then printf '  ~/%s: already here, left alone.\n' "$name"
    else cp -p "$item" "$source/$name"; printf '  ~/%s: installed.\n' "$name"; copied=$((copied + 1)); fi
  done
  if [[ -d "$out/ssh" ]]; then
    mkdir -p "$source/.ssh"; chmod 700 "$source/.ssh" 2>/dev/null || true
    if [[ -f "$out/ssh/config" ]]; then
      if [[ -e "$source/.ssh/config" ]]; then printf '  ~/.ssh/config: already here, left alone.\n'
      else cp -p "$out/ssh/config" "$source/.ssh/config"; printf '  ~/.ssh/config: installed.\n'; copied=$((copied + 1)); fi
    fi
    if [[ -f "$out/ssh/known_hosts" ]]; then
      touch "$source/.ssh/known_hosts"
      local added
      added="$(grep -vxFf "$source/.ssh/known_hosts" "$out/ssh/known_hosts" || true)"
      if [[ -n "$added" ]]; then
        printf '%s\n' "$added" >> "$source/.ssh/known_hosts"
        printf '  ~/.ssh/known_hosts: added %s known host(s).\n' "$(printf '%s\n' "$added" | wc -l | tr -d ' ')"
      else
        printf '  ~/.ssh/known_hosts: nothing new.\n'
      fi
    fi
  fi
  [[ -d "$out" ]] || printf '  Nothing saved for %s machines yet.\n' "$kind"

  # Repositories: say which are missing; clone them only when asked.
  printf '\nRepositories\n'
  if [[ -f "$out/repositories.tsv" ]]; then
    local folder url branch path missing=0
    while IFS=$'\t' read -r folder url branch; do
      [[ -n "$folder" && "$folder" != \#* ]] || continue
      path="$source${folder#\~}"
      [[ ! -e "$path" ]] || continue
      if [[ "$url" == '(no remote)' ]]; then printf '  %s: was local only; nothing to clone.\n' "$folder"; continue; fi
      missing=$((missing + 1))
      if [[ "$clone_repos" == true ]]; then
        mkdir -p "$(dirname "$path")"
        if git clone -q -- "$url" "$path" </dev/null; then printf '  %s: cloned.\n' "$folder"
        else printf '  %s: could not be cloned from %s\n' "$folder" "$url"; fi
      else
        printf '  missing: %s  (%s)\n' "$folder" "$url"
      fi
    done < "$out/repositories.tsv"
    if (( missing == 0 )); then printf '  Every saved repository is already here.\n'
    elif [[ "$clone_repos" != true ]]; then printf '  Clone them with: ./backup.sh apply --clone-repos\n'; fi
  else
    printf '  No repository list saved for %s machines.\n' "$kind"
  fi
  printf '\nDone.\n'
}

# ---------------------------------------------------------------- prepare
# Erase one USB drive and format it for backups: one exFAT partition (readable
# on Linux, macOS, and Windows) labelled $label, with an empty Backups folder.
# Internal disks and anything this system is running from are never offered.

human_size() { # BYTES -> "57.8 GB"
  awk -v b="$1" 'BEGIN { split("B KB MB GB TB", u, " "); i = 1; while (b >= 1000 && i < 5) { b /= 1000; i++ } printf (i == 1 ? "%d %s" : "%.1f %s"), b, u[i] }'
}

# prepare_candidates [DEVICE-OR-PATH]: tab-separated rows, as lib/usb_disks.py
# prints them on Linux; built from diskutil on macOS.
prepare_candidates() {
  if [[ "$(uname -s)" == Darwin ]]; then
    local disk info size model wanted="${1:-}" mounts part mount files backups has_folder
    for disk in $(diskutil list external physical 2>/dev/null | awk '/^\/dev\/disk[0-9]+/ {print $1}'); do
      info="$(diskutil info "$disk" 2>/dev/null)"
      size="$(printf '%s\n' "$info" | awk -F'[()]' '/Disk Size:/ {split($2, a, " "); print a[1]; exit}')"
      model="$(printf '%s\n' "$info" | awk -F': *' '/Device \/ Media Name:/ {print $2; exit}')"
      mounts=''
      for part in $(diskutil list "$disk" 2>/dev/null | awk '{print $NF}' | grep -E '^disk[0-9]+s[0-9]+$'); do
        mount="$(diskutil info "$part" 2>/dev/null | awk -F': *' '/Mount Point:/ {print $2; exit}')"
        [[ -z "$mount" ]] || mounts="${mounts:+$mounts$'\x1f'}$mount"
      done
      if [[ -n "$wanted" && "$wanted" != "$disk" ]]; then
        case $'\x1f'"$mounts"$'\x1f' in *$'\x1f'"${wanted%/}"$'\x1f'*) ;; *) continue ;; esac
      fi
      files=0; backups=0
      if [[ -n "$mounts" ]]; then
        files="$(printf '%s\n' "$mounts" | tr '\037' '\n' | while IFS= read -r mount; do find "$mount" -type f 2>/dev/null; done | wc -l | tr -d ' ')"
        backups="$(printf '%s\n' "$mounts" | tr '\037' '\n' | while IFS= read -r mount; do find "$mount/$folder" -type f 2>/dev/null; done | wc -l | tr -d ' ')"
      fi
      has_folder=0
      printf '%s\n' "$mounts" | tr '\037' '\n' | while IFS= read -r mount; do [[ -n "$mount" && -d "$mount/$folder" ]] && echo yes; done | grep -q yes && has_folder=1
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t-\t%s\n' "$disk" "${size:-0}" "${model:-USB drive}" "$(diskutil list "$disk" | awk 'NR > 3 && $NF ~ /s[0-9]+$/ {print $2}' | paste -sd, -)" "${mounts:--}" "$files" "$backups" "$has_folder"
    done
    return 0
  fi
  command -v python3 >/dev/null 2>&1 || die 'Python 3 is needed to list drives safely.' 4
  python3 -I "$script_dir/lib/usb_disks.py" "$@"
}

# Fields of a drive row: device, bytes, model, partitions, mounts, files,
# backup files, newest. Empty fields arrive as "-": read collapses
# consecutive tabs.
pick_row() {
  IFS=$'\t' read -r device bytes model parts mounts files backups newest has_folder <<< "$1"
  [[ "$mounts" != - ]] || mounts=''
  [[ "$newest" != - ]] || newest=''
}
summary() { pick_row "$1"; printf '%s  %s %s  [%s]  %s' "$device" "$(human_size "$bytes")" "$model" "$parts" \
  "$([[ "$files" == 0 ]] && printf 'empty' || printf '%s file(s)' "$files")"; }

# drive_rows: fill rows[] with the drives that may be erased: the one named
# with --drive, or every candidate. Erasing commands take one drive only.
drive_rows() {
  [[ "$all_drives" != true ]] || die "$action erases one drive at a time; --all cannot be used with it." 2
  (( ${#drives[@]} <= 1 )) || die "$action erases one drive at a time; name only one --drive." 2
  local row
  rows=()
  if (( ${#drives[@]} )); then
    row="$(prepare_candidates "${drives[0]}")" || exit 4
    [[ -n "$row" ]] || die "${drives[0]} is not a USB drive that can be erased." 4
    rows=("$row")
  else
    while IFS= read -r row; do [[ -z "$row" ]] || rows+=("$row"); done < <(prepare_candidates)
  fi
  (( ${#rows[@]} )) || die 'No USB drive found that could be erased. Internal disks and drives this system is using are never listed.' 4
  # Without a terminal there is no one to choose; say so before any download.
  (( ${#rows[@]} == 1 )) || [[ -t 0 ]] || die 'Several USB drives are plugged in. Name one with --drive DEVICE.' 2
}

# choose_drive QUESTION: pick one of rows[] (asking when there are several),
# then say what is on it and what would be lost. Sets the row fields and
# $warnings, the number of reasons to stop before erasing.
choose_drive() {
  local row
  if (( ${#rows[@]} > 1 )); then
    [[ -t 0 ]] || die 'Several USB drives are plugged in. Name one with --drive DEVICE.' 2
    printf 'More than one USB drive is plugged in:\n'
    local number=0 answer
    for row in "${rows[@]}"; do number=$((number + 1)); printf '  %s) %s\n' "$number" "$(summary "$row")"; done
    printf '%s which ONE? Type its number, or press Enter to cancel: ' "$1"
    IFS= read -r answer || answer=''
    [[ -n "$answer" ]] || die 'Cancelled; nothing was changed.' 0
    [[ "$answer" =~ ^[0-9]+$ && "$answer" -ge 1 && "$answer" -le ${#rows[@]} ]] || die "Not one of the listed numbers: $answer. Nothing was changed." 2
    row="${rows[$((answer - 1))]}"
  else
    row="${rows[0]}"
  fi
  pick_row "$row"

  # Say exactly what will be lost, loudest first.
  warnings=0
  printf '\nAbout to ERASE this drive:\n  %s\n  %s %s\n  Holds: %s\n' "$device" "$(human_size "$bytes")" "$model" "$parts"
  if [[ -n "$mounts" ]]; then
    printf '  Mounted at: %s\n' "$(printf '%s' "$mounts" | tr '\037' ',' | sed 's/,/, /g')"
  fi
  if [[ "$backups" != 0 ]]; then
    printf '\n  WARNING: this drive holds a BACKUP: %s file(s) in its %s folder' "$backups" "$folder"
    [[ -z "$newest" ]] || printf ', newest from %s' "$newest"
    printf '.\n  If it is your only other copy, keep it and use a different drive.\n'
    warnings=$((warnings + 1))
  fi
  if [[ "$parts" == *'(iso9660'* ]]; then
    # A written image is read-only: it holds nothing that is not in its ISO.
    printf '  It is an installer drive written from an image; nothing else is on it.\n'
  elif [[ "$files" != 0 ]]; then
    printf '\n  WARNING: %s file(s) on it will be destroyed. Top level:\n' "$files"
    printf '%s\n' "$mounts" | tr '\037' '\n' | while IFS= read -r mount; do
      [[ -n "$mount" ]] || continue
      ls -1A "$mount" 2>/dev/null | head -10 | sed 's/^/    /'
    done
    warnings=$((warnings + 1))
  elif [[ -z "$mounts" && "$parts" != 'no partitions' ]]; then
    printf '\n  WARNING: its contents could not be read here (encrypted, or a format this\n  system cannot open), so they cannot be shown. Erasing destroys them too.\n'
    warnings=$((warnings + 1))
  fi
  if (( bytes > 1000000000000 )); then
    printf '\n  WARNING: it is larger than 1 TB, which is more like an external hard drive\n  than a USB stick. Make sure it is not a drive you use for something else.\n'
    warnings=$((warnings + 1))
  fi
  if (( ! warnings )) && [[ "$parts" != *'(iso9660'* ]]; then
    if [[ "$has_folder" == 1 ]]; then
      printf '  It is empty apart from an empty %s folder, so it looks prepared already.\n' "$folder"
    else
      printf '  It is empty.\n'
    fi
  fi
}

# erase_consent: typed "erase", or --yes with --erase-ok (and --force when
# there are warnings). Exits without changing anything otherwise.
erase_consent() {
  if [[ "$assume_yes" == true ]]; then
    [[ "$erase_ok" == true ]] || die 'Stopped before erasing. Add --erase-ok to allow it with --yes.' 3
    (( warnings == 0 )) || [[ "$force" == true ]] || die 'Stopped: there are warnings above. Add --force as well to erase it anyway.' 3
  else
    [[ -t 0 ]] || die 'Not run from a terminal; nothing was erased.' 2
    local reply
    printf '\n  Type "erase" to erase %s, or press Enter to cancel: ' "$device"
    IFS= read -r reply || reply=''
    [[ "$reply" == erase ]] || die 'Cancelled; nothing was changed.' 0
  fi
}

prepare() {
  [[ "$label" =~ ^[A-Za-z0-9_-]{1,11}$ ]] || die "Label must be 1 to 11 letters, digits, - or _: $label" 2
  local rows=() device bytes model parts mounts files backups newest has_folder warnings
  drive_rows
  choose_drive 'Erase and prepare'
  printf '\n  It will become one exFAT partition labelled %s with an empty %s folder.\n  Everything on it now is permanently erased; this cannot be undone.\n' "$label" "$folder"
  erase_consent

  if [[ "$(uname -s)" == Darwin ]]; then
    diskutil unmountDisk "$device" >/dev/null || die "Could not unmount $device. Close any files open on it and try again." 1
    diskutil eraseDisk ExFAT "$label" GPT "$device" || die "Erasing $device failed." 1
    prepared="/Volumes/$label"
  else
    prepare_linux "$device"
  fi
  [[ -d "$prepared" && -w "$prepared" ]] || die "The drive was formatted but is not mounted where expected. Unplug it, plug it back in, and run: ./backup.sh status" 1
  mkdir -p "$prepared/$folder"
  printf '\nReady: %s is mounted at %s with an empty %s folder.\nNext: ./backup.sh save --drive "%s"\n' "$device" "$prepared" "$folder" "$prepared"
}

# sudo_once MESSAGE: ask for the sudo password once (never without a
# terminal) and set sudo_cmd for the commands that follow.
sudo_once() {
  if [[ -t 0 ]]; then sudo_cmd=(sudo); else sudo_cmd=(sudo -n); fi
  printf '\n%s (your sudo password may be asked for once).\n' "$1"
  "${sudo_cmd[@]}" -v || die 'Administrator rights are needed to erase a drive; nothing was changed.' 4
}

# unmount_disk DISK: unmount every partition; a busy one stops everything
# before any change.
unmount_disk() {
  local part
  lsblk -rno PATH,MOUNTPOINT "$1" 2>/dev/null | awk 'NF > 1 {print $1}' | while IFS= read -r part; do
    udisksctl unmount -b "$part" >/dev/null 2>&1 || "${sudo_cmd[@]}" umount "$part" ||
      { printf 'Could not unmount %s. Close any files open on it and try again.\n' "$part" >&2; exit 1; }
  done || die 'Nothing was erased.' 1
  if lsblk -rno MOUNTPOINT "$1" 2>/dev/null | grep -q .; then
    die "$1 is still mounted; nothing was erased." 1
  fi
}

# prepare_linux DISK: unmount, wipe, partition, format, and mount it again.
# Sets $prepared to the new mount point.
prepare_linux() {
  local disk="$1" part mount_line tries
  for tool in wipefs sfdisk mkfs.exfat udisksctl; do
    command -v "$tool" >/dev/null 2>&1 || die "$tool is needed to prepare drives (install exfatprogs, util-linux, and udisks2)." 4
  done
  sudo_once "Erasing $disk"
  unmount_disk "$disk"

  # wipefs reports re-reading the partition table even when that succeeds;
  # show its output only when it fails.
  # Wipe each old partition's filesystem signature first. A new partition
  # usually starts where the old one did, and a surviving signature lets the
  # desktop mount it again before it can be formatted.
  local wiped old_part
  for old_part in $(lsblk -rno PATH,TYPE "$disk" 2>/dev/null | awk '$2 == "part" {print $1}'); do
    wiped="$("${sudo_cmd[@]}" wipefs -a -q "$old_part" 2>&1)" || die "Wiping $old_part failed: $wiped" 1
  done
  wiped="$("${sudo_cmd[@]}" wipefs -a -q "$disk" 2>&1)" || die "Wiping $disk failed: $wiped" 1
  # One partition over the whole disk, GPT "Microsoft basic data" for exFAT.
  printf 'label: gpt\n,,EBD0A0A2-B9E5-4433-87C0-68B6B72699C7\n' |
    "${sudo_cmd[@]}" sfdisk -q --wipe always --wipe-partitions always "$disk" >/dev/null
  command -v udevadm >/dev/null 2>&1 && "${sudo_cmd[@]}" udevadm settle 2>/dev/null || true
  part=''
  for tries in 1 2 3 4 5 6 7 8 9 10; do
    part="$(lsblk -rno PATH,TYPE "$disk" 2>/dev/null | awk '$2 == "part" {print $1; exit}')"
    [[ -z "$part" ]] || break
    sleep 1
  done
  [[ -n "$part" ]] || die "The new partition on $disk did not appear. Unplug the drive, plug it back in, and run prepare again." 1
  # If the desktop mounted the new partition anyway, take it back first.
  for tries in 1 2 3 4 5; do
    [[ -n "$(lsblk -rno MOUNTPOINT "$part" 2>/dev/null)" ]] || break
    udisksctl unmount -b "$part" >/dev/null 2>&1 || "${sudo_cmd[@]}" umount "$part" 2>/dev/null || true
    sleep 1
  done
  [[ -z "$(lsblk -rno MOUNTPOINT "$part" 2>/dev/null)" ]] || die "$part was mounted again and could not be unmounted; it was not formatted. Run prepare again." 1
  local formatted
  formatted="$("${sudo_cmd[@]}" mkfs.exfat -L "$label" "$part" 2>&1)" || die "Formatting $part failed: $formatted" 1
  command -v udevadm >/dev/null 2>&1 && "${sudo_cmd[@]}" udevadm settle 2>/dev/null || true

  # The desktop usually mounts the new partition by itself, a moment after it
  # appears. Give it a few seconds, then mount it as this user; if the desktop
  # wins that race, udisks says where it is already mounted.
  mounted_at() { lsblk -rno MOUNTPOINT "$part" 2>/dev/null | head -1 | sed 's/\\x20/ /g'; }
  prepared=''
  for tries in $(seq "${SETUPDOTS_MOUNT_WAIT:-5}"); do
    prepared="$(mounted_at)"
    [[ -z "$prepared" ]] || break
    sleep 1
  done
  if [[ -z "$prepared" ]]; then
    if mount_line="$(udisksctl mount -b "$part" 2>&1)"; then
      prepared="$(printf '%s\n' "$mount_line" | sed -n 's/^Mounted .* at \(.*\)$/\1/p' | sed 's/\.$//')"
    else
      prepared="$(printf '%s\n' "$mount_line" | sed -n "s/.*already mounted at \`\(.*\)'.*/\1/p")"
    fi
    [[ -n "$prepared" ]] || prepared="$(mounted_at)"
    [[ -n "$prepared" ]] || die "Formatted, but could not mount $part: $mount_line" 1
  fi
  printf 'Formatted %s as exFAT, labelled %s.\n' "$part" "$label"
}

# ------------------------------------------------------------ write-image
# Erase one USB drive and write a bootable image (an ISO) to it, byte for
# byte. Without --image it uses the newest Omarchy ISO in ~/Downloads, or
# offers to download the latest from omarchy.org. The image is checked
# against its published SHA-256 before anything is erased, and the drive is
# read back and compared after writing.

downloads_dir="${SETUPDOTS_DOWNLOADS_DIR:-$HOME/Downloads}"
omarchy_site=https://omarchy.org/
omarchy_isos=https://iso.omarchy.org

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}
file_bytes() { wc -c < "$1" | tr -d ' '; }

# image_label FILE: an ISO's volume name (such as OMARCHY_202608), or nothing.
image_label() {
  [[ "$(dd if="$1" bs=1 skip=32769 count=5 2>/dev/null)" == CD001 ]] || return 0
  dd if="$1" bs=1 skip=32808 count=32 2>/dev/null | tr -d '\000' | sed 's/ *$//'
}

# latest_omarchy_url: the x86 ISO omarchy.org links to now, or nothing when
# it cannot be reached. ISOs for x86 PCs; ARM ones need --image.
latest_omarchy_url() {
  command -v curl >/dev/null 2>&1 || return 0
  curl -fsSL --max-time 20 "$omarchy_site" 2>/dev/null |
    grep -oE "${omarchy_isos//./\\.}/omarchy-[0-9][0-9A-Za-z.]*-x86\\.iso" | head -1 || true
}

newest_local_omarchy() {
  [[ -d "$downloads_dir" ]] || return 0
  ls -1 "$downloads_dir" 2>/dev/null | grep -E '^omarchy-[0-9][0-9A-Za-z.]*-x86\.iso$' | sort -V | tail -1 |
    while IFS= read -r name; do printf '%s/%s\n' "$downloads_dir" "$name"; done || true
}

# download URL: save URL and its .sha256 into ~/Downloads, resuming a partial
# download. Prints the saved path.
download() {
  local url="$1" name
  name="${url##*/}"
  command -v curl >/dev/null 2>&1 || die 'curl is needed to download an image.' 4
  mkdir -p "$downloads_dir"
  printf 'Downloading %s to %s\n' "$name" "$downloads_dir" >&2
  curl -fL --progress-bar -C - -o "$downloads_dir/$name.part" "$url" >&2 ||
    die "The download failed; run write-image again to resume it." 1
  mv "$downloads_dir/$name.part" "$downloads_dir/$name"
  curl -fsSL --max-time 30 -o "$downloads_dir/$name.sha256" "$url.sha256" 2>/dev/null || rm -f "$downloads_dir/$name.sha256"
  printf '%s/%s\n' "$downloads_dir" "$name"
}

# pick_image: set $image from --image, ~/Downloads, or a download.
pick_image() {
  if [[ -n "$image" ]]; then
    [[ -f "$image" ]] || die "No such image: $image" 4
    return 0
  fi
  local here latest
  here="$(newest_local_omarchy)"
  latest="$(latest_omarchy_url)"
  if [[ -n "$latest" && "${here##*/}" != "${latest##*/}" ]]; then
    if [[ -n "$here" ]]; then
      printf 'A newer Omarchy image is available: %s (you have %s).\n' "${latest##*/}" "${here##*/}"
    else
      printf 'No Omarchy image in %s. The latest is %s.\n' "$downloads_dir" "${latest##*/}"
    fi
    local answer=n
    if [[ "$assume_yes" == true ]]; then answer=y
    elif [[ -t 0 ]]; then printf 'Download it now? [y/N] '; IFS= read -r answer || answer=n; fi
    if [[ "$answer" == y || "$answer" == Y || "$answer" == yes ]]; then
      image="$(download "$latest")" || exit $?
      return 0
    fi
    [[ -n "$here" ]] || die 'Nothing was written. Download an image, or name one with --image FILE.' 0
    printf 'Using %s.\n' "${here##*/}"
  elif [[ -z "$here" ]]; then
    die "No Omarchy image in $downloads_dir, and $omarchy_site could not be reached. Download one, or name one with --image FILE." 4
  fi
  image="$here"
}

# check_image: compare $image with its SHA-256, from FILE.sha256 beside it or,
# for an Omarchy ISO, from iso.omarchy.org. Exits on a mismatch; adds a
# warning when there is nothing to compare with.
check_image() {
  local name expected='' actual
  name="${image##*/}"
  if [[ -f "$image.sha256" ]]; then
    expected="$(awk 'NR == 1 {print $1}' "$image.sha256")"
  elif [[ "$name" == omarchy-*.iso ]] && command -v curl >/dev/null 2>&1; then
    expected="$(curl -fsSL --max-time 30 "$omarchy_isos/$name.sha256" 2>/dev/null | awk 'NR == 1 {print $1}')" || expected=''
  fi
  if [[ -z "$expected" ]]; then
    printf '\n  WARNING: no published checksum was found for %s, so it cannot be\n  checked. Write it only if you trust where it came from.\n' "$name"
    image_warnings=1
    return 0
  fi
  printf 'Checking %s against its published SHA-256...\n' "$name"
  actual="$(sha256_of "$image")"
  [[ "$actual" == "$expected" ]] || die "$name does not match its published SHA-256, so it is damaged or not the real file. Delete it and download it again; nothing was written." 3
  printf '  It matches.\n'
}

write_image() {
  local rows=() device bytes model parts mounts files backups newest has_folder warnings
  local image_warnings=0 image_bytes vol
  drive_rows   # first, so a missing drive is found before any download
  pick_image
  check_image
  image_bytes="$(file_bytes "$image")"
  vol="$(image_label "$image")"
  choose_drive 'Erase and write the image to'
  warnings=$((warnings + image_warnings))
  (( image_bytes <= bytes )) || die "${image##*/} ($(human_size "$image_bytes")) does not fit on $device ($(human_size "$bytes")). Nothing was written." 1
  if [[ -n "$vol" && "$parts" == *"$vol (iso9660"* ]]; then
    printf '  It already holds an image named %s, probably this one; write it again\n  only if that copy does not boot.\n' "$vol"
  fi
  printf '\n  It will hold only %s (%s); the rest of the drive stays unused.\n  Everything on it now is permanently erased; this cannot be undone.\n' "${image##*/}" "$(human_size "$image_bytes")"
  erase_consent

  if [[ "$(uname -s)" == Darwin ]]; then
    diskutil unmountDisk "$device" >/dev/null || die "Could not unmount $device. Close any files open on it and try again." 1
    sudo_once "Writing to $device"
    printf 'Writing; this takes a few minutes (press Ctrl-T to see progress).\n'
    "${sudo_cmd[@]}" dd if="$image" of="${device/disk/rdisk}" bs=4m || die "Writing to $device failed; the drive is not usable. Run write-image again." 1
    sync
  else
    local tool wiped
    for tool in dd wipefs; do
      command -v "$tool" >/dev/null 2>&1 || die "$tool is needed to write an image (install coreutils and util-linux)." 4
    done
    sudo_once "Writing to $device"
    unmount_disk "$device"
    # Remove the old partition tables, including the copy GPT keeps at the
    # end of the drive, which the image does not overwrite.
    wiped="$("${sudo_cmd[@]}" wipefs -a -q "$device" 2>&1)" || die "Wiping $device failed: $wiped" 1
    printf 'Writing %s to %s; this takes a few minutes.\n' "${image##*/}" "$device"
    "${sudo_cmd[@]}" dd if="$image" of="$device" bs=4M conv=fsync oflag=direct status=progress ||
      die "Writing to $device failed; the drive is not usable. Run write-image again." 1
    sync
    command -v udevadm >/dev/null 2>&1 && "${sudo_cmd[@]}" udevadm settle 2>/dev/null || true
  fi

  printf 'Reading it back to check it...\n'
  "${sudo_cmd[@]}" head -c "$image_bytes" "$device" | cmp -s - "$image" ||
    die "What was read back from $device differs from ${image##*/}. The drive may be failing; try write-image again or use another drive." 1

  # The desktop may have mounted the new partitions; release the drive.
  if [[ "$(uname -s)" == Darwin ]]; then
    diskutil eject "$device" >/dev/null 2>&1 || true
  else
    lsblk -rno PATH,MOUNTPOINT "$device" 2>/dev/null | awk 'NF > 1 {print $1}' | while IFS= read -r part; do
      udisksctl unmount -b "$part" >/dev/null 2>&1 || true
    done
    command -v udisksctl >/dev/null 2>&1 && udisksctl power-off -b "$device" >/dev/null 2>&1 || true
  fi
  printf '\nReady: %s holds %s and matches it. Unplug it, then boot\nthe new machine from it. After installing, clone setupdots and run\n./backup.sh restore and ./backup.sh apply.\n' "$device" "${image##*/}"
}

# ---------------------------------------------------------------- collect
# Gather things that live on this machine, but in no Git repository, into
# ~/Backups so the next save carries them. Reads sources; writes only inside
# ~/Backups; replaces only files it generated itself.
collect() {
  local source="${SETUPDOTS_COLLECT_HOME:-$HOME}" machine today out count
  machine="$(machine_kind)"
  today="$(date +%Y-%m-%d)"
  mkdir -p "$home_dir"
  printf 'Collecting from this machine (%s) into %s\n' "$machine" "$home_dir"

  # Browser bookmarks and extension lists, one set per browser profile.
  printf '\nBrowser\n'
  count=0
  local browser profile label
  for browser in chromium google-chrome brave-browser; do
    for profile in "$(browser_base "$browser")"/Default "$(browser_base "$browser")"/Profile*; do
      [[ -f "$profile/Bookmarks" || -d "$profile/Extensions" ]] || continue
      label="$browser-$(basename "$profile" | tr 'A-Z ' 'a-z-')"
      if command -v python3 >/dev/null 2>&1; then
        python3 -I "$script_dir/lib/collect_browser.py" "$profile" "$home_dir/Browser" "$label" | sed 's/^/  /'
        # The browser's own file as well, so apply can restore it exactly.
        [[ ! -f "$profile/Bookmarks" ]] || cp -p "$profile/Bookmarks" "$home_dir/Browser/bookmarks-$label.json"
      else
        mkdir -p "$home_dir/Browser"
        cp -p "$profile/Bookmarks" "$home_dir/Browser/bookmarks-$label.json" 2>/dev/null && printf '  bookmarks-%s.json (raw copy; Python 3 is needed for an importable file)\n' "$label"
      fi
      count=$((count + 1))
    done
  done
  (( count )) || printf '  No Chromium, Chrome, or Brave profile found.\n'

  # Machines of one kind are kept identical, so these are stored per kind
  # (omarchy, macos, linux), not per machine name.
  out="$home_dir/Machines/$machine"
  mkdir -p "$out"

  # Repositories: where each one is and where to clone it from again.
  printf '\nRepositories\n'
  {
    printf '# Git repositories on %s machines as of %s: folder, remote URL, branch.\n' "$machine" "$today"
    if [[ -d "$source/Projects" ]]; then
      find "$source/Projects" -maxdepth 5 -name .git -prune 2>/dev/null | sort | while IFS= read -r git_dir; do
        repo="${git_dir%/.git}"
        printf '%s\t%s\t%s\n' "~${repo#"$source"}" \
          "$(git -C "$repo" config --get remote.origin.url 2>/dev/null || printf '(no remote)')" \
          "$(git -C "$repo" symbolic-ref --short -q HEAD 2>/dev/null || printf '(detached)')"
      done
    fi
  } > "$out/repositories.tsv"
  printf '  repositories.tsv: %s repositories\n' "$(grep -vc '^#' "$out/repositories.tsv" || true)"

  # Git identity: the name and e-mail this machine commits with, and the
  # identity files the main config includes. Values stay here, never in a repo.
  printf '\nGit identity\n'
  {
    printf '# Git identity on %s machines as of %s.\n' "$machine" "$today"
    printf 'user.name\t%s\n' "$(git config --global --get user.name 2>/dev/null || true)"
    printf 'user.email\t%s\n' "$(git config --global --get user.email 2>/dev/null || true)"
  } > "$out/git-identity.txt"
  printf '  git-identity.txt\n'
  local identity
  for identity in "$source"/.gitconfig.home "$source"/.gitconfig.work "$source"/.gitconfig-home "$source"/.gitconfig-work; do
    [[ -f "$identity" ]] || continue
    cp -p "$identity" "$out/$(basename "$identity" | sed 's/^\.//')"
    printf '  %s\n' "$(basename "$identity" | sed 's/^\.//')"
  done

  # SSH: settings only. Keys are not saved: each machine makes its own.
  printf '\nSSH\n'
  if [[ -d "$source/.ssh" ]]; then
    mkdir -p "$out/ssh"
    local item copied=0
    for item in "$source/.ssh/config" "$source/.ssh/known_hosts"; do
      [[ -f "$item" ]] || continue
      cp -p "$item" "$out/ssh/"
      copied=$((copied + 1))
    done
    # Keys saved by an earlier version of this script are removed.
    rm -f -- "$out"/ssh/id_* 2>/dev/null || true
    printf '  %s file(s): config and known hosts. Keys are not saved; make a new one per machine.\n' "$copied"
  else
    printf '  No ~/.ssh folder.\n'
  fi

  # Fonts installed by hand for this user.
  printf '\nFonts\n'
  if [[ -d "$source/.local/share/fonts" ]] && find "$source/.local/share/fonts" -type f 2>/dev/null | grep -q .; then
    mkdir -p "$home_dir/Fonts"
    rsync -rt "$source/.local/share/fonts/" "$home_dir/Fonts/"
    printf '  Fonts/: %s file(s)\n' "$(find "$home_dir/Fonts" -type f | wc -l | tr -d ' ')"
  else
    printf '  No fonts installed by hand (~/.local/share/fonts is empty or missing).\n'
  fi

  # Keyboard: firmware files downloaded from the layout tool.
  printf '\nKeyboard\n'
  count=0
  local firmware
  for firmware in "$source"/Downloads/*voyager*.bin "$source"/Downloads/*zsa*.bin "$source"/Downloads/*ergodox*.bin "$source"/Downloads/*moonlander*.bin; do
    [[ -f "$firmware" ]] || continue
    mkdir -p "$home_dir/Keyboard/firmware"
    cp -p "$firmware" "$home_dir/Keyboard/firmware/"
    count=$((count + 1))
  done
  printf '  %s firmware file(s) copied from ~/Downloads\n' "$count"
  if [[ ! -f "$home_dir/Keyboard/layout.txt" ]]; then
    mkdir -p "$home_dir/Keyboard"
    printf '%s\n' '# Your keyboard layout: paste the link to it on the layout tool here.' \
      '# collect never overwrites this file.' > "$home_dir/Keyboard/layout.txt"
    printf '  Keyboard/layout.txt created; put your layout link in it.\n'
  fi

  # A page to read first on a new machine.
  local origin
  origin="$(git -C "$script_dir" config --get remote.origin.url 2>/dev/null || true)"
  cat > "$home_dir/START-HERE.md" <<START
# Set up a fresh Omarchy desktop with the full build

Start after installing Omarchy and signing in to the desktop. Keep the backup
USB drive handy. Setupdots refreshes this guide when you run \`./backup.sh collect\`.

1. Install Git, and on Linux make sure you are in a terminal on the desktop.
2. Create an SSH key for this machine. The second command prints the public
   key to add to your GitHub account.

       ssh-keygen -t ed25519
       cat ~/.ssh/id_ed25519.pub

   Paste that line at https://github.com/settings/keys. Check that GitHub's
   greeting names your account.

       ssh -T git@github.com

3. Create the projects directory, download Setupdots into it, then enter
   the checkout. Run the remaining setup and backup commands from there.

       mkdir -p ~/Projects/home
       git clone ${origin:-<your setupdots repository URL>} ~/Projects/home/setupdots
       cd ~/Projects/home/setupdots

4. For a fresh Omarchy installation, update the system from a desktop terminal.

       ./prepare-system.sh

   Complete any requested restart, return to the checkout and install the
   full build. This installs Appdots for your applications and shell, then
   Hyprdots for your personal desktop and keyboard shortcuts.
   Appdots installs zsh and sets it as your login shell using the build's
   sudo authorization. The new shell takes effect at your next login.

       cd ~/Projects/home/setupdots
       ./install.sh omarchy-full --system-ready

   If you also want the Purple Jellyfish theme and gapless windows on first
   setup, add \`--initialize\` to that install command. Wait for
   **Installation complete**. If it reports **Installation incomplete**,
   use the recovery steps at the end of this guide.

   On macOS or another Linux distribution, run \`./install.sh list\` and
   install a listed build, for example \`./install.sh homelab-lite\`.

5. **Restore from USB to this machine.** Plug in the backup drive. This
   command previews the copy, then copies new or updated files from the
   drive's \`Backups/\` folder into \`~/Backups/\` under your home directory.

       ./backup.sh restore

6. **Apply the local backup to your applications.** Once the copy finishes,
   you can eject the USB drive. Quit Google Chrome, Chromium, and their web
   apps. This command reads \`~/Backups/\`, replaces local browser bookmarks
   with the saved ones, installs saved user fonts, and fills in missing Git
   identity and SSH settings. Hyprdots supplies the desktop bindings in step 4.

       ./backup.sh apply

   On Omarchy, a single default-profile backup from Chromium or Google Chrome
   supplies the local bookmarks for both browsers. When both have a saved
   default profile, each gets its own. Open each browser and press Ctrl+Shift+O
   to check its bookmarks.

   For encrypted local bookmarks, or to import by hand into another profile,
   open the destination profile, press Ctrl+Shift+O and
   choose **Import bookmarks** from the bookmark manager's menu. Select the
   matching HTML export in \`~/Backups/Browser/\` (for example,
   \`bookmarks-chromium-default.html\`). The same file works in both browsers.
   Import once per profile that needs it. Importing adds to existing bookmarks.

7. Open KeePassXC and choose \`~/Backups/Passwords/Database.kdbx\`.

What is in this folder:

- \`Passwords/\`: the KeePassXC database (encrypted by KeePassXC).
- \`Browser/\`: bookmarks to import and a list of extensions to reinstall.
- \`Machines/<kind>/\`: per kind of machine (omarchy, macos, linux), the
  repositories and where to clone them from, the Git identity, and the SSH
  settings. SSH keys are not kept: step 2 makes a new one.
- \`Fonts/\`, \`Keyboard/\`, \`Documents/\`, \`Pictures/\`, \`Resume/\`, \`Installers/\`.

## Finish or refresh the Omarchy desktop

Run these commands in a terminal inside the signed-in Omarchy desktop.

**If installation was incomplete:** open the \`output.log\` path printed by
the installer and look for the first failed stage. If Hyprdots says
**blocked by appdots**, look earlier in the log for the Appdots failure.
After correcting the reported problem, retry the full build from the checkout
(with \`--initialize\` if you chose it above). Setupdots rechecks the login
shell through Appdots and installs the components that were blocked.

    cd ~/Projects/home/setupdots
    ./install.sh omarchy-full --system-ready

**After a completed install:** the installer already loads your settings.
To reapply them after an edit or when the desktop looks stale, run these
commands in order. Open a new terminal afterward to load your shell settings.

    ~/Projects/home/appdots/sync.sh     # Relink the selected application and shell configs.
    ~/Projects/home/hyprdots/sync.sh    # Relink the desktop configs and reload Hyprland and the Omarchy shell.

**Check the opacity shortcut.** Reload Hyprland's Lua config, check for
configuration errors, and look for the personal binding in the running session.

    hyprctl reload
    hyprctl configerrors
    hyprctl binds | grep -F 'Cycle visual mode'

A clean config prints no errors. The last command should print the binding
description. Press **Super+Backspace** to cycle through transparent, blurred,
and opaque windows. To check the installation across all selected repositories,
run the read-only doctor from Setupdots.

    ~/Projects/home/setupdots/doctor.sh
START
  printf '\nSTART-HERE.md written.\n\nNext: ./backup.sh save\n'
}

if [[ "$action" == collect ]]; then
  collect
  exit 0
fi
if [[ "$action" == apply ]]; then
  apply
  exit 0
fi
if [[ "$action" == prepare ]]; then
  prepare
  exit 0
fi
if [[ "$action" == write-image ]]; then
  write_image
  exit 0
fi
if (( ${#drives[@]} == 0 )); then
  while IFS= read -r drive; do
    [[ -z "$drive" ]] || drives+=("${drive%/}")
  done < <(detect_drives)
fi
(( ${#drives[@]} )) || die 'No USB drive found. Plug one in and wait for it to mount, or name it with --drive PATH.' 4
for drive in "${drives[@]}"; do
  [[ -d "$drive" ]] || die "Not a mounted drive: $drive" 4
done

describe() { # DRIVE: size, free space, whether it can be written, and whether it holds a Backups folder
  local space
  space="$(df -h "$1" 2>/dev/null | awk 'NR == 2 {print $2 " total, " $4 " free"}')"
  printf '%s  (%s; %s%s)' "$1" "${space:-size unknown}" \
    "$([[ -d "$1/$folder" ]] && printf 'has a %s folder' "$folder" || printf 'no %s folder yet' "$folder")" \
    "$([[ -w "$1" ]] || printf '; READ-ONLY, cannot be saved to')"
}

# Saving needs a drive that can be written. Installer media and locked cards
# mount read-only; leave them out so they cannot be chosen by mistake.
if [[ "$action" == save ]]; then
  usable=()
  for drive in "${drives[@]}"; do
    if [[ -w "$drive" ]]; then
      usable+=("$drive")
    else
      printf 'Skipping %s: it is read-only (an installer disc or a locked card?).\n' "$drive"
    fi
  done
  (( ${#usable[@]} )) || die 'No drive here can be written to, so nothing was saved.' 4
  drives=("${usable[@]}")
fi

# Several drives and none named: list them and let the user pick by number, so
# nothing is written to a drive that merely happens to be plugged in.
choose=false
if [[ "$action" != status && "$named" != true && ${#drives[@]} -gt 1 ]]; then
  choose=true
  [[ "$action" != save || "$all_drives" != true ]] || choose=false
fi
if [[ "$choose" == true ]]; then
  [[ -t 0 ]] || die 'Several drives are plugged in. Name one with --drive PATH (or use save --all).' 2
  printf 'More than one drive is plugged in:\n'
  number=0
  for drive in "${drives[@]}"; do
    number=$((number + 1))
    printf '  %s) %s\n' "$number" "$(describe "$drive")"
  done
  if [[ "$action" == save ]]; then
    printf 'Save to which? Type numbers separated by spaces, "a" for all, or press Enter to cancel: '
  else
    printf 'Restore from which? Type one number, or press Enter to cancel: '
  fi
  IFS= read -r answer || answer=''
  [[ -n "$answer" ]] || die 'Cancelled; nothing was copied.' 0
  chosen=()
  if [[ "$action" == save && ( "$answer" == a || "$answer" == A ) ]]; then
    chosen=("${drives[@]}")
  else
    old_ifs="$IFS"; IFS=' ,'
    for pick in $answer; do
      IFS="$old_ifs"
      [[ "$pick" =~ ^[0-9]+$ && "$pick" -ge 1 && "$pick" -le ${#drives[@]} ]] || die "Not one of the listed numbers: $pick. Nothing was copied." 2
      chosen+=("${drives[$((pick - 1))]}")
      IFS=' ,'
    done
    IFS="$old_ifs"
  fi
  (( ${#chosen[@]} )) || die 'Cancelled; nothing was copied.' 0
  drives=("${chosen[@]}")
fi

# FAT and exFAT drives store no owners or permissions and keep times to two
# seconds, so compare by size and time with that tolerance. --update never
# replaces a file with an older copy, in either direction.
copy_options=(-rt --update --modify-window=2)

# changes FROM TO: how many files a copy would add or update.
changes() { rsync "${copy_options[@]}" -n --out-format='%n' "$1/" "$2/" 2>/dev/null | grep -vc '/$' || true; }
# newer_in A B: how many files exist in both but are newer in A than in B.
newer_in() {
  [[ -d "$1" && -d "$2" ]] || { echo 0; return; }
  rsync "${copy_options[@]}" -n --existing --out-format='%n' "$1/" "$2/" 2>/dev/null | grep -vc '/$' || true
}
# only_in A B: how many files exist in A but not in B.
only_in() { [[ -d "$1" ]] || { echo 0; return; }; rsync -rn --ignore-existing --out-format='%n' "$1/" "$2/" 2>/dev/null | grep -vc '/$' || true; }


# remove_extras FROM TO: the --mirror step. Delete files that exist only in TO,
# after listing them and a separate confirmation. Never runs before the copy.
remove_extras() {
  local from="$1" to="$2" extra total kept reply
  [[ -d "$to" ]] || return 0
  extra="$(only_in "$to" "$from")"
  if [[ "$extra" == 0 ]]; then
    printf '  Mirror: nothing extra at the destination.\n'
    return 0
  fi
  kept="$(find "$from" -type f 2>/dev/null | wc -l | tr -d ' ')"
  total="$(find "$to" -type f 2>/dev/null | wc -l | tr -d ' ')"
  if (( kept == 0 )); then
    printf '  Mirror refused: the source is empty, so everything at the destination would be deleted.\n'
    return 3
  fi
  if (( extra * 2 > total )); then
    printf '  Mirror refused: it would delete most of the destination (%s of %s files).\n' "$extra" "$total"
    printf '  That usually means the wrong direction or the wrong drive. Nothing was deleted.\n'
    return 3
  fi
  printf '\n  MIRROR: %s file(s) exist only at the destination and will be DELETED from\n  %s\n' "$extra" "$to"
  rsync -rn --ignore-existing --out-format='    delete: %n' "$to/" "$from/" 2>/dev/null | awk '!/\/$/ && ++shown <= 20' || true
  [[ "$extra" -le 20 ]] || printf '    ... and %s more\n' "$((extra - 20))"
  printf '  This cannot be undone: these drives have no recycle bin.\n'
  if [[ "$assume_yes" == true ]]; then
    [[ "$delete_ok" == true ]] || { printf '  Stopped before deleting. Add --delete-extras to allow it.\n'; return 3; }
  elif [[ -t 0 ]]; then
    printf '  Type "delete" to remove them, or press Enter to keep them: '
    IFS= read -r reply || reply=''
    [[ "$reply" == delete ]] || { printf '  Kept; nothing was deleted.\n'; return 0; }
  else
    die 'Not run from a terminal; nothing was deleted.' 3
  fi
  # Deletes what the source lacks and transfers nothing.
  rsync -r --delete --existing --ignore-existing "$from/" "$to/"
  printf '  Removed %s file(s).\n' "$extra"
}

copy() { # FROM TO LABEL OTHER-DIRECTION
  local from="$1" to="$2" pending extra newer
  pending="$(changes "$from" "$to")"
  extra="$(only_in "$to" "$from")"
  newer="$(newer_in "$to" "$from")"
  printf '%s\n  to copy: %s file(s)\n  only at the destination%s: %s file(s)\n' "$3" "$pending" \
    "$([[ "$mirror" == true ]] && printf ', to be removed by --mirror' || printf ', left alone')" "$extra"
  if [[ "$newer" != 0 ]]; then
    # The destination is ahead for these files: this is likely the wrong direction.
    printf '\n  WARNING: %s file(s) at the destination are NEWER than the copies you are about to send.\n' "$newer"
    printf '  They will be kept as they are, but this usually means you meant to go the other way\n'
    printf '  (%s).\n' "$4"
    rsync "${copy_options[@]}" -n --existing --out-format='    newer there: %n' "$to/" "$from/" 2>/dev/null | awk '!/\/$/ && ++shown <= 10' || true
    if [[ "$assume_yes" == true ]]; then
      [[ "$force" == true ]] || { printf '  Stopped. Add --force to go ahead anyway.\n'; return 3; }
    elif [[ -t 0 ]]; then
      local reply
      printf '  Continue in this direction anyway? [y/N] '
      IFS= read -r reply || reply=''
      [[ "$reply" == y || "$reply" == Y || "$reply" == yes ]] || { printf '  Stopped; nothing was copied.\n'; return 3; }
    else
      die 'Not run from a terminal; the destination looks newer. Nothing was copied.' 3
    fi
  fi
  if [[ "$pending" == 0 ]]; then
    printf '  Already up to date.\n'
    [[ "$mirror" != true ]] || remove_extras "$from" "$to"
    return
  fi
  rsync "${copy_options[@]}" -n --out-format='    %n' "$from/" "$to/" 2>/dev/null | awk '!/\/$/ && ++shown <= 10' || true
  [[ "$pending" -le 10 ]] || printf '    ... and %s more\n' "$((pending - 10))"
  # Refuse before copying if the destination cannot hold it.
  local needed available
  needed="$(rsync "${copy_options[@]}" -n --stats "$from/" "$to/" 2>/dev/null | awk -F: '/Total transferred file size/ {gsub(/[^0-9]/, "", $2); print $2}' || true)"
  local existing="$to"
  while [[ ! -e "$existing" && "$existing" != / ]]; do existing="$(dirname "$existing")"; done
  available="$(df -Pk "$existing" 2>/dev/null | awk 'NR == 2 {print $4 * 1024}' || true)"
  if [[ -n "$needed" && -n "$available" ]] && (( needed > available )); then
    printf '  Not enough room: %s MB to copy, %s MB free. Nothing was copied here.\n' "$((needed / 1048576))" "$((available / 1048576))"
    return 1
  fi
  confirm '  Copy these now?' || { printf '  Skipped.\n'; return 0; }
  mkdir -p "$to"   # only now: a refused or declined copy leaves the destination untouched
  rsync "${copy_options[@]}" "$from/" "$to/"
  printf '  Done.\n'
  # Only after the copy has succeeded are extras removed.
  [[ "$mirror" != true ]] || remove_extras "$from" "$to"
}

case "$action" in
  status)
    printf 'Your folder: %s%s\n' "$home_dir" "$([[ -d "$home_dir" ]] || printf ' (does not exist yet)')"
    for drive in "${drives[@]}"; do
      printf '\nDrive: %s\n' "$(describe "$drive")"
      if [[ ! -d "$drive/$folder" ]]; then
        printf '  No %s folder on this drive yet.\n' "$folder"
        continue
      fi
      if [[ -d "$home_dir" ]]; then
        printf '  newer or missing on the drive (save would copy): %s file(s)\n' "$(changes "$home_dir" "$drive/$folder")"
        printf '  newer or missing here (restore would copy):      %s file(s)\n' "$(changes "$drive/$folder" "$home_dir")"
      else
        printf '  restore would copy everything on the drive.\n'
      fi
    done ;;
  save)
    [[ -d "$home_dir" ]] || die "Nothing to save: $home_dir does not exist." 4
    failed=0
    for drive in "${drives[@]}"; do
      copy "$home_dir" "$drive/$folder" "Save to $drive" "./backup.sh restore" || failed=$?
    done
    exit "$failed" ;;
  restore)
    (( ${#drives[@]} == 1 )) || die 'Restore copies from one drive at a time. Choose a single drive.' 2
    [[ -d "${drives[0]}/$folder" ]] || die "No $folder folder on ${drives[0]}." 4
    copy "${drives[0]}/$folder" "$home_dir" "Restore from ${drives[0]}" "./backup.sh save" ;;
esac
