# Setupdots

Setupdots coordinates a personal setup on macOS, a freshly installed Omarchy
Quattro system, or another Linux machine such as a Raspberry Pi. It clones the
repositories under `~/Projects/home`, runs each one's own installer in
dependency order and in the chosen style, and checks whether the requested
setup is complete. Each repository decides what its profiles install;
Setupdots only passes the names.

**Current status:** builds, guided repository selection, and unattended owner
installation are implemented for macOS, Omarchy Linux, and other Linux. Omarchy
OS preparation is an explicit manual checkpoint. No fresh-machine VM, Raspberry
Pi, or other-Linux installation has been verified; evidence so far is fixtures.

## Commands

| Command | Purpose |
| --- | --- |
| `./install.sh list` | Show the builds that fit this machine. |
| `./install.sh BUILD` | Install a build; asks for your sudo password once. Add `--non-interactive` to never prompt. |
| `./install.sh --guided` | Choose the repositories by answering questions. |
| `./plan.sh --non-interactive --build BUILD` | Preview a build without changing anything. |
| `./prepare-system.sh` | Omarchy only: run the system update before installing. |
| `./doctor.sh` | Read-only health check of what was installed. |
| `./backup.sh write-image` | Write the latest Omarchy installer (or any ISO) to a USB drive. |
| `./backup.sh collect` | Refresh `~/Backups` from this machine (bookmarks, repository list, SSH and Git settings, fonts). |
| `./backup.sh apply` | Put those saved settings back onto a machine. |
| `./backup.sh status`, `save`, `restore` | Copy your private `~/Backups` folder to and from USB drives. |
| `sudo ./scripts/unattended-sudo.sh enable`, `disable`, `status` | Allow or stop password-free sudo for fully unattended installs. |
| `./test.sh` | Run this repository's own tests. |

Each is described below.

## Quick start

1. Clone Setupdots into `~/Projects/home/setupdots`.
2. Open a terminal in that directory. On a fresh Omarchy desktop, run
   `./prepare-system.sh` and complete any requested restart.
3. Return to the checkout and run `./install.sh omarchy-full --system-ready`
   for the full Omarchy build. Appdots installs zsh, sets it as the login
   shell, and verifies the account setting before Hyprdots runs. Start a
   new login session to use it. On macOS or another Linux distribution, use
   `./install.sh list` to choose a build, then run it, for example
   `./install.sh macos-full` or `./install.sh homelab-lite`.
4. If you have a backup drive, plug it in and run `./backup.sh restore`.
   Quit your browsers and run `./backup.sh apply` to restore local bookmarks
   and fill in missing settings.

- **Preview first:** `./plan.sh --non-interactive --build BUILD` changes nothing.
- **Fully unattended:** add `--non-interactive`. It never prompts, so sudo must
  work without a password; `sudo ./scripts/unattended-sudo.sh enable` grants
  that and `disable` removes it.
- **Health check afterwards:** `./doctor.sh`.

Nothing here has run on a real Mac, Debian system, or Raspberry Pi yet, so
treat the first install on each as the real test.

## Builds

A build is a named style of install: which repositories, and which profile and
add-ons each one receives.

| Build | For | Installs |
| --- | --- | --- |
| `omarchy-full` | Omarchy Linux (default there) | Appdots `full` with the `devops` add-on, Wikinotes, Hyprdots `full`, Agentdots, the theme vault |
| `macos-full` | macOS (default there) | Appdots `full`, Wikinotes |
| `homelab-lite` | Any platform; default on other Linux | Appdots `lite` (the core applications), Wikinotes |
| `homelab-devops` | Any platform | Appdots `lite` with the `devops` add-on, Wikinotes |

```bash
./install.sh list                                     # show the builds
./plan.sh --non-interactive --build homelab-lite      # read-only preview
./install.sh homelab-lite                             # core applications and Wikinotes
./install.sh homelab-lite --select appdots            # ...without the notes
./install.sh omarchy-full --system-ready              # Omarchy: the full build
```

Setupdots runs each repository's own `./install.sh` with that build's profile,
which is the same command you can run by hand in that repository
(`./install.sh lite`, `./install.sh add devops`).

- **At a terminal** (a bare build name, or `--guided`) the run is attended: you
  are asked for your sudo password once, the authorization is kept alive until
  the run ends, and each repository installs in your terminal.
- **With `--non-interactive`**, or with no terminal, the run is unattended: it
  never prompts, each repository is pre-checked first, and sudo must already
  work without a password where packages are installed.

Both write the same run record and end with the same doctor checks.

## Fully unattended and remote installs

`./install.sh BUILD --non-interactive` never asks anything, so it can run over
SSH or from a script:

```bash
ssh pi 'cd ~/Projects/home/setupdots && ./install.sh homelab-lite --non-interactive'
```

The one requirement is that sudo works without a password wherever packages
are installed. There are three ways to have that:

- **It already does.** Raspberry Pi OS allows it for the default user, so a Pi
  needs nothing.
- **Grant it once, then take it back.** On the machine (in person, or over
  SSH with the password that one time):

  ```bash
  sudo ./scripts/unattended-sudo.sh enable     # once per machine
  ./install.sh BUILD --non-interactive         # as often as needed, no password
  sudo ./scripts/unattended-sudo.sh disable    # when you are done
  ./scripts/unattended-sudo.sh status          # what is in place right now
  ```

  `enable` writes one rule that gives your user full root access with no
  password, which is why `disable` exists. It checks the rule with `visudo`
  before installing it and never touches other sudo rules.
- **No packages to install.** Where Appdots only links configs, no sudo is
  used at all.

Two parts of the Omarchy build still need you at the machine, by design:
`./prepare-system.sh` (the Omarchy update asks its own questions) and
Hyprdots, which must run inside a logged-in desktop session. A fully remote
run therefore suits the homelab builds and macOS; on Omarchy, run it from a
terminal on the desktop, where `--non-interactive` still means no prompts.

Builds live in [`config/builds.tsv`](config/builds.tsv). To change what `lite`
or `devops` contains, edit the lists in Appdots (`packages/groups.txt`), not
this repository. Appdots installs with pacman, apt, or Homebrew. Whatever the
package manager does not carry is listed to install by hand, and the run
reports incomplete until it is present. Add-ons can also be added later, directly
in the owner: `cd ~/Projects/home/appdots && ./install.sh add devops`.

On Omarchy Linux, first complete the supported update in a terminal:

```bash
./prepare-system.sh
# Reboot or restart the desktop if requested, then:
./install.sh --non-interactive --system-ready --initialize
```

`prepare-system.sh` calls `omarchy update`, keeps its normal terminal prompts,
logs its output, and checks for package/reboot blockers afterward. It runs no
repository installers. Failure returns nonzero; a detected reboot/session
restart requirement returns 3. You can instead complete `omarchy update`
manually. Setupdots does not choose a reboot response or suppress updater
questions.

`--system-ready` acknowledges that you completed OS preparation for this run.
It is required on Linux in both modes and is never remembered as authorization
for later runs. Setupdots rechecks the package lock, known pending upgrades,
Omarchy reboot marker, running kernel, and replaced Hyprland executable before
acquisition or installation. These checks use cached package databases; they do
not prove remote freshness or replace completion of the full update.

On detected Omarchy Quattro, non-interactive mode uses the `omarchy-full` build:
Appdots, Wikinotes, Hyprdots, Agentdots, and the editable theme vault. No
`--select` list is needed for the full build. Linux without Omarchy uses
`homelab-lite` (Appdots `lite` and Wikinotes), needs no `--system-ready`, and never clones or runs the
Omarchy-only repositories.

Use `--guided --system-ready` for terminal repository selection. Guided mode
asks only which optional repositories to install; owner installation is then
attended, with the build's profiles. Appdots is always included. On macOS,
run `./install.sh --non-interactive` or `--guided`; all Linux-only components and
OS preparation are skipped. Homebrew, Python 3, zsh, and non-interactive cask
privileges must be prepared as documented by Appdots.

For a read-only preview, use `./plan.sh --non-interactive` or `./plan.sh --guided`.
An explicit `--select` list replaces the build's repository list while always
keeping Appdots: for example, `--select hyprdots` installs Appdots and
Hyprdots, and `--select appdots` requests only Appdots. Empty lists are
rejected. Add `--initialize` to installation only when explicitly initializing Jellyfish and
gapless/borderless appearance with Hyprdots selected. Later choices survive reruns.

All selected checkouts, the profiles and add-ons the build names (against each
owner's `--list`), and owner `--check` entrypoints are checked before any
owner installation. Git authentication/host keys and required non-interactive
privileges must already work. Setupdots never grants privileges or supplies
passwords. Every repository, Agentdots included, is installed through its own
`./install.sh`.

Runs use private directories under `~/.local/state/setupdots/runs/` (or
`$XDG_STATE_HOME/setupdots/runs/`). Each contains `output.log`, `result.json`,
and the owner installers' logs under `owners/`. The result records the build,
the profile and add-ons passed to each owner, attempted stages, revisions,
explicit skips, and exit codes. These records never cause a
later run to skip checks or convergence. Failure blocks dependent work; safe,
independent selected components can still finish. Initial preferences wait for
all selected components to pass. A final read-only doctor must pass for success.

A file lock prevents concurrent preparation/installation and releases on exit
or interruption. Older development versions used an `install.lock` directory;
remove that obsolete directory only after confirming no previous run is active.
Correct failures and rerun the same command. Exit codes include 3 for reboot,
4 for prerequisites, 75 for a busy installer, and 130/143 for interruption;
owner failure codes propagate. Any nonzero result means incomplete work.

Run `./test.sh` for isolated fixtures and `./doctor.sh` for installed component
checks. Before a first installation, doctor reports that no selection exists.
Tests stub OS, package, network, and desktop commands and never repurpose `HOME`.
The explicit `SETUPDOTS_REPOSITORY_ROOT`, `SETUPDOTS_REGISTRY_FILE`,
`SETUPDOTS_SYSTEM_ROOT`, and `SETUPDOTS_USER_ROOT` overrides support fixtures;
leave system/user overrides unset for a real installation.

## Start here

- [Architecture decision](docs/adr/0001-coordinate-repository-installation.md):
  why Setupdots exists and what each repository owns.
- [Initial preferences](docs/adr/0002-own-initial-preferences.md): why the first
  theme choice belongs here and later changes remain user choices.
- [Profiles and builds](docs/adr/0003-owner-profiles-and-builds.md): why owners
  define the menu, builds hold names only, and other Linux is supported.
- [Implementation brief](docs/plans/new-machine-install.md): requirements,
  installation order, outstanding decisions, and acceptance checks.
- [Repository manifest](config/repositories.tsv) and its
  [contract](config/README.md): the initial component selection and existing
  entry points.
- [Agent instructions](AGENTS.md): how to work in this repository.
- [Glossary](GLOSSARY.md): the small shared vocabulary used by the plan.

## Intended workflow

Start on supported macOS, with Omarchy already installed and a working Linux
user session, or on another Linux machine. Clone Setupdots, review the selected
components, and run its `install.sh`. Appdots always installs; Wikinotes is
part of the full builds. Hyprdots, Agentdots,
and the editable theme vault are included by default on Omarchy Linux and must
not be cloned or run on macOS. On Omarchy, complete the manual OS-update checkpoint first. The installer
checks access and readiness, invokes the owning repositories, and finishes
with an overall diagnostic. On macOS it skips Omarchy-only stages. It
must support rerunning after an interrupted stage or a required reboot.

Both installation modes use the same owner entrypoints and postconditions;
only repository selection differs.

After Linux components are ready, the `--initialize` stage will
select Jellyfish and apply the requested gapless/borderless appearance
through the owning commands. Setupdots records successful initialization
locally and preserves later choices. This stage is not run on macOS. Hyprdots
continues to install and verify themes without carrying a preferred starting
theme or resetting selection during sync.

Appdots is required on every supported platform. On Omarchy
Linux, unattended mode includes Wikinotes, Hyprdots, Agentdots, and the `omarchy-theme-vault`
checkout automatically unless an explicit list overrides the defaults. Guided
mode offers these as optional choices; the macOS selector omits them. Hyprdots installs
its pinned themes without requiring the editable vault checkout; access to the
pinned sources is still required when Hyprdots is selected.

Setupdots owns `install.sh` for new-machine coordination and `doctor.sh`
for read-only verification. It will not add a routine `sync.sh` that repeats
installation. Existing repository sync commands and the `home-*` maintenance
commands remain the normal maintenance workflow.

Ongoing application configuration, package lists, desktop configuration, theme
contents, and agent skills stay in their owning repositories. The manifest
describes the desired build; `~/.dotfiles-env.sh` records repositories actually installed on a
machine. Each repository remains responsible for registering itself there.

## Private data: `backup.sh`

`./backup.sh` copies your private `~/Backups` folder to and from USB drives,
and writes installer images to them.
It is a manual command: the installer never runs it, and nothing from that
folder is ever stored in this repository.

### Operations

| Command | What it does |
| --- | --- |
| `./backup.sh` | Print the short menu of commands, in the order they are used (also `help`, `-h`, `--help`). |
| `./backup.sh help COMMAND` | Explain one command in full: its options, warnings, and what it changes (also `COMMAND --help`). |
| `./backup.sh help all` | Print every command's explanation, the exit codes, and the safety notes. |
| `./backup.sh write-image` | **Erase** one USB drive and write a bootable image to it: the newest Omarchy ISO in `~/Downloads` (offering to download the latest), or `--image FILE`. |
| `./backup.sh prepare` | **Erase** one USB drive and format it for backups: one exFAT partition labelled `BACKUP` with an empty `Backups` folder, ready for `save`. |
| `./backup.sh collect` | Refresh `~/Backups` from this machine: bookmarks, extension list, repository list, Git identity, SSH settings, fonts, keyboard firmware, and a start page. Needs no drive. |
| `./backup.sh status` | List the drives found, their size and free space, and how many files differ in each direction. Changes nothing. |
| `./backup.sh save` | Copy `~/Backups` to a USB drive. |
| `./backup.sh restore` | Copy one USB drive's files to `~/Backups`, creating the folder if it does not exist. |
| `./backup.sh apply` | Put what `collect` saved back onto this machine: bookmarks, fonts, Git identity files, SSH settings, and (when asked) repositories. Needs no drive. |

### Options

| Option | Effect |
| --- | --- |
| `--drive PATH` | Use this mounted drive instead of detecting drives. Repeat it for several. With `prepare` and `write-image` it may also be a device such as `/dev/sdb`. |
| `--all` | With `save`: write to every detected drive without choosing. |
| `--yes` | Do not ask before copying. |
| `--force` | With `--yes`: also go ahead when the destination looks newer. |
| `--mirror` | After copying, delete files that exist only at the destination. |
| `--delete-extras` | With `--yes` and `--mirror`: allow that deletion without asking. |
| `--clone-repos` | With `apply`: clone the saved repositories that are missing on this machine. |
| `--label NAME` | With `prepare`: the drive's new name, 1 to 11 letters, digits, `-` or `_` (default `BACKUP`). |
| `--image FILE` | With `write-image`: the image to write instead of the newest Omarchy ISO in `~/Downloads`. |
| `--erase-ok` | With `--yes` and `prepare` or `write-image`: allow erasing without asking. Any warning (a drive that is not empty, an image with no checksum) also needs `--force`. |

### What `collect` gathers

Run `./backup.sh collect` before `save`. It reads from this machine and writes
only inside `~/Backups`, replacing only files it generated itself.

| Goes to | What |
| --- | --- |
| `Browser/bookmarks-<browser>-<profile>.html` | Bookmarks from Chromium, Chrome, or Brave, in the format every browser can import. A `.json` copy beside it is the browser's own file, which `apply` uses. |
| `Browser/extensions-<browser>-<profile>.txt` | Each installed extension's name and the page to reinstall it from. |
| `Machines/<kind>/repositories.tsv` | Every Git repository under `~/Projects`: folder, remote URL, branch. |
| `Machines/<kind>/git-identity.txt` | The name and e-mail this machine commits with, plus any `~/.gitconfig.home` or `.work` file. |
| `Machines/<kind>/ssh/` | SSH `config` and `known_hosts`. No keys. |
| `Fonts/` | Fonts installed by hand in `~/.local/share/fonts`. |
| `Keyboard/firmware/` | Keyboard firmware files found in `~/Downloads`. `Keyboard/layout.txt` is yours to fill in with your layout link; it is never overwritten. |
| `START-HERE.md` | Steps for a new machine: make an SSH key, clone Setupdots, install, restore. |

**SSH keys are never saved,** public or private. Each machine makes its own
key: it never leaves that machine, and a lost machine is cut off by removing
one key from GitHub. `START-HERE.md` has the two commands.

**Fonts** here means font files you installed by hand. Fonts that come from
packages are installed by Appdots' package lists and are not copied.

`<kind>` is `omarchy`, `macos`, or `linux`. Machines of one kind are meant to
be identical, so their records share one folder and the most recent `collect`
wins; nothing is kept per machine name.

### What `apply` does

Run `./backup.sh apply` on a machine after `restore`. It asks once, then
replaces the browser's bookmarks with the saved ones and, for everything else,
fills in what is missing and leaves alone anything already there.

| Item | What happens |
| --- | --- |
| Bookmarks | Each saved profile replaces that profile's local bookmarks. On Omarchy, if only one default profile was saved for Google Chrome and Chromium, both browsers receive it. If both were saved, each gets its own. The previous local file is kept as `Bookmarks.before-apply` in the profile. When a change is needed, `apply` offers to close the browser and its web apps (`--yes` accepts). |
| Extensions | Cannot be installed for you; the saved list and its links are pointed out. |
| Fonts | Copied into `~/.local/share/fonts` and the font cache refreshed. |
| Git identity files | `~/.gitconfig.home` and `.work` installed only if missing. |
| SSH | `~/.ssh/config` installed only if missing; saved known hosts added without duplicates. No keys. |
| Repositories | Missing ones are listed with their URLs; `--clone-repos` clones them. |

For a profile with encrypted local bookmarks, `apply` points you to the
HTML import. Open that profile in Chrome or Chromium, press Ctrl+Shift+O,
and choose **Import bookmarks** from the bookmark manager's menu.

### How it behaves

- **Layout:** each drive keeps the files in a top-level `Backups` folder.
- **Which drives:** only mounted storage drives are listed, never other USB
  devices such as a webcam. With one drive plugged in, it is used. With
  several, they are listed by number and you choose; `restore` takes exactly
  one. Read-only drives (installer media, locked cards) are marked and are
  never saved to.
- **What is copied:** new files, and files that are newer at the source. A
  newer file is never overwritten by an older one.
- **Preview and confirmation:** you see how many files would be copied, the
  first ten names, and how many exist only at the destination, then confirm.
- **Free space:** a drive that cannot hold the files is refused before
  anything is copied, and nothing is created on it.
- **Wrong direction:** if the side you are copying to holds newer versions of
  some files, a warning says how many, names the other command, and asks
  again. With `--yes` it stops unless you add `--force`.
- **Nothing is deleted** unless you add `--mirror`.
- **No encryption:** the drive is as readable as any other.

### A clean copy with `--mirror`

`./backup.sh save --mirror` (or `restore --mirror`) makes the destination
identical to the source. It copies first, then lists the files that exist only
at the destination and deletes them.

- You confirm the deletion separately by typing `delete`; pressing Enter
  keeps the files.
- It refuses if the source is empty, or if more than half of the destination's
  files would be deleted. Either usually means the wrong direction or drive.
- The wrong-direction warning comes first, so a mirror towards the newer side
  stops before anything is removed.
- `--yes` alone never deletes; unattended use needs `--delete-extras` too.
- Deletion is permanent: these drives have no recycle bin.

### Preparing a new drive with `prepare`

`./backup.sh prepare` turns a USB drive into a backup drive, so you do not
have to remember `lsblk`, `wipefs`, `sfdisk`, and `mkfs.exfat`:

1. It lists only USB drives that are safe to erase. Internal disks, any drive
   this system is running from (mounted anywhere outside the removable-media
   folders, swap, or an unlocked encrypted volume), read-only drives, and empty
   card readers never appear. With several drives you choose one by number;
   it never erases more than one at a time.
2. It shows the drive's size, model, partitions, and where it is mounted, then
   warns loudly about what would be lost: a `Backups` folder (with its file
   count and newest date), any other files (listing the top level), contents
   it cannot read, and a size over 1 TB.
3. Nothing is erased until you type `erase`. With `--yes` it also needs
   `--erase-ok`, and a drive that is not empty needs `--force` as well.
4. It asks for your sudo password once, unmounts the drive, wipes it, creates
   one GPT partition, formats it as exFAT, mounts it again, and creates the
   `Backups` folder. Then run the `save` command it prints.

If you prepare several drives, give each its own name with `--label` (for
example `BACKUP2`) and write it on the drive. Two drives with the same name
are mounted as `BACKUP`, `BACKUP1`, and so on in the order they are plugged
in, so a `--drive /run/media/.../BACKUP` path can name a different drive next
time. Plain `save` lists the drives to choose from and `save --all` uses them
all, so `--drive` is rarely needed.

exFAT is used because Linux, macOS, and Windows can all read and write it, and
it has no 4 GB file-size limit. On macOS the same steps use `diskutil
eraseDisk` (not yet tried on a Mac).

### Writing an installer with `write-image`

`./backup.sh write-image` makes the USB stick a new machine is installed
from, replacing `dd` by hand:

1. It picks the image: `--image FILE`, or the newest `omarchy-VERSION-x86.iso`
   in `~/Downloads`. It checks omarchy.org for a newer version and offers to
   download it (with `.sha256` beside it); offline, it uses what is there.
   ARM ISOs, or any other image, need `--image`.
2. It compares the image with its published SHA-256 (`FILE.sha256` beside it,
   or the one on `iso.omarchy.org`) before touching a drive. A mismatch stops
   it; an image with no checksum is a warning.
3. It lists and confirms drives exactly as `prepare` does (below). An old
   installer stick needs no warning, since an image is read-only and holds
   nothing else; when it already holds the same image, it says so.
4. It asks for sudo once, unmounts the drive, wipes its old partition
   tables, writes the image with `dd`, reads the drive back to compare it
   with the image, and powers the drive off.

The stick holds only the image; the rest stays unused. Keep installer and
backup drives separate: rewriting the image would destroy a backup beside it.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Done, nothing to do, or you declined a question. |
| 1 | A drive did not have enough free space, an image did not fit, or a step failed (such as a write that did not read back the same). |
| 2 | Wrong arguments, or a choice was needed and none was given. |
| 3 | Stopped at a safety check: the destination looked newer, a mirror deletion was refused or not allowed, `prepare` or `write-image` was not allowed to erase, or an image did not match its checksum. |
| 4 | Something is missing: no drive, no `Backups` folder, a read-only drive, `rsync`, a disk tool, an image, or administrator rights for `prepare` or `write-image`; or the named drive cannot be erased. |

See [ADR-0004](docs/adr/0004-manual-backups-helper.md) for why this lives here.

Personal files, credentials, browser profiles, and bookmarks stay on external
storage and are restored manually. Setupdots may print a reminder, but it does
not discover, copy, export, or upload those payloads. Any private launcher kept
on the external device should invoke this repository rather than carry a second
implementation.

The [implementation brief](docs/plans/new-machine-install.md) records Jellyfish,
FiraCode, keyboard flashing access, safe package upgrades, and local Git
identities. FiraCode applies to monospace contexts on Omarchy Linux only and is
owned by Hyprdots (its font convergence brief). Initial appearance is now explicitly
a one-time Setupdots responsibility.
