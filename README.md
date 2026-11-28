# Setupdots

Setupdots coordinates a personal setup on macOS or a freshly installed Omarchy
Quattro system. It brings together the repositories under `~/Projects/home`,
runs their own installers in dependency order, and checks whether the requested
setup is complete.

**Current status:** guided repository selection and unattended owner installation
are implemented for macOS and Omarchy Linux. Linux OS preparation is an explicit
manual checkpoint. No fresh-machine VM installation has been verified.

On Linux, first complete the supported update in a terminal:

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

On detected Omarchy Quattro, non-interactive mode automatically includes
Appdots, Wikinotes, Hyprdots, Agentdots, and the editable theme vault. No
`--select` list is needed for the full build. Linux without Omarchy is rejected.

Use `--guided --system-ready` for terminal repository selection. Guided mode
asks only which optional repositories to install; owner installation then uses
the same unattended path. Appdots and Wikinotes are always included. On macOS,
run `./install.sh --non-interactive` or `--guided`; all Linux-only components and
OS preparation are skipped. Homebrew, Python 3, zsh, and non-interactive cask
privileges must be prepared as documented by Appdots.

For a read-only preview, use `./plan.sh --non-interactive` or `./plan.sh --guided`.
An explicit `--select` list replaces the platform defaults while always keeping
Appdots and Wikinotes: for example, `--select hyprdots` adds only Hyprdots, and
`--select appdots,wikinotes` requests only the required pair. Empty lists are
rejected. Add `--initialize` to installation only when explicitly initializing Jellyfish and
gapless/borderless appearance with Hyprdots selected. Later choices survive reruns.

All selected checkouts and owner `--check` entrypoints are checked before any
owner installation. Git authentication/host keys and required non-interactive
privileges must already work. Setupdots never grants privileges or supplies
passwords. Agentdots keeps its existing `sync.sh` plus doctor contract.

Runs use private directories under `~/.local/state/setupdots/runs/` (or
`$XDG_STATE_HOME/setupdots/runs/`). Each contains `output.log`, `result.json`,
and the owner installers' logs under `owners/`. The result records attempted
stages, revisions, explicit skips, and exit codes. These records never cause a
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
- [Implementation brief](docs/plans/new-machine-install.md): requirements,
  installation order, outstanding decisions, and acceptance checks.
- [Repository manifest](config/repositories.tsv) and its
  [contract](config/README.md): the initial component selection and existing
  entry points.
- [Agent instructions](AGENTS.md): how to work in this repository.
- [Glossary](GLOSSARY.md): the small shared vocabulary used by the plan.

## Intended workflow

Start on supported macOS or with Omarchy already installed and a working Linux
user session. Clone Setupdots, review the selected components, and run its
`install.sh`. Appdots and Wikinotes always install. Hyprdots, Agentdots,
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

Appdots and Wikinotes are required on both supported platforms. On Omarchy
Linux, unattended mode includes Hyprdots, Agentdots, and the `omarchy-theme-vault`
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

## Private data

Personal files, credentials, browser profiles, and bookmarks stay on external
storage and are restored manually. Setupdots may print a reminder, but it does
not discover, copy, export, or upload those payloads. Any private launcher kept
on the external device should invoke this repository rather than carry a second
implementation.

The [implementation brief](docs/plans/new-machine-install.md) records Jellyfish,
FiraCode, keyboard flashing access, safe package upgrades, and local Git
identities. The breadth of FiraCode selection remains to be settled before its
dependent desktop behavior is implemented. Initial appearance is now explicitly
a one-time Setupdots responsibility.
