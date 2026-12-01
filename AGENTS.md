# Setupdots agent instructions

Setupdots owns new-machine coordination: it clones the personal repositories
and runs each one's own installer in the chosen style. Read
[README.md](README.md) for the current implementation status,
[ADR-0001](docs/adr/0001-coordinate-repository-installation.md) before changing
repository ownership or installation order, and
[ADR-0003](docs/adr/0003-owner-profiles-and-builds.md) before changing builds,
profiles, or supported platforms. Global instructions remain owned
by Agentdots; this file adds only Setupdots-specific rules.

## Where work belongs

- Extend the owning repository's installer for its packages, configuration,
  backups, registration, and diagnostics. Setupdots invokes those entry points;
  it does not copy their implementation or repair their files directly.
- Setupdots owns one-time initial preferences, including the first theme choice.
  Apply them through existing owner commands after installation, following
  [ADR-0002](docs/adr/0002-own-initial-preferences.md). Keep theme pins, staging,
  activation checks, and ongoing configuration in their existing owners.
- Read [the implementation brief](docs/plans/new-machine-install.md) before
  implementing the new-machine workflow. Keep accepted requirements separate
  from open decisions and proposed designs.
- The commands meant for the user are `install.sh`, `doctor.sh`, `plan.sh`
  (preview), `prepare-system.sh` (Omarchy update), and `backup.sh`. Scripts that those
  call, such as `scripts/initial-preferences.sh`, live under `scripts/` or
  `lib/`. Do not add another top-level script without a decision from the user.
- `backup.sh` is the user's manual copy of `~/Backups` to and from USB
  drives ([ADR-0004](docs/adr/0004-manual-backups-helper.md)). Never call it
  from the installer, never run `save` or `restore` yourself unless the user
  asks in that conversation, and never put anything from that folder (names
  included) in this repository, a log, or a test. `status` is read-only.
  It deletes only under `--mirror`, after the copy, with a typed
  confirmation and the refusals in the README; do not loosen those, and never
  run `--mirror` or `--delete-extras` yourself. `prepare` erases a whole
  drive: never run it with `--erase-ok` yourself unless the user names that
  drive for erasing in that conversation, keep internal and in-use disks off
  its list (`lib/usb_disks.py`), and keep its typed `erase` confirmation.
  `write-image` shares that drive selection and consent and the same rule:
  never run it with `--erase-ok` yourself, and keep its SHA-256 check before
  any erase and its read-back after writing. Keep the README's operations
  tables in step with the script. `collect` reads the machine and writes only
  into `~/Backups`; it must never copy an SSH key, public or private, and
  never write what it gathers anywhere in this repository.
  Its records are grouped by machine kind (`omarchy`, `macos`, `linux`), not
  by machine name. `apply` writes into the user's home: saved bookmarks replace the browser's
  (the user treats the saved copy as the single source of truth) but never
  while that browser is running (apply asks to close it first; web apps keep
  Chromium running after its windows close); everything else only fills in what is missing. Never run `apply`
  yourself unless the user asks in that conversation.
- Use [GLOSSARY.md](GLOSSARY.md) for domain terms,
  `docs/adr/` for significant architectural decisions, and `docs/plans/` for
  task requirements. Repository-specific procedures belong in `.agents/skills/`
  only when there is an actual reusable procedure to document.
- The [manifest contract](config/README.md) governs `config/repositories.tsv`
  and `config/builds.tsv`. Record existing entry points until their
  replacements actually exist. Do not duplicate package lists or Hyprdots'
  theme/plugin source pins here.
- Every repository is installed through its own `./install.sh` with the same
  options (`--check`, `--non-interactive`, `--log-dir`, `--profile`, `--with`,
  `--list`). Do not special-case a repository in the coordinator or call
  another script of its; if an owner lacks something, add it to that owner's
  `install.sh`.
- A build names repositories, one profile, and add-on groups per repository,
  and nothing else. What a profile or group contains is the owner's: change
  it in that repository's lists (Appdots: `packages/groups.txt` and
  `packages/profiles.txt`), never by listing applications here. A new style of
  install is a new build row, plus a new profile or group in the owner if one
  is needed. Validate names against the owner's `./install.sh --list`.

## Implementation rules

- Support macOS, Omarchy Linux, and other Linux; fail closed on any other
  operating system. Omarchy stages (the OS-update checkpoint, Hyprdots, the
  theme vault, Agentdots, initial preferences) run only on an installed
  Omarchy system and must be filtered out elsewhere before clone or
  execution. Other Linux runs only `platform=all` repositories. Keep OS
  installation, personal-data restoration, firmware flashing, and routine
  maintenance outside this coordinator's execution path.
- Treat manifests as data. Validate repository names, sources, and script
  paths; use argument arrays. Never source a manifest or execute it with `eval`.
- Reuse existing checkouts without implicit pulls, resets, branch changes, or
  overwrites. Detect unexpected origins and explain how to resolve them.
- Store run records outside Git, under the user's state directory. Revalidate
  ongoing component postconditions on retry; a recorded success is not current
  proof. Completed initial preferences record past initialization, not settings
  to enforce forever. Preserve subsequent choices and require explicit intent
  to initialize or reapply; missing records alone do not prove a fresh machine.
- Two ways to run, one set of stages. Attended (a bare build name or
  `--guided` at a terminal) asks for sudo once, keeps it alive, skips the
  owners' unattended pre-check, and runs each owner's `./install.sh` words in
  the terminal. Unattended (`--non-interactive`, or no terminal) never prompts.
  Never read, store, or pass a password; only `sudo -v` asks for it.
  `scripts/unattended-sudo.sh` is the one place that grants password-free
  sudo, only when the user runs it with sudo; never run `enable` or `disable`
  yourself, and never widen what it writes.
- Propagate failures. A missing required component, deferred activation, or
  failed doctor cannot become an overall success. Optional skips must be
  visible, and selecting an optional component makes its installation required
  for that run.
- `doctor.sh` must be read-only. Invoke component doctors directly; never call
  `home-doctor` from it, which could recurse through the installed registry.
- Use Bash with `set -euo pipefail` and `IFS=$'\n\t'` when adding shell scripts.
  Keep the initial implementation small; add shared helpers only for repeated
  behavior that actually exists.

## Verification

Run `./test.sh` for coordinator changes. Every platform uses unattended owner
entrypoints after selection. Omarchy Linux requires the manual OS-update
checkpoint and explicit `--system-ready` acknowledgement; readiness checks
still run. Use `./plan.sh --non-interactive --build NAME` for a read-only
preview of a build. Do not run a real installation or update on the working machine
for verification.
For documentation and manifest changes, check relative links, manifest rows
against the contract and available checkouts, the relative `CLAUDE.md` symlink,
and whitespace. Do not report missing future scripts as passing checks.

When executable behavior is introduced, provide `./test.sh` with isolated
fixtures. Accept explicit checkout, state, and configuration roots in testable
helpers; never repurpose `HOME`. Stub privileged, network, package, and desktop
commands so fixtures cannot change the workstation.

Run the owning repositories' tests for changed behavior and their read-only
doctors when relevant. A real installation belongs in a disposable fresh
Omarchy VM, followed by a rerun and failure/recovery checks. Never run bootstrap,
an OS update, or a firmware flash on the working machine merely to test code.
Record actual evidence against the brief's criterion IDs; use NOT VERIFIED
until the relevant implementation and checks exist.
