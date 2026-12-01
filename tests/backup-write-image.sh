#!/usr/bin/env bash
# backup.sh write-image: finds or downloads an image, checks its SHA-256
# before erasing anything, chooses and confirms the drive as prepare does,
# writes it, and reads it back. Every disk and network tool is a stand-in;
# no real device or website is touched.
set -euo pipefail
IFS=$'\n\t'

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fx="$(mktemp -d)"
trap 'rm -rf -- "$fx"' EXIT
fail() { printf 'FAIL: %s\n' "$1" >&2; [[ ! -f "$fx/output" ]] || sed 's/^/  | /' "$fx/output" >&2; exit 1; }

media="$fx/media"
bin="$fx/bin"
downloads="$fx/Downloads"
site="$fx/site"
real_head="$(command -v head)"
mkdir -p "$bin" "$media/OMARCHY_202608/arch" "$site"
printf 'boot\n' > "$media/OMARCHY_202608/arch/boot.img"

# make_iso FILE LABEL: a tiny file with an ISO 9660 volume name.
make_iso() {
  python3 -I - "$1" "$2" <<'PY'
import sys
data = bytearray(40000)
data[32768:32774] = b'\x01CD001'
data[32808:32840] = sys.argv[2].ljust(32).encode()
data[39000:39004] = sys.argv[1][-4:].encode()
open(sys.argv[1], 'wb').write(data)
PY
}
sha() { sha256sum "$1" | awk '{print $1}'; }

# The website: the page links version 9.9.9; its ISO and checksum are served.
make_iso "$site/omarchy-9.9.9-x86.iso" OMARCHY_999
printf '%s  omarchy-9.9.9-x86.iso\n' "$(sha "$site/omarchy-9.9.9-x86.iso")" > "$site/omarchy-9.9.9-x86.iso.sha256"
printf '<a href="https://iso.omarchy.org/omarchy-9.9.9-x86.iso">x86</a> <a href="https://iso.omarchy.org/omarchy-9.9.9-aarch64.iso">ARM</a>\n' > "$site/index.html"

# Drives: sdz, an old Omarchy installer; sdy, a stick holding a backup;
# the internal disk.
write_disks() { # "installer", "both", "backup", or "none"
  local sdz='{"name":"sdz","path":"/dev/sdz","type":"disk","rm":true,"hotplug":true,"tran":"usb","ro":false,"size":62026416128,"model":"USB DISK 3.0","vendor":"","label":"OMARCHY_202608","fstype":"iso9660","mountpoints":[null],
  "children":[{"name":"sdz1","path":"/dev/sdz1","type":"part","rm":true,"hotplug":true,"tran":null,"ro":false,"size":6000000000,"model":null,"vendor":null,"label":"OMARCHY_202608","fstype":"iso9660","mountpoints":["'"$media"'/OMARCHY_202608"]},
   {"name":"sdz2","path":"/dev/sdz2","type":"part","rm":true,"hotplug":true,"tran":null,"ro":false,"size":24000000,"model":null,"vendor":null,"label":"ARCHISO_EFI","fstype":"vfat","mountpoints":[null]}]},'
  local sdy='{"name":"sdy","path":"/dev/sdy","type":"disk","rm":true,"hotplug":true,"tran":"usb","ro":false,"size":16000000000,"model":"Backup Stick","vendor":"","label":null,"fstype":null,"mountpoints":[null],
  "children":[{"name":"sdy1","path":"/dev/sdy1","type":"part","rm":true,"hotplug":true,"tran":null,"ro":false,"size":16000000000,"model":null,"vendor":null,"label":"BACKUP","fstype":"exfat","mountpoints":["'"$media"'/BACKUP"]}]},'
  case "$1" in installer) sdy='' ;; backup) sdz='' ;; none) sdz='' sdy='' ;; esac
  cat > "$fx/lsblk.json" <<JSON
{"blockdevices":[ $sdz $sdy
 {"name":"nvme0n1","path":"/dev/nvme0n1","type":"disk","rm":false,"hotplug":false,"tran":"nvme","ro":false,"size":1024209543168,"model":"Internal","vendor":"","label":null,"fstype":null,"mountpoints":[null],
  "children":[{"name":"nvme0n1p2","path":"/dev/nvme0n1p2","type":"part","rm":false,"hotplug":false,"tran":null,"ro":false,"size":1000000000000,"model":null,"vendor":null,"label":null,"fstype":"btrfs","mountpoints":["/"]}]}
]}
JSON
}
mkdir -p "$media/BACKUP/Backups"
printf 'notes\n' > "$media/BACKUP/Backups/notes.txt"

# Stand-ins. $fx/mounted is the mount point of the drive's first partition;
# $fx/written is what dd wrote. Every disk-changing call goes to $fx/calls.
cat > "$bin/lsblk" <<STUB
#!/bin/sh
case "\$*" in
  *-J*) cat "$fx/lsblk.json" ;;
  *PATH,MOUNTPOINT*) if [ -s "$fx/mounted" ]; then echo "\${DISK:-/dev/sdz}1 \$(cat "$fx/mounted")"; else echo "\${DISK:-/dev/sdz}1"; fi ;;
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
[ "\$1" = unmount ] && : > "$fx/mounted"
exit 0
STUB
cat > "$bin/dd" <<STUB
#!/bin/sh
case "\$*" in *of=/dev/*) ;; *) exec /usr/bin/env -i PATH=/usr/bin:/bin dd "\$@" ;; esac
echo "dd \$*" >> "$fx/calls"
for arg in "\$@"; do case "\$arg" in if=*) cp "\${arg#if=}" "$fx/written" ;; esac; done
[ "\${CORRUPT:-0}" = 1 ] && printf 'X' >> "$fx/written" && printf 'XXXX' | /usr/bin/env -i PATH=/usr/bin:/bin dd of="$fx/written" bs=1 seek=100 conv=notrunc 2>/dev/null
exit 0
STUB
cat > "$bin/head" <<STUB
#!/bin/sh
case "\$*" in */dev/sd*) exec "$real_head" -c "\$2" "$fx/written" ;; *) exec "$real_head" "\$@" ;; esac
STUB
cat > "$bin/curl" <<STUB
#!/bin/sh
echo "curl \$*" >> "$fx/net"
[ "\${OFFLINE:-0}" = 1 ] && exit 6
out='' url=''
while [ \$# -gt 0 ]; do
  case "\$1" in -o) out="\$2"; shift ;; -C|--max-time) shift ;; http*) url="\$1" ;; esac
  shift
done
case "\$url" in
  https://omarchy.org/) file="$site/index.html" ;;
  https://iso.omarchy.org/*) file="$site/\${url##*/}" ;;
  *) exit 22 ;;
esac
[ -f "\$file" ] || exit 22
if [ -n "\$out" ]; then cp "\$file" "\$out"; else cat "\$file"; fi
STUB
for tool in wipefs udevadm umount; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$tool" "$fx" > "$bin/$tool"
done
chmod +x "$bin"/*

reset() { write_disks "${1:-installer}"; echo "$media/OMARCHY_202608" > "$fx/mounted"; rm -rf "$fx/calls" "$fx/net" "$fx/written" "$downloads"; touch "$fx/calls" "$fx/net"; mkdir -p "$downloads"; }
run() { # EXPECTED-EXIT ARGS...
  local expected="$1" status=0; shift
  PATH="$bin:$PATH" SETUPDOTS_MEDIA_ROOTS="$media" SETUPDOTS_DOWNLOADS_DIR="$downloads" \
    bash "$repo/backup.sh" write-image "$@" > "$fx/output" 2>&1 < /dev/null || status=$?
  [[ "$status" == "$expected" ]] || fail "write-image ${*// /} exited $status, expected $expected"
}
untouched() { ! grep -qE '^(wipefs|dd)' "$fx/calls" || fail "$1"; }

# A local image with a matching checksum file: written, unmounted first,
# old tables wiped, read back, and the drive released.
reset
make_iso "$downloads/omarchy-1.0.0-x86.iso" OMARCHY_100
printf '%s  omarchy-1.0.0-x86.iso\n' "$(sha "$downloads/omarchy-1.0.0-x86.iso")" > "$downloads/omarchy-1.0.0-x86.iso.sha256"
run 0 --image "$downloads/omarchy-1.0.0-x86.iso" --yes --erase-ok
grep -q 'It matches' "$fx/output" || fail 'the checksum was not checked'
grep -q 'installer drive written from an image' "$fx/output" || fail 'the old installer drive was not recognised'
! grep -q WARNING "$fx/output" || fail 'an old installer drive was warned about'
cmp -s "$fx/written" "$downloads/omarchy-1.0.0-x86.iso" || fail 'the image was not written'
grep -q '^dd if=.*omarchy-1.0.0-x86.iso of=/dev/sdz bs=4M conv=fsync' "$fx/calls" || fail 'dd was not given the whole drive'
order="$(awk '{print $1}' "$fx/calls" | tr '\n' ' ')"
[[ "$order" == 'udisksctl wipefs dd '* ]] || fail "wrong order of steps: $order"
grep -q '^udisksctl power-off -b /dev/sdz' "$fx/calls" || fail 'the drive was not released'
grep -q 'Ready: /dev/sdz holds omarchy-1.0.0-x86.iso' "$fx/output" || fail 'success was not reported'

# A damaged image stops before anything is erased.
reset
make_iso "$downloads/omarchy-1.0.0-x86.iso" OMARCHY_100
printf '%s  omarchy-1.0.0-x86.iso\n' "$(printf 'other' | sha256sum | awk '{print $1}')" > "$downloads/omarchy-1.0.0-x86.iso.sha256"
run 3 --image "$downloads/omarchy-1.0.0-x86.iso" --yes --erase-ok --force
grep -q 'does not match its published SHA-256' "$fx/output" || fail 'a damaged image was not refused'
untouched 'a drive was erased for a damaged image'

# An image with no checksum is a warning: --force is needed with --yes.
reset
make_iso "$downloads/other.iso" OTHER
run 3 --image "$downloads/other.iso" --yes --erase-ok
grep -q 'no published checksum' "$fx/output" || fail 'a missing checksum was not warned about'
untouched 'an unchecked image was written without --force'
run 0 --image "$downloads/other.iso" --yes --erase-ok --force

# Nothing is read back correctly: a failure, not success.
reset
make_iso "$downloads/other.iso" OTHER
CORRUPT=1 run 1 --image "$downloads/other.iso" --yes --erase-ok --force
grep -q 'differs from other.iso' "$fx/output" || fail 'a bad write was not caught'

# The same image already on the drive is pointed out.
reset
make_iso "$downloads/omarchy-2.0.0-x86.iso" OMARCHY_202608
run 3 --image "$downloads/omarchy-2.0.0-x86.iso" --yes
grep -q 'already holds an image named OMARCHY_202608' "$fx/output" || fail 'the same image on the drive was not pointed out'

# Without --image: the latest from omarchy.org is downloaded and checked.
reset
run 0 --yes --erase-ok
grep -q 'The latest is omarchy-9.9.9-x86.iso' "$fx/output" || fail 'the latest image was not offered'
[[ -f "$downloads/omarchy-9.9.9-x86.iso" && -f "$downloads/omarchy-9.9.9-x86.iso.sha256" ]] || fail 'the image and its checksum were not saved'
[[ ! -e "$downloads/omarchy-9.9.9-x86.iso.part" ]] || fail 'the partial download was left behind'
cmp -s "$fx/written" "$site/omarchy-9.9.9-x86.iso" || fail 'the downloaded image was not written'
# Already downloaded: used without downloading again.
: > "$fx/net"; rm -f "$fx/written"
run 0 --yes --erase-ok
! grep -q 'omarchy-9.9.9-x86.iso.part' "$fx/net" || fail 'an image already downloaded was downloaded again'
cmp -s "$fx/written" "$site/omarchy-9.9.9-x86.iso" || fail 'the downloaded image was not reused'

# Offline: the newest local image is used; with none, it stops.
reset
make_iso "$downloads/omarchy-1.0.0-x86.iso" OMARCHY_100
make_iso "$downloads/omarchy-1.2.0-x86.iso" OMARCHY_120
printf '%s  omarchy-1.2.0-x86.iso\n' "$(sha "$downloads/omarchy-1.2.0-x86.iso")" > "$downloads/omarchy-1.2.0-x86.iso.sha256"
OFFLINE=1 run 0 --yes --erase-ok
cmp -s "$fx/written" "$downloads/omarchy-1.2.0-x86.iso" || fail 'the newest local image was not used offline'
reset
OFFLINE=1 run 4 --yes --erase-ok
grep -q 'could not be reached' "$fx/output" || fail 'no image and no network was not explained'
untouched 'a drive was erased with no image'

# No drive: found before any download.
write_disks none
: > "$fx/net"
run 4 --yes --erase-ok
! grep -q 'iso.omarchy.org' "$fx/net" || fail 'an image was downloaded with no drive to write'

# A drive holding a backup is warned about, as in prepare.
reset backup
echo "$media/BACKUP" > "$fx/mounted"
make_iso "$downloads/omarchy-1.0.0-x86.iso" OMARCHY_100
printf '%s  omarchy-1.0.0-x86.iso\n' "$(sha "$downloads/omarchy-1.0.0-x86.iso")" > "$downloads/omarchy-1.0.0-x86.iso.sha256"
DISK=/dev/sdy run 3 --image "$downloads/omarchy-1.0.0-x86.iso" --yes --erase-ok
grep -q 'holds a BACKUP' "$fx/output" || fail 'a backup on the drive was not warned about'
untouched 'a drive with a backup was erased without --force'

# Safety shared with prepare: one drive, never an internal one, consent.
reset both
run 2 --image "$downloads/x.iso"
grep -q 'Several USB drives' "$fx/output" || fail 'several drives were not refused without a terminal'
run 4 --drive /dev/nvme0n1
grep -q 'internal disk' "$fx/output" || fail 'the internal disk was not refused'
run 2 --all
reset
make_iso "$downloads/other.iso" OTHER
printf '%s  other.iso\n' "$(sha "$downloads/other.iso")" > "$downloads/other.iso.sha256"
run 3 --image "$downloads/other.iso" --yes
grep -q 'Add --erase-ok' "$fx/output" || fail '--yes alone was not refused'
NO_SUDO=1 run 4 --image "$downloads/other.iso" --yes --erase-ok
untouched 'a drive was erased without full consent'
run 4 --image "$downloads/missing.iso" --yes --erase-ok
grep -q 'No such image' "$fx/output" || fail 'a missing image was not reported'

# Help: in the menu as step 0, and in full.
menu="$(bash "$repo/backup.sh")"
grep -Eq '^  0 write-image ' <<< "$menu" || fail 'the menu does not list write-image'
topic="$(bash "$repo/backup.sh" help write-image)"
grep -q '^./backup.sh write-image' <<< "$topic" || fail 'help write-image does not explain it'
[[ "$(bash "$repo/backup.sh" write-image --help)" == "$topic" ]] || fail 'write-image --help differs from help write-image'
grep -qF 'ERASE one USB drive and write a bootable image' <<< "$(bash "$repo/backup.sh" help all)" || fail 'help all lacks write-image'
[[ "$(awk '{ if (length > m) m = length } END { print m }' <<< "$topic")" -le 72 ]] || fail 'help write-image is wider than 72 columns'

printf '%s\n' 'PASS: write-image checks the image before erasing, confirms the drive as prepare does, writes it, and reads it back'
