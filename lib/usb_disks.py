"""List USB drives that could be erased and prepared for backups (Linux).

Usage: usb_disks.py [DEVICE-OR-MOUNTED-PATH]

Prints one tab-separated line per candidate disk:
  device, size in bytes, model, partitions, mount points, file count,
  Backups file count, newest file date, 1 if a Backups folder exists
Mount points are joined with ASCII unit separators (\\x1f). An empty field is
written as "-", because shells collapse consecutive tabs when splitting.

A disk is a candidate only when it is removable or attached over USB, is not
read-only, has media in it, and nothing on it is part of the running system:
anything mounted outside the usual places for removable media, any swap, and
any encrypted or LVM volume in use keep a disk off the list entirely. With an
argument, only the disk holding that device or mounted path is printed, or an
explanation on stderr with exit status 3 when it is not a candidate.
"""
import datetime
import json
import os
import subprocess
import sys

REMOVABLE_MOUNTS = ('/run/media/', '/media/', '/mnt/')
# Fixtures add their own stand-in for the removable-media location.
REMOVABLE_MOUNTS += tuple(p.rstrip('/') + '/' for p in os.environ.get('SETUPDOTS_MEDIA_ROOTS', '').split(':') if p)
FIELDS = 'NAME,PATH,TYPE,RM,HOTPLUG,TRAN,RO,SIZE,MODEL,VENDOR,LABEL,FSTYPE,MOUNTPOINTS'


def lsblk():
    output = subprocess.run(['lsblk', '-J', '-b', '-o', FIELDS], check=True,
                            capture_output=True, text=True).stdout
    return json.loads(output).get('blockdevices', [])


def flag(value):
    return value in (True, 1, '1')


def descendants(node):
    for child in node.get('children') or []:
        yield child
        yield from descendants(child)


def mounts_of(node):
    return [m for m in (node.get('mountpoints') or []) if m]


def why_protected(disk):
    """A reason this disk must never be erased, or None."""
    if not (flag(disk.get('rm')) or flag(disk.get('hotplug')) or disk.get('tran') == 'usb'):
        return 'it is an internal disk'
    if flag(disk.get('ro')):
        return 'it is read-only (a locked card or installer media?)'
    if not int(disk.get('size') or 0):
        return 'it has no media in it'
    for node in [disk, *descendants(disk)]:
        if node.get('fstype') == 'swap' and mounts_of(node):
            return 'it holds swap space this system is using'
        if node.get('type') in ('crypt', 'lvm'):
            return 'it holds an unlocked encrypted or LVM volume'
        for mount in mounts_of(node):
            if mount == '[SWAP]':
                return 'it holds swap space this system is using'
            if not mount.startswith(REMOVABLE_MOUNTS):
                return f'part of it is mounted at {mount}, so this system is using it'
    return None


def count_files(mounts):
    files = backups = 0
    newest = 0.0
    for mount in mounts:
        for root, dirs, names in os.walk(mount, onerror=lambda error: None):
            in_backups = os.path.relpath(root, mount).split(os.sep)[0] == 'Backups'
            for name in names:
                files += 1
                if in_backups:
                    backups += 1
                try:
                    newest = max(newest, os.lstat(os.path.join(root, name)).st_mtime)
                except OSError:
                    pass
                if files >= 200000:
                    return files, backups, newest
    return files, backups, newest


def describe(disk):
    parts = []
    mounts = []
    for node in descendants(disk):
        if node.get('type') != 'part':
            continue
        label = node.get('label') or 'no label'
        fstype = node.get('fstype') or 'unknown or empty'
        parts.append(f'{label} ({fstype})')
        mounts.extend(mounts_of(node))
    if not parts and disk.get('fstype'):
        parts.append(f"{disk.get('label') or 'no label'} ({disk.get('fstype')}, no partition table)")
        mounts.extend(mounts_of(disk))
    files, backups, newest = count_files(mounts)
    model = ' '.join(filter(None, [(disk.get('vendor') or '').strip(), (disk.get('model') or '').strip()])) or 'USB drive'
    date = datetime.date.fromtimestamp(newest).isoformat() if newest else ''
    return '\t'.join([disk['path'], str(int(disk.get('size') or 0)), model,
                      ', '.join(parts) or 'no partitions', '\x1f'.join(mounts) or '-',
                      str(files), str(backups), date or '-',
                      '1' if any(os.path.isdir(os.path.join(m, 'Backups')) for m in mounts) else '0'])


def main():
    wanted = sys.argv[1] if len(sys.argv) > 1 else None
    disks = [d for d in lsblk() if d.get('type') == 'disk']
    if wanted:
        target = os.path.realpath(wanted) if os.path.exists(wanted) else wanted
        for disk in disks:
            nodes = [disk, *descendants(disk)]
            if any(n.get('path') == target or target in mounts_of(n) for n in nodes):
                reason = why_protected(disk)
                if reason:
                    print(f'{disk["path"]} cannot be prepared: {reason}.', file=sys.stderr)
                    return 3
                print(describe(disk))
                return 0
        print(f'{wanted} is not a drive or a mounted drive on this machine.', file=sys.stderr)
        return 3
    for disk in disks:
        if why_protected(disk) is None:
            print(describe(disk))
    return 0


if __name__ == '__main__':
    sys.exit(main())
