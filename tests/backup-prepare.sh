#!/usr/bin/env bash
# backup.sh prepare: lists only USB drives that are safe to erase, warns about
# what is on them, needs explicit consent, and formats the chosen one. Every
# disk tool is a stand-in; no real device is touched.
set -euo pipefail
IFS=$'\n\t'

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fx="$(mktemp -d)"
trap 'rm -rf -- "$fx"' EXIT
fail() { printf 'FAIL: %s\n' "$1" >&2; [[ ! -f "$fx/output" ]] || sed 's/^/  | /' "$fx/output" >&2; exit 1; }

media="$fx/media"
bin="$fx/bin"
mkdir -p "$bin" "$media/OLD/Backups/Documents"
printf 'resume\n' > "$media/OLD/Backups/Documents/resume.txt"
printf 'photo\n' > "$media/OLD/holiday.jpg"

# Disks this machine "has": the USB drive to prepare (sdz, with files and a
# backup), a second empty USB drive (sdy), the internal system disk, a USB
# disk this system runs /home from, and an empty card reader.
write_disks() { # USB disks to include: "both", "sdz", or "locked" (sdz unreadable and unmounted)
  local second='' sdz1_fs='"label":"OLD","fstype":"vfat","mountpoints":["'"$media"'/OLD"]'
  [[ "$1" != locked ]] || sdz1_fs='"label":null,"fstype":"crypto_LUKS","mountpoints":[null]'
  [[ "$1" != both ]] || second=',{"name":"sdy","path":"/dev/sdy","type":"disk","rm":true,"hotplug":true,"tran":"usb","ro":false,"size":16000000000,"model":"Empty Stick","vendor":"","label":null,"fstype":null,"mountpoints":[null],"children":[{"name":"sdy1","path":"/dev/sdy1","type":"part","rm":true,"hotplug":true,"tran":null,"ro":false,"size":16000000000,"model":null,"vendor":null,"label":"SPARE","fstype":"vfat","mountpoints":["'"$media"'/SPARE"]}]}'
  cat > "$fx/lsblk.json" <<JSON
{"blockdevices":[
 {"name":"sdz","path":"/dev/sdz","type":"disk","rm":true,"hotplug":true,"tran":"usb","ro":false,"size":62026416128,"model":"USB DISK 3.0","vendor":"","label":null,"fstype":null,"mountpoints":[null],
  "children":[{"name":"sdz1","path":"/dev/sdz1","type":"part","rm":true,"hotplug":true,"tran":null,"ro":false,"size":62000000000,"model":null,"vendor":null,$sdz1_fs}]}$second,
 {"name":"nvme0n1","path":"/dev/nvme0n1","type":"disk","rm":false,"hotplug":false,"tran":"nvme","ro":false,"size":1024209543168,"model":"Internal","vendor":"","label":null,"fstype":null,"mountpoints":[null],
  "children":[{"name":"nvme0n1p2","path":"/dev/nvme0n1p2","type":"part","rm":false,"hotplug":false,"tran":null,"ro":false,"size":1000000000000,"model":null,"vendor":null,"label":null,"fstype":"btrfs","mountpoints":["/"]}]},
 {"name":"sdx","path":"/dev/sdx","type":"disk","rm":false,"hotplug":true,"tran":"usb","ro":false,"size":500000000000,"model":"Home Disk","vendor":"","label":null,"fstype":null,"mountpoints":[null],
  "children":[{"name":"sdx1","path":"/dev/sdx1","type":"part","rm":false,"hotplug":true,"tran":null,"ro":false,"size":500000000000,"model":null,"vendor":null,"label":"home","fstype":"ext4","mountpoints":["/home"]}]},
 {"name":"sdw","path":"/dev/sdw","type":"disk","rm":true,"hotplug":true,"tran":"usb","ro":false,"size":0,"model":"Card Reader","vendor":"","label":null,"fstype":null,"mountpoints":[null]}
]}
JSON
}

# Stand-ins. State: $fx/mounted holds sdz1's mount point; $fx/partitioned
# exists once sfdisk ran. Every disk-changing call is logged to $fx/calls.
cat > "$bin/lsblk" <<STUB
#!/bin/sh
case "\$*" in
  *-J*) cat "$fx/lsblk.json" ;;
  *PATH,MOUNTPOINT*) if [ -s "$fx/mounted" ]; then echo "/dev/sdz1 \$(cat "$fx/mounted")"; else echo /dev/sdz1; fi ;;
  *PATH,TYPE*) echo "/dev/sdz disk"; [ -e "$fx/partitioned" ] && echo "/dev/sdz1 part" ;;
  *MOUNTPOINT*) [ -s "$fx/mounted" ] && cat "$fx/mounted" ;;
esac
exit 0
STUB
cat > "$bin/sudo" <<STUB
#!/bin/sh
[ "\$1" = -n ] && shift
[ "\$1" = -v ] && exit "\${NO_SUDO:-0}"
exec "\$@"
STUB
cat > "$bin/udisksctl" <<STUB
#!/bin/sh
echo "udisksctl \$*" >> "$fx/calls"
case "\$1" in
  unmount) : > "$fx/mounted" ;;
  mount) mkdir -p "$media/\${LABEL:-BACKUP}"
    if [ "\${DESKTOP_WON:-0}" = 1 ]; then
      echo "Error mounting /dev/sdz1: GDBus.Error:org.freedesktop.UDisks2.Error.AlreadyMounted: Device /dev/sdz1 is already mounted at \\\`$media/\${LABEL:-BACKUP}'." >&2; exit 1
    fi
    echo "$media/\${LABEL:-BACKUP}" > "$fx/mounted"; echo "Mounted /dev/sdz1 at $media/\${LABEL:-BACKUP}." ;;
esac
STUB
for tool in wipefs mkfs.exfat udevadm umount; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$tool" "$fx" > "$bin/$tool"
done
printf '#!/bin/sh\necho "sfdisk $* $(cat)" >> "%s/calls"\ntouch "%s/partitioned"\n[ "${AUTOMOUNT:-0}" = 1 ] && echo "%s/OLD" > "%s/mounted"\nexit 0\n' "$fx" "$fx" "$media" "$fx" > "$bin/sfdisk"
chmod +x "$bin"/*

reset() { write_disks "${1:-sdz}"; echo "$media/OLD" > "$fx/mounted"; rm -f "$fx/calls"; touch "$fx/partitioned" "$fx/calls"; }
run() { # EXPECTED-EXIT ARGS...
  local expected="$1" status=0; shift
  PATH="$bin:$PATH" SETUPDOTS_MEDIA_ROOTS="$media" SETUPDOTS_MOUNT_WAIT=1 bash "$repo/backup.sh" prepare "$@" > "$fx/output" 2>&1 < /dev/null || status=$?
  [[ "$status" == "$expected" ]] || fail "prepare $* exited $status, expected $expected"
}
untouched() { ! grep -qE '^(wipefs|sfdisk|mkfs.exfat)' "$fx/calls" || fail "$1"; }

# Several USB drives and none named: no terminal means no guessing.
reset both
run 2
grep -q 'Several USB drives' "$fx/output" || fail 'several drives were not refused without a terminal'
untouched 'a drive was changed when several were plugged in'

# Internal, system, and empty-reader disks can never be chosen.
reset
run 4 --drive /dev/nvme0n1
grep -q 'internal disk' "$fx/output" || fail 'the internal disk was not refused'
run 4 --drive /dev/sdx
grep -q 'mounted at /home' "$fx/output" || fail 'a disk this system uses was not refused'
run 4 --drive /home
run 4 --drive /dev/sdw
grep -q 'no media' "$fx/output" || fail 'an empty card reader was not refused'
untouched 'a protected disk was changed'

# One drive at a time, and a valid label.
run 2 --all
run 2 --drive /dev/sdz --drive /dev/sdy
run 2 --label 'has space'
run 2 --label WAYTOOLONGNAME
untouched 'a drive was changed by a rejected request'

# The warnings name what would be lost.
reset
run 3 --yes
grep -q 'Stopped before erasing. Add --erase-ok' "$fx/output" || fail '--yes alone was not refused'
grep -q 'holds a BACKUP: 1 file' "$fx/output" || fail 'the backup on the drive was not warned about'
grep -q '2 file(s) on it will be destroyed' "$fx/output" && grep -q 'holiday.jpg' "$fx/output" || fail 'the files on the drive were not listed'
run 3 --yes --erase-ok
grep -q 'there are warnings above. Add --force' "$fx/output" || fail 'a drive with files was erased without --force'
untouched 'a drive was erased without full consent'
# Found by its mounted folder as well as by device.
run 3 --drive "$media/OLD" --yes
grep -q '/dev/sdz' "$fx/output" || fail 'the drive was not found from its mounted folder'

# Without administrator rights nothing is changed.
NO_SUDO=1 run 4 --yes --erase-ok --force
untouched 'the drive was changed without administrator rights'

# Full consent: unmounted, wiped, partitioned, formatted, mounted, ready.
reset
run 0 --yes --erase-ok --force
grep -q '^udisksctl unmount -b /dev/sdz1' "$fx/calls" || fail 'the drive was not unmounted first'
grep -q '^wipefs -a -q /dev/sdz' "$fx/calls" || fail 'the old signatures were not wiped'
grep -q '^sfdisk .*/dev/sdz label: gpt' "$fx/calls" || fail 'the drive was not given a fresh partition table'
grep -q '^mkfs.exfat .*-L BACKUP /dev/sdz1' "$fx/calls" || fail 'the partition was not formatted as exFAT labelled BACKUP'
[[ "$(awk '{print $1}' "$fx/calls" | grep -n '' | grep -E 'udisksctl|wipefs' | head -1)" == *udisksctl* ]] || fail 'the drive was wiped before it was unmounted'
[[ -d "$media/BACKUP/Backups" ]] || fail 'the Backups folder was not created on the prepared drive'
grep -q "Next: ./backup.sh save --drive \"$media/BACKUP\"" "$fx/output" || fail 'the next step was not given'

# The desktop mounting the new partition first is not a failure.
reset
rm -rf "$media/BACKUP"
DESKTOP_WON=1 run 0 --yes --erase-ok --force
[[ -d "$media/BACKUP/Backups" ]] || fail 'the Backups folder was not created when the desktop mounted the drive first'
grep -q "Next: ./backup.sh save --drive \"$media/BACKUP\"" "$fx/output" || fail 'the next step was wrong when the desktop mounted the drive first'
! grep -q 'ioctl' "$fx/output" || fail 'wipefs noise was shown'

# An old filesystem on the partition is wiped before repartitioning, and a
# partition the desktop mounts again is unmounted before it is formatted.
reset
AUTOMOUNT=1 run 0 --yes --erase-ok --force
calls="$(awk '{print $1, $NF}' "$fx/calls")"
[[ "$(grep -n 'wipefs /dev/sdz1' <<< "$calls" | cut -d: -f1)" -lt "$(grep -n '^sfdisk' <<< "$calls" | cut -d: -f1)" ]] ||
  fail 'the old partition was not wiped before repartitioning'
grep -q '^sfdisk .*--wipe-partitions always' "$fx/calls" || fail 'sfdisk was not told to wipe signatures from the new partition'
[[ "$(grep -c '^udisksctl unmount' "$fx/calls")" -ge 2 ]] || fail 'the partition the desktop mounted again was not unmounted before formatting'
[[ "$(grep -c '^mkfs.exfat' "$fx/calls")" == 1 ]] || fail 'the partition was formatted more than once'

# A drive whose contents cannot be read is warned about and needs --force.
reset locked
: > "$fx/mounted"
run 3 --yes --erase-ok
grep -q 'could not be read here' "$fx/output" || fail 'unreadable contents were not warned about'
grep -q 'there are warnings above. Add --force' "$fx/output" || fail 'an unreadable drive was erased without --force'
untouched 'an unreadable drive was erased without --force'

# A drive holding only an empty Backups folder says it looks prepared.
reset
rm -rf "$media/OLD"/* ; mkdir -p "$media/OLD/Backups"
run 3 --yes
grep -q 'looks prepared already' "$fx/output" || fail 'an already prepared drive was not recognised'

# An empty drive needs no --force, and the label can be chosen.
reset
rm -rf "$media/OLD"/* ; mkdir -p "$media/OLD"
reset
LABEL=SPARE2 run 0 --yes --erase-ok --label SPARE2
grep -q '^mkfs.exfat .*-L SPARE2 /dev/sdz1' "$fx/calls" || fail 'the chosen label was not used'
grep -q 'It is empty' "$fx/output" || fail 'an empty drive was not reported as empty'

# Help: the menu by default (and for the old list words), one command in
# full, or everything; all of it fits a narrow terminal.
for word in '' help -h --help list --list; do
  menu="$(bash "$repo/backup.sh" $word)"
  for operation in collect apply status save restore prepare; do
    grep -Eq "^  [0-9] $operation " <<< "$menu" || fail "$word does not name $operation"
  done
  [[ "$(awk '{ if (length > m) m = length } END { print m }' <<< "$menu")" -le 72 ]] || fail "$word is wider than 72 columns"
  grep -q 'help COMMAND' <<< "$menu" || fail "$word does not say how to get more help"
done
for operation in prepare collect status save restore apply; do
  topic="$(bash "$repo/backup.sh" help "$operation")"
  grep -q "^./backup.sh $operation" <<< "$topic" || fail "help $operation does not explain $operation"
  [[ "$(bash "$repo/backup.sh" "$operation" --help)" == "$topic" ]] || fail "$operation --help differs from help $operation"
done
grep -q 'type "erase"' <<< "$(bash "$repo/backup.sh" help prepare)" || fail 'help prepare does not explain the erase confirmation'
all="$(bash "$repo/backup.sh" help all)"
for needle in 'ERASE one USB drive' 'Refresh ~/Backups' '--mirror makes' 'Put what collect saved' 'Exit codes'; do
  grep -qF -- "$needle" <<< "$all" || fail "help all is missing: $needle"
done
[[ "$(awk '{ if (length > m) m = length } END { print m }' <<< "$all")" -le 72 ]] || fail 'help all is wider than 72 columns'
for wrong in 'help nope' 'bogus' 'save --bogus'; do
  if bash "$repo/backup.sh" $wrong > /dev/null 2>&1; then fail "$wrong did not fail"; fi
done

printf '%s\n' 'PASS: prepare lists only safe USB drives, warns about backups and files, needs explicit consent, and formats one drive for save'
