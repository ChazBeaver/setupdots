# Task brief: owner-defined install profiles and add-on groups

Status: implemented in the working trees on 2026-11-28 with isolated-fixture
evidence; no commit, and no real installation on a Raspberry Pi, other Linux,
macOS, or a fresh VM. See "Completion evidence" and "Deviations".
Extends [the new-machine brief](new-machine-install.md); that brief's
requirements stay in force unless this one names a change.

## Outcome

Setupdots can install a chosen *style* of setup, not only a chosen set of
repositories. The usual case stays the full Omarchy or macOS build. A lighter
build can put shell essentials, and optionally Wikinotes and DevOps tools, on a
Raspberry Pi or another homelab operating system from the same Appdots
checkout. Each repository owns its own menu; Setupdots only clones
repositories, passes the choice through, logs, and verifies.

## Inputs

User request of 2026-11-28: give every repository's installer options, keep
each repository responsible for its own installation, keep Setupdots a caller,
keep one set of configs in one repository (no new repository), and update the
agent files afterward.

Decisions the user settled in that conversation:

- **Lite contents:** zsh, zsh-autosuggestions, zsh-autocomplete, bash, starship,
  fzf, eza, bat, tree, jq, yq, git, ripgrep, yazi, with their configs.
- **Neovim is not in lite.** It is a separate add-on.
- **DevOps is an add-on**, never part of `full`: kubectl, terraform, ssh, helm,
  k9s, podman, ansible, AWS CLI, github-cli. It supports Homebrew from the
  start.
- **Everything else installs as it does today** under the normal install.
- **Add-ons can be installed at any later time**, not only at first install.
- **Lists must be trivial to edit:** plain lists of application names, moved
  between groups by moving a line. No code to read to change membership.
- **A dependency checker** reports missing programs on any operating system.

Existing decisions this touches: [ADR-0001](../adr/0001-coordinate-repository-installation.md)
(Setupdots invokes owner entry points; macOS and Omarchy only), the
[manifest contract](../../config/README.md), and Appdots' `AGENTS.md` rule
against declaring packages Omarchy already provides.

## Vocabulary (move to the glossaries when implemented)

- **Group:** a named set of applications and their configs owned by one
  repository, for example `base`, `editor`, `devops`, `desktop`.
- **Profile:** a named list of groups. `lite` = `base`; `full` = `base`,
  `editor`, `desktop`. `full` is the default.
- **Add-on:** a group that no profile includes and that is requested
  explicitly, for example `devops`. `editor` is an add-on to `lite`.
- **Applied selection:** the profile and add-ons installed on this machine,
  recorded locally outside Git so sync and doctor check the right set.
- **Requirement:** a program a group needs, identified by its command name.
- **Package mode:** `install` (use the native package manager) or `check`
  (install nothing, report missing requirements).
- **Build:** a Setupdots preset naming repositories and the profile and
  add-ons to pass to each.

## Scope and authorization

Planning only is authorized. No commits, installs, or sync runs.

### Appdots (most of the work)

1. **Editable lists.** Replace the package arrays in `packages/linux/core.sh`
   and `packages/macos/core.sh` with plain data:
   - `packages/groups.txt`: `[group]` headings, one application name per line,
     `#` comments. Moving an application between groups is moving one line.
   - `packages/profiles.txt`: one line per profile, `name = group group`.
   - `packages/names.tsv`: exceptions only, for an application whose command
     or per-manager package name differs from its list name (for example
     `ripgrep` → command `rg`; `neovim` → command `nvim`; a Homebrew cask).
   Installer code reads these files as data and never sources them.
2. **Declare every requirement**, including programs Omarchy's base provides
   (fzf, eza, bat, jq, git, ripgrep, fd) and ones undeclared today (eza on
   macOS, neovim on Linux, tree on Linux). Install mode installs only what is
   absent. This retires the "do not duplicate Omarchy's manifest" rule.
3. **Installer options** on `install.sh`, keeping `--check`,
   `--non-interactive`, and `--log-dir`:
   `--profile NAME`, `--with GROUP`, `--without GROUP`,
   `--packages install|check`, and read-only `--list` (profiles, groups, and
   their contents in a stable machine-readable form).
4. **Add-ons later.** `./install.sh --non-interactive --with devops` on an
   installed machine adds that group and updates the applied selection.
   `--without` removes a group from the applied selection and unlinks its
   configs; it does not uninstall packages.
5. **Group-aware linking.** Map each managed path under `active/` and `bin/`
   and each `system/` script to a group. Sync links only the applied groups.
   A fixture fails if any managed path has no group.
6. **Applied selection** stored under the user's state directory. `sync.sh`
   and `doctor.sh` read it. No record means `full`, so existing machines
   behave exactly as before.
7. **Generic platform tier.** On a Linux that is neither Arch nor Omarchy,
   default to `--packages check`, link configs, and report missing
   requirements with their versions where a minimum matters (Neovim).
   `--packages install` on a platform with no backend fails closed. No apt
   backend in this change.
8. **Shell guards.** Confirm zsh modules load cleanly when desktop tools
   (herdr, ghostty) are absent; guard those that do not.
9. **Doctor.** Replace the package-set diff with: every requirement of the
   applied selection is present, and every applied config is linked.

Initial group contents:

| Group | Applications |
| --- | --- |
| `base` | zsh, zsh-autosuggestions, zsh-autocomplete, zsh-syntax-highlighting (macOS), bash, starship, fzf, eza, bat, tree, jq, yq, git, ripgrep, yazi; shell, starship, git, and yazi configs; default-shell script |
| `editor` | neovim, fd, tree-sitter CLI, C compiler; nvim config |
| `devops` | kubectl, terraform, ssh (check only), helm, k9s, podman, ansible, AWS CLI, github-cli |
| `desktop` | ghostty, herdr, fonts, keepassxc, libreoffice, opencode, tuicr, python-virtualenv, cava, cmatrix, rectangle, aerospace; their configs, bin scripts, herdr integrations, macOS defaults |

### Hyprdots

- Stays Omarchy-only and all-or-nothing for config, themes, and plugins.
- Its personal desktop packages become one optional group; `full` (default)
  includes it. Same `--profile`, `--with`, `--without`, `--list` options.
- Move `terraform` and `github-cli` to Appdots' `devops` group.

### Wikinotes and omarchy-theme-vault

- A single `full` profile. Accept `--profile full` and `--list` so the calling
  contract is uniform; reject unknown names.

### Setupdots

- `config/builds.tsv`: build name, repository, profile, add-ons. Initial
  builds: `omarchy-full`, `macos-full`, `homelab-lite`.
- `install.sh` and `plan.sh` accept `--build NAME`; per-run overrides for
  profile and add-ons. Validate every name against the owner's `--list` before
  any installation. Setupdots never stores group contents.
- New platform class for other Linux: only repositories and profiles that
  declare support are eligible; Hyprdots, the theme vault, OS preparation, and
  initial preferences are skipped there.
- Wikinotes changes from `required` to `default` so a build can omit it.
- Run records include the build, profile, and add-ons passed to each owner.
- Record the platform change and the build concept in a new ADR that amends
  ADR-0001. Update the manifest contract and glossary.

### Guidance updates (last, after behavior exists)

- Appdots, Hyprdots, Wikinotes, theme vault: `AGENTS.md`, `INSTALL.md`,
  `README.md`/`MANUAL.md` where they describe packages or installation.
- Setupdots: `AGENTS.md`, `README.md`, `GLOSSARY.md`, `config/README.md`, ADR.
- Agentdots: the repository table in the global instructions, if any row's
  ownership or command description changes.

### Order of work

1. Appdots data files, requirement checker, and doctor, with `full` unchanged.
2. Appdots groups, profiles, applied selection, group-aware linking, add-ons.
3. Appdots generic platform tier.
4. Hyprdots optional package group; uniform options in the two small repos.
5. Setupdots builds, platform class, validation, run records, ADR.
6. Guidance updates in every repository.

## Acceptance criteria

- C1: With no options, Appdots installs and links exactly what it does today
  on Omarchy and macOS; a machine with no applied-selection record is treated
  as `full`.
- C2: Moving one application name between groups in `groups.txt` changes what
  each profile installs and checks, with no other edit.
- C3: `--profile lite` installs and links only the `base` group; no desktop,
  editor, or devops package or config is installed or linked.
- C4: `--with devops` works at first install and on an already installed
  machine, with any profile, and `full` alone never installs devops.
- C5: After a lite install, `sync.sh` links only applied groups and
  `doctor.sh` passes without reporting unapplied groups as drift.
- C6: On an unrecognised Linux, Appdots links applied configs, installs no
  packages, lists each missing requirement, and exits nonzero while any is
  missing; `--packages install` there fails before changing anything.
- C7: A new interactive zsh on a lite install starts without errors from
  absent desktop tools.
- C8: `--list` output is stable and sufficient for Setupdots to validate
  profile and group names; unknown names are rejected with exit 2 before any
  change, in every repository.
- C9: Setupdots `--build NAME` passes the declared profile and add-ons to each
  owner, rejects names an owner does not list, and contains no application or
  package names of its own.
- C10: On other Linux, Setupdots offers only eligible repositories, never
  clones or runs Hyprdots or the theme vault, and skips OS preparation and
  initial preferences; unknown non-Linux platforms still fail closed.
- C11: A build can omit Wikinotes; when selected it installs as today.
- C12: Hyprdots' default install is unchanged; its optional package group can
  be excluded without affecting config, themes, or plugins.
- C13: Each program is declared by exactly one repository.
- C14: Agent files, install docs, glossary, and ADRs describe the implemented
  behavior, and the retired Omarchy-duplication rule is removed.

## Verification

| Criteria | Check |
| --- | --- |
| C1–C5, C7, C8 | Appdots `./test.sh` fixtures with stubbed package managers and explicit roots; `./doctor.sh` on the working machine for C1. |
| C6 | Fixture with a stubbed unrecognised platform; later a real Raspberry Pi or Debian VM run. |
| C9–C11 | Setupdots `./test.sh` coordinator fixtures and `plan.sh` previews. |
| C12 | Hyprdots `./test.sh` and `./doctor.sh`. |
| C13 | A fixture or review comparing the repositories' declared lists. |
| C14 | Document review against implemented behavior; relative links. |

Fixtures are not evidence of real package transactions. A real lite install
belongs on a disposable device or VM, never the working machine.

## Open questions

None. Settled by the user on 2026-11-28:

1. **Terraform and github-cli move** from Hyprdots to Appdots' `devops` group.
   `full` no longer installs them, so the `omarchy-full` build passes
   `--with devops` to Appdots to keep the main desktop as it is today.
2. **Podman is the devops container tool**, chosen for security: it runs
   without a root daemon and rootless by default. Omarchy's base already
   installs Docker; Appdots does not remove, declare, or check it.
3. **Devops supports Homebrew from the start**, alongside pacman.

## Completion evidence

Recorded by the implementer on 2026-11-28; an independent review follows
separately. PASS here means the named isolated fixture or read-only check
passed on the working Omarchy machine. Nothing was installed anywhere.

| Criterion | Verdict | Evidence |
| --- | --- | --- |
| C1 | PASS (fixture, Linux) | Appdots `tests/groups.sh` full sync links every managed item with no record; `./doctor.sh` symlink check passes on the working machine. macOS behavior is NOT VERIFIED on a Mac. |
| C2 | PASS | `tests/groups.sh` moves one line in a copied `groups.txt`. |
| C3 | PASS (fixture) | `tests/groups.sh` lite sync and link count. |
| C4 | PASS (fixture) | `tests/install-entrypoint.sh` add-on accumulation; `tests/groups.sh` asserts `full` excludes `devops`. |
| C5 | PASS (fixture) | `tests/groups.sh` doctor on a lite home; leftover link is drift. |
| C6 | PASS (fixture) | `tests/groups.sh` check-mode bootstrap with forbidden-command stubs; `tests/packages.sh` report-only doctor. Real Pi run NOT VERIFIED. |
| C7 | PASS (fixture) | Reviewer started `zsh -i` in a lite fixture home without the desktop tools: no startup errors. `tests/groups.sh` checks that Git commits and `EDITOR` work without Neovim. |
| C8 | PASS (fixture) | Entry-point and `profile-contract.sh` suites in all four owners. |
| C9 | PASS (fixture) | Setupdots `tests/coordinator.py` option-passing and names-only tests. |
| C10 | PASS (fixture) | `tests/coordinator.py` other-Linux tests. |
| C11 | PASS (fixture) | `tests/coordinator.py` `test_wikinotes_can_be_omitted`. |
| C12 | PASS (fixture) | Hyprdots `tests/unattended-packages.sh`; `doctor/packages.sh` on the working machine. |
| C13 | PASS | Hyprdots `doctor/packages.sh` overlap check reads Appdots' `--list`; passes on the working machine. |
| C14 | PASS (review) | Agent files, install docs, glossary, and ADR-0003 updated in each repository. |

## Independent review (2026-11-28)

A separate agent re-ran every suite and tested C1–C14 with its own fixtures.
It confirmed the criteria on Linux fixtures and found defects that were then
fixed and covered by tests: several groups failing to resolve under the
scripts' newline `IFS` on awks that reject a newline in a `-v` value (the
default `full` install on macOS would have installed nothing and reported
success); an intermittent false "group not selected"; a selection record
naming an unknown profile failing silently; base-group configs that required
Neovim; an owner `--list` that hangs or prints garbage; a build giving a
profile to an entry point without options; and hand-edited records with CRLF
or no final newline. Its remaining "not verified" items match the limits
below: no real macOS, Bash 3.2, Homebrew, Raspberry Pi, or package transaction
was exercised.

## Follow-up requested by the user (2026-11-28)

- **Fully unattended option:** `--non-interactive` remains and never prompts.
  `scripts/unattended-sudo.sh enable|disable|status` grants or removes
  password-free sudo for a machine that does not already have it. Hyprdots
  and the Omarchy update still need a desktop session by design.
- **Sudo once:** a manual `./install.sh` in Appdots or Hyprdots, and an
  attended Setupdots run (a bare build name or `--guided` at a terminal), ask
  for the password once and keep the authorization alive until the run ends.
  `--non-interactive` still never prompts. Agentdots stays Omarchy-only by
  the user's choice: no agent skills on macOS for now.
- **One convention everywhere:** every repository has `install.sh`,
  `doctor.sh`, and `test.sh`, plus `sync.sh` where there is something to
  re-apply (Appdots, Hyprdots, Agentdots). Agentdots gained an `install.sh`
  that runs its sync and doctor, so Setupdots no longer special-cases it.
  Wikinotes and the theme vault gained `test.sh`; Wikinotes' doctor also
  checks that `fzf` is present.
- **Fewer commands:** `bootstrap.sh` is gone from Appdots and Hyprdots; its
  steps run behind `./install.sh` (`scripts/install-steps.sh`). Backup, plugin
  setup, and initial-preferences scripts moved under `scripts/`. Each owner's
  user commands are `install.sh`, `sync.sh`, and `doctor.sh` (plus
  `themes.sh` in Hyprdots). `./install.sh reinstall` repeats the install for
  the current selection.
- **Wikinotes is in the lite builds** (`homelab-lite`, `homelab-devops`).
- **Groups renamed:** `base` is now `core` and `desktop` is now `workstation`.
  `lite` = `core`; `full` = `core`, `editor`, `workstation` (everything except
  `devops`). Earlier sections of this brief use the old names.

- **Appdots works without Omarchy:** an apt backend installs on Debian,
  Ubuntu, and Raspberry Pi OS (`packages/linux/apt.sh`, the `apt` column of
  `packages/names.tsv`). Applications apt does not carry are marked `manual`
  and reported. Verified with stubs only; apt names are NOT VERIFIED on a
  real Debian system.
- **Simple manual commands:** every owner accepts `./install.sh list`,
  `./install.sh PROFILE`, `./install.sh add GROUP`, `./install.sh remove
  GROUP`, and `./install.sh check`; a manual run may prompt for sudo, and
  `--non-interactive` gives the unattended run Setupdots uses. Setupdots
  accepts `./install.sh list` and `./install.sh BUILD`.
- **Decided by the user:** applications a package manager does not carry are
  only reported for hand installation. No download fallback is to be built;
  it was judged too much upkeep.
- The unused keepassxc overlap allowance in Hyprdots was removed.

## Deviations from this brief

- **The undeclared-package report stayed.** The brief said to replace Appdots'
  package-set diff. Missing-requirement checks were replaced as planned, but
  the existing "installed but not declared" report for pacman and Homebrew was
  kept, because it is existing behavior the default install should preserve.
- **Build file columns.** `config/builds.tsv` has a platform column in
  addition to build, repository, profile, and add-ons, and a fourth build,
  `homelab-devops`, was added.
- **Builds decide the default repository list.** Without `--select`, the
  build's rows (plus required rows) are installed; the manifest's `default`
  policy now means "part of its platform's full build".
- **Check mode skips system scripts.** On a report-only platform Appdots does
  not change the login shell; doctor reports it until the user runs `chsh`.
- **Agentdots stays Omarchy-only** in the manifest; it was not evaluated on
  other platforms.
- **`ssh` is check-only everywhere**, as planned; it is never installed.
- **A requirement with a command is met by that command on `PATH`.** macOS's
  own `git` or `jq` therefore suppresses the Homebrew formula.
- **The selection is recorded before installation runs**, so a failed install
  leaves the requested selection recorded and doctor reports against it.
- **`tree` is newly required on this machine.** It is in the `base` group at
  the user's request and is not installed here, so Appdots' doctor now reports
  it until it is installed.
- **macOS package names are unverified.** Homebrew names in
  `packages/names.tsv` (for example `hashicorp/tap/terraform`,
  `tree-sitter-cli`, `kubernetes-cli`) were not checked against a Mac.
