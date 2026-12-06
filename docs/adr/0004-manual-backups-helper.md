# ADR-0004: a manual helper for the private Backups folder

Status: accepted. Decision and record date: 2026-11-29.
Refines the private-data rule in
[ADR-0001](0001-coordinate-repository-installation.md); that rule otherwise
stands.

## Context

The user keeps files they do not want on GitHub (documents, pictures,
password databases, bookmarks) in `~/Backups` and carries them between
machines on USB drives, copying by hand in both directions and to several
drives. ADR-0001 keeps personal data out of the installer: restoring it is
manual and never part of configuration success.

## Decision

Setupdots ships `backup.sh`, a manual command with three original actions: `status`,
`save` (`~/Backups` to a USB drive), and `restore` (one drive to `~/Backups`,
creating it). With several drives plugged in it lists them and the user picks
by number, so nothing is written to a drive that merely happens to be mounted. It is run only when the user types it.

- `install.sh`, `plan.sh`, and `doctor.sh` never call it, and a missing or
  stale `~/Backups` is never an installation failure.
- The repository holds the script and nothing from the folder: no file
  names, no drive labels, no copies, no logs of what was copied.
- It only adds files and replaces older copies with newer ones, shows a
  preview before copying, and warns when the destination holds newer files.
- By default it never deletes. The opt-in `--mirror` removes files that exist
  only at the destination, after the copy, with a separate typed
  confirmation, and refuses when the source is empty or most of the
  destination would go. Wiping the destination before copying was rejected:
  a failed copy would leave no backup at all.

`collect` was added the same day: it gathers into `~/Backups` what lives on a
machine but in no repository (browser bookmarks and extension list,
repository list, Git identity, SSH settings and public keys, fonts, keyboard
firmware) and writes a start page for a new machine. SSH keys are never
saved: the user makes a new key on each machine.

`apply` is the reverse of `collect`. The saved bookmarks are the user's single
source of truth, so they replace the browser's, with the previous file kept
once; this happens only while that browser is closed. Everything else fills
in what is missing and leaves existing files alone.
This narrows the earlier rule that bookmarks are imported only through the
browser's own import screen: that rule still holds for the installer, which
never runs `apply`. Records are grouped by kind of machine, because the user
keeps machines of one kind identical.

`prepare` erases and formats one USB drive for backups. It lives in the same
helper so it shares the drive chooser and options, and so preparing a drive
and saving to it are one workflow. It lists only drives this system is not
using, warns about any files or backup on the chosen drive, and needs a typed
`erase`. It formats exFAT so the drives stay readable on every machine kind.

## Alternatives considered

- **Keep the script on the USB drive:** honours ADR-0001 to the letter, but a
  new machine and each extra drive would each need their own copy to maintain.
- **Run restore from the installer:** convenient, but makes private data an
  installer input, which ADR-0001 rules out.
- **Encrypting the drives, or a cloud or sync service:** not wanted now. The
  user keeps everything that must be secret inside KeePassXC databases, which
  are encrypted themselves; the rest is material such as a resume and
  wallpapers.

## Consequences

The public repository now names the `~/Backups` folder and the idea of USB
drives, and nothing else about the data. The helper does not encrypt
anything; a lost drive exposes whatever on it is not already encrypted, which
the user accepts.

## Later change (2026-11-30)

The command was renamed from `backups.sh` to `backup.sh`, so it reads as a verb
with its actions (`./backup.sh save`). The `~/Backups` folder keeps its name.

`write-image` was added the same day: it writes an installer ISO (by default
the latest Omarchy x86 ISO) to a USB drive, as step 0 of setting up a new
machine. It lives here rather than in a second command because it needs the
same safe drive list, warnings, and typed consent as `prepare`. The image is
checked against its published SHA-256 before the drive is erased and read
back after writing. A stick is either an installer or a backup drive, never
both: rewriting the image would destroy a backup kept beside it.
