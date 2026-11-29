#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# Copy your private ~/Backups folder to and from USB drives.
#
#   ./backups.sh status              show the drives found and what differs
#   ./backups.sh save                copy ~/Backups to a USB drive
#   ./backups.sh restore             copy a USB drive's Backups folder to ~/Backups
#
#   --drive PATH   use this mounted drive (repeatable); otherwise drives are detected
#   --all          save to every detected drive without choosing
#   --yes          do not ask before copying
#   --force        with --yes, also go ahead when the destination looks newer
#   --mirror       after copying, delete files that exist only at the destination
#   --delete-extras   with --yes and --mirror, allow that deletion without asking
#
# With one drive plugged in, it is used. With several, they are listed and you
# choose by number. Only mounted storage drives are ever listed; a webcam,
# keyboard, or other USB device has no storage to mount and never appears.
#
# If the side you are copying TO holds newer versions of some files, you are
# probably going the wrong way: a warning names how many and asks again.
#
# Each drive holds the files in a folder named Backups at its top level. Both
# directions only add files and replace older copies with newer ones: a newer
# file is never overwritten by an older one, and a preview is shown before
# anything is copied. Nothing is ever deleted unless you add --mirror.
#
# --mirror makes the destination identical to the source. It copies first,
# then lists the files that exist only at the destination and deletes them
# after a separate confirmation (type "delete"). It refuses if the source is
# empty or if most of the destination would be removed. Deletion is permanent.
#
# This is a manual command; ./install.sh never runs it. Nothing from ~/Backups
# is ever written into this repository. Written for Bash 3.2 for macOS too.

home_dir="${SETUPDOTS_BACKUPS_DIR:-$HOME/Backups}"
folder=Backups

usage() { sed -n '4,35p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }
die() { printf '%s\n' "$*" >&2; exit "${2:-1}"; }
command -v rsync >/dev/null 2>&1 || die 'rsync is required.' 4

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
drives=()
assume_yes=false
all_drives=false
named=false
force=false
mirror=false
delete_ok=false
while (($#)); do
  case "$1" in
    --drive) [[ $# -ge 2 ]] || die 'Missing value for --drive' 2; drives+=("${2%/}"); named=true; shift ;;
    --all) all_drives=true ;;
    --yes) assume_yes=true ;;
    --force) force=true ;;
    --mirror) mirror=true ;;
    --delete-extras) delete_ok=true ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done
case "$action" in
  status|save|restore) ;;
  ''|help|-h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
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

confirm() {
  [[ "$assume_yes" != true ]] || return 0
  [[ -t 0 ]] || die 'Not run from a terminal; add --yes to copy without asking.' 2
  local answer
  printf '%s [y/N] ' "$1"
  IFS= read -r answer || return 1
  [[ "$answer" == y || "$answer" == Y || "$answer" == yes ]]
}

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
      copy "$home_dir" "$drive/$folder" "Save to $drive" "./backups.sh restore" || failed=$?
    done
    exit "$failed" ;;
  restore)
    (( ${#drives[@]} == 1 )) || die 'Restore copies from one drive at a time. Choose a single drive.' 2
    [[ -d "${drives[0]}/$folder" ]] || die "No $folder folder on ${drives[0]}." 4
    copy "${drives[0]}/$folder" "$home_dir" "Restore from ${drives[0]}" "./backups.sh save" ;;
esac
