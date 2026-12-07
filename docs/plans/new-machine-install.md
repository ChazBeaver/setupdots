# Task brief: reproducible personal setup on Omarchy Linux and macOS

> Superseded in part on 2026-11-28 by
> [ADR-0003](../adr/0003-owner-profiles-and-builds.md) and the
> [install profiles brief](install-profiles.md): other Linux systems are now a
> supported platform, only Appdots is mandatory, and builds decide the default
> repositories and the profile passed to each. Statements below that Linux
> without Omarchy is rejected, or that Wikinotes is required, are history.

Status: implementation brief; coordinator ownership accepted on 2026-10-28.
Initial-preference ownership/lifecycle clarified on 2026-10-29; font scope
remains open. Guided coordination, macOS non-interactive coordination, and
preference initialization have isolated fixtures. Unattended Omarchy repository
coordination now has fixtures; a fresh-machine build remains NOT VERIFIED.

## Current milestone: owner installers first (2026-11-15)

The immediate deliverable is an unattended owner entrypoint in Appdots and
Hyprdots, plus unattended Wikinotes and theme-vault registration. The calling
contract is `./install.sh --non-interactive`, with read-only `--check`, private
logs, and failure exit codes. Each repository documents its prerequisites and
coverage in `INSTALL.md`. Registration-only doctors do not verify themes or
personal data. Existing bootstrap/sync implementations remain the owners.

The owner installers and Setupdots integration have isolated fixture coverage.
As accepted on 2026-11-16, this version uses a **manual OS-update checkpoint**:
complete `omarchy update` in a terminal (optionally through the logged
`prepare-system.sh` wrapper), reboot/restart if needed, then invoke the
installer with `--system-ready`. That per-run acknowledgement never bypasses
readiness checks or becomes a reusable success receipt. The installed updater
still has interactive restart/orphan helpers; Setupdots does not patch, mask,
or reimplement them. Fully automatic OS updates remain future work.

Both guided and non-interactive selection call the new owner installers with
`--check` and `--non-interactive`, collect private logs, propagate failures, and
verify owner doctors. Agentdots keeps `sync.sh`. Completion still requires a
fresh VM installation, rerun, and failure/recovery qualification; fixtures are
not evidence of successful real package transactions.

As accepted on 2026-11-24, non-interactive installation detects Omarchy Quattro
and includes Hyprdots, Agentdots, and the editable theme vault automatically,
alongside required Appdots and Wikinotes. An explicit `--select` list overrides
these defaults; guided mode retains repository choices. macOS still installs
only Appdots and Wikinotes by default, and Linux without Omarchy is rejected.

Personal-file transfer and browser bookmark import are deferred to a separate
future project milestone. No restore launcher or bookmark automation is part
of this deliverable. Earlier notes below describe possible future direction,
not authorization to add restoration to the current execution path.

## Outcome and inputs

A fresh Omarchy Quattro desktop or macOS machine can be configured through one
Setupdots entry point that invokes the owning repositories in the correct
order, reports incomplete work accurately, and can be rerun after a failure or
reboot. The result restores intentional configuration; it is not a disk image
or data backup.

Inputs: the user's Appdots/Hyprdots installation audit request, subsequent
rebuild preferences, and acceptance of a dedicated Setupdots repository. This
brief supersedes the earlier cross-repository plan stored in Hyprdots.
The subsequent request places one-time installation choices, including the
first selected theme, in Setupdots rather than Hyprdots.

Accepted requirements:

- Default appearance: the pinned `purple-jellyfish` theme, zero inner/outer
  gaps, and no window borders. No particular wallpaper inside
  that theme needs separate persistence. Setupdots applies these as initial
  preferences and preserves later user choices.
- Hyprdots installation must install FiraCode system-wide. Hyprdots sync must
  restore the chosen font configuration. The breadth of "everything FiraCode"
  remains an open question below.
- Preserve the ability to flash the ZSA Voyager, preferably from Chromium.
- Use Agentdots' existing `sync.sh` first-install command and its diagnostics.
- Keep Neovim versions unpinned; no new application or plugin lock policy is
  requested for this rebuild workflow.
- Do not persist Cloudflare DNS or the default Omarchy agent selection.
- Personal data, browser bookmarks, credentials, and restore payloads remain
  on external storage and are transferred manually. They must not enter any
  public repository or GitHub workflow.
- Keep the main Git configuration generic. Prompt locally for home/work
  identities and generate separate identity files rather than versioning values.
- Correct Appdots' database-refresh-without-upgrade behavior.

Read [Setupdots' ownership ADR](../adr/0001-coordinate-repository-installation.md),
[initial-preferences ADR](../adr/0002-own-initial-preferences.md),
[glossary](../../GLOSSARY.md), and [manifest contract](../../config/README.md).
Theme behavior remains governed by
[Hyprdots' glossary](https://github.com/ChazBeaver/hyprdots/blob/main/GLOSSARY.md),
[community checkout ADR](https://github.com/ChazBeaver/hyprdots/blob/main/docs/adr/0001-community-theme-checkouts.md),
and [theme-sync plan](https://github.com/ChazBeaver/hyprdots/blob/main/docs/plans/theme-sync.md).
Read the owning checkout before implementation. Do not change the real-clone
versus linked-vault distinction or edit the theme lock by hand.

## Scope and authorization

Setupdots coordinates two supported targets: macOS and Omarchy Linux. Appdots
and Wikinotes install on both. Hyprdots, Agentdots, and the editable Omarchy
theme vault are available only on Omarchy Linux; the platform gate must exclude
them on macOS before clone or execution. Other or unrecognized operating
systems fail closed. Component changes belong in the repositories named by the
ownership ADR. Cyberdots is outside the initial selection. No desktop
implementation or application configuration moves here. Setupdots owns the
values and scheduling of initial preferences, applying them through the
existing owners' commands rather than copying their machinery.

Setupdots now has guided installation and a read-only doctor. A real OS update,
reboot, firmware flash, or data restoration is not part of fixture verification.
Non-interactive macOS runs require Homebrew, Python 3, a zsh login shell, and
non-interactive sudo and Git authentication. Omarchy repository installation
requires the accepted manual OS-preparation checkpoint described above.

Extend existing mechanisms rather than adding parallel installers. No new
global agent guidance, theme checkout scheme, package-manager framework, or
backup system is required. Appdots and Wikinotes are required components on both
targets. On Omarchy Linux, guided mode offers Hyprdots, Agentdots, and the
editable theme vault as optional selections; on macOS those choices are absent.
The vault selection means the `omarchy-theme-vault` checkout; Hyprdots owns its
pinned theme installation.

## Entry points and execution order

Add `setupdots/install.sh` as the new-machine coordinator, `doctor.sh` for
read-only diagnostics, and `test.sh` for isolated fixtures. There is no routine
Setupdots `sync.sh`. Its doctor calls component doctors directly, never
`home-doctor`, which could recurse through Setupdots' registry entry.

The manifest records existing executable entry points, including Agentdots'
`sync.sh`. Missing future Setupdots scripts are not successful installation
steps.

### Installation modes

Version one supports both a guided terminal mode and a non-interactive mode.
Both use the same component manifest, repository installation stages, initial
appearance preferences, and completion checks. The mode changes how the build
selection is supplied, not what a selected repository means.

The guided Setupdots selector prompts only for which repositories to install.
It does not offer theme, opacity, gap, or border choices: the initial values in
ADR-0002 apply. In particular, Jellyfish stays the initial theme unless the user
later chooses otherwise through Omarchy. Repo-specific changes and maintenance
remain in the owning repositories; this selector only chooses which declared
repository installers Setupdots runs.

Appdots and Wikinotes are always selected on both supported targets and cannot
be deselected. On Omarchy Linux, Hyprdots, Agentdots, and the editable
`omarchy-theme-vault` checkout are optional guided choices. The macOS selector
must not show those Linux-only components. Non-interactive mode includes all
three automatically on detected Omarchy unless an explicit list overrides the
defaults; it cannot enable them on macOS.

Detect and validate the host before repository acquisition. Treat the supported
platforms as `macos` and `linux-omarchy`; reject unknown platforms. Every
manifest row marked `linux` is ineligible on macOS and must be filtered before
clone, preflight, or execution. On Linux, verify Omarchy compatibility before
running Hyprdots or initial Omarchy preferences. Report platform-ineligible
components as skipped, not installed or failed.

Non-interactive mode uses eligible required and default components when
`--select` is omitted. An explicit nonempty list replaces the defaults while
retaining required components; `--select appdots,wikinotes` requests only those
two. Optional components outside the defaults still require an explicit choice.
A mode is required. Neither mode supplies passwords or private
identity values. Guided mode prompts only for repository selection, then uses
the same unattended owner commands. Missing prerequisites fail visibly.

1. Detect the supported target and validate the manifest, required commands,
   repository locations, network, and authentication. On Omarchy Linux, also
   validate Omarchy compatibility, a usable session, and access to pinned
   theme/plugin sources, including the private vault. Display the selected and
   skipped stages and expected interactions. Clone missing selected repositories
   under `~/Projects/home`. Reuse valid existing checkouts without resetting
   changes, switching branches, or implicitly pulling a new revision. Validate
   origins and script paths; reject a conflicting directory rather than replace
   it. Filter Linux-only rows before any macOS clone or command.
2. On Omarchy Linux, complete the manual OS-update checkpoint above before
   repository installation. `prepare-system.sh` runs only the supported updater
   and read-only readiness check, logging failures and returning 3 when a reboot
   or session restart is needed. No old run record can authorize package work.
3. Preflight all selected owner `install.sh --check` entrypoints. Run Appdots
   and Wikinotes `install.sh --non-interactive`, followed by their doctors.
4. On Omarchy Linux, invoke Hyprdots' unattended installer when selected and
   only after Appdots passed. The installer covers current owner behavior;
   planned font convergence and keyboard permissions below are separate work.
5. On Omarchy Linux, run Agentdots' existing `sync.sh`, then its `doctor.sh`,
   when selected.
6. On Omarchy Linux, run the editable theme vault's `install.sh` when selected.
   It registers the working checkout; Hyprdots' pinned themes do not depend on
   this editable clone. Access to Hyprdots' pinned sources is still required
   when Hyprdots is selected.
7. Apply Setupdots' initial preferences only on Omarchy Linux, when explicitly
   selected for this run and after Hyprdots is installed. Use the
   theme/appearance procedure below. Do not apply Omarchy appearance commands on
   macOS or hide a failed prerequisite behind an appearance change.
8. Run selected component doctors and report each stage. For components without
   a doctor, check documented registration postconditions and state that limited
   coverage. A selected optional component is required for that run. Register
   Setupdots itself using the established registry convention; never synthesize
   another repository's registration. Present manual data/bookmark follow-up
   separately from configuration checks.

Keep run records under the user's state directory, normally
`~/.local/state/setupdots`, honoring `XDG_STATE_HOME`. Record stage status,
selection, and checkout revisions without identity answers or credentials.
An aggregate doctor should use the last run's explicit selection; with no such
record, report the limitation and how to supply a selection. Do not infer it by
collecting every repository on the machine.

A run record is not proof that maintained configuration remains correct. Recheck
component postconditions and reuse idempotent owning commands. A completed
initial preference records successful initialization, not an ongoing constraint;
do not recompare its original value as a drift test. Interrupted work must not
leave a success receipt. Package updates must not run from ordinary sync or
doctor. An unattended run with missing required input must return an actionable incomplete result;
never fabricate answers or silently skip prerequisites.

## Component work

### Agentdots and themes

Agentdots already has `sync.sh`, `doctor.sh`, `backup.sh`, and `test.sh`. Its
sync supports first installation and installs targets even when the associated
agent client is not present. Setupdots should call Agentdots' existing `sync.sh`
and then `doctor.sh`; do not add a parallel `install.sh` wrapper when the
owning repository documents `sync.sh` as its first-install command. Retain
sync's validation, backups, collision handling, and registry behavior.

Hyprdots already installs and checks themes through `themes.sh`, root sync,
and doctor. The vault's `install.sh` only registers the editable checkout. Do
not add a competing theme installer or doctor there. Preserve the existing
source checkout used for private theme pins and the community checkout ADR.

### Desktop appearance lifecycle

The user resolved this lifecycle: Setupdots applies initial choices once and
preserves later changes. [ADR-0002](../adr/0002-own-initial-preferences.md) is
canonical for this ownership boundary. Hyprdots keeps installing and refreshing
the selected managed theme without a preferred or static starting theme.

Proposed representation: a small `config/initial-preferences.toml` in Setupdots
containing an allowlisted theme slug and no-gaps setting. The initial values
are `purple-jellyfish` and no gaps/borders. Keep these
out of the repository manifest: that file selects components, not preferences.
Do not store shell commands, theme source URLs, copied pins, or generated state
in this preference file. This filename/schema is proposed, not implemented.

Proposed first-theme procedure:

1. Require explicit initialization intent in the install plan, a usable local
   Hyprland/Omarchy session, successful owner installation, and the requested
   slug in Hyprdots' installed pins. A missing theme or unavailable session is
   incomplete work, not permission to select a fallback or mark success.
2. Select through `omarchy theme set purple-jellyfish`, with
   `HYPRDOTS_THEME_AUTOPIN=0` so selection cannot become a new pin operation.
   If resuming an unfinished stage and that slug is already selected, validate
   and refresh it rather than blindly invoking the setter again; repeated sets
   can advance the wallpaper. Never write Omarchy's selection/staging files.
3. Run Hyprdots' `./themes.sh sync` from its checkout. This may refresh the
   newly selected theme once to establish its own activation evidence; it owns
   palette, background, and preview handling. Do not fabricate its receipts or
   reproduce that code in Setupdots.
4. Check that selection still matches the requested slug and run Hyprdots'
   `./doctor/themes.sh`. Both must pass before recording theme initialization.
   A passing sync alone is insufficient: its current implementation may defer
   activation and return zero without a usable desktop. Check selection around
   the diagnostic as well; a concurrent menu change must not be overwritten in
   a retry loop or recorded as successful initialization of the requested theme.
5. Atomically record this preference's completion in Setupdots' local run state,
   independently of subsequent preference or component checks. The final build
   diagnostic still runs all selected component doctors.

Inspect the installed Omarchy command contract after the base-update stage.
Upstream currently offers `OMARCHY_THEME_WAIT=1` for callers that need application
updates to finish; carry that environment through selection and Hyprdots sync
where supported. Upstream also reports some application-update failures without
changing the setter's exit status. Preserve and report those diagnostics; source
and active-file checks do not prove every application's UI has repainted. Source:
[upstream theme setter](https://raw.githubusercontent.com/basecamp/omarchy/master/bin/omarchy-theme-set).
Qualify the actual installed version in a fresh VM rather than assuming this
machine and a future updated build have identical completion behavior.

For gaps/borders, the inspected Omarchy command supports the explicit operation
`omarchy hyprland toggle window-no-gaps on`; its flag removes gaps and borders.
Use that operation rather than the default toggle, which would flip on retry.
Verify effective options and Hyprland config errors before marking each
preference complete. The user no longer requests opacity initialization.

Initialization and recovery rules:

- Omarchy's preseeded stock theme does not mean the user's initial preference
  was applied. Explicit new-build intent allows replacing that starting choice.
- Absence of a Setupdots record does not prove freshness. An existing workstation
  needs an explicit choice to apply or deliberately skip initial preferences;
  an unattended run without required intent must stop with an actionable result.
- Keep completion per preference, not one all-or-nothing build marker. If theme
  setup succeeds and a later stage fails, retry only unfinished work. Recheck
  unfinished work after interruption and record success only after verification.
- Serialize Setupdots runs, and detect selection changes during activation.
  Resume must not silently override a user choice made after an interrupted run;
  present the conflict for an explicit choice. Omarchy selection is not a single
  transaction covering every hook and application.
- Completed preferences are not reapplied because their configured initial value
  changed, a component was updated, or ordinary sync/doctor ran. Later selection
  of another healthy theme is allowed and is not a failure against Jellyfish.
- Reapplication is an explicit action. Missing/deleted progress records must not
  silently trigger it. Keep records outside Git and do not copy them as part of
  new-machine configuration.

C3 fixtures must cover a new system with an existing stock theme, a second run,
a subsequent user-selected theme, a missing record on an existing system,
interruption before/after each completion record, a later stage failure, changed
initial preferences, no session, deferred sync, failed diagnostics, and concurrent
selection. Require no new pin or tracked-source changes in every case.

### One font preference, native Omarchy application

Audit findings to recheck during implementation:

- `ttf-firacode-nerd` supplies `FiraCode Nerd Font` system-wide. The Nerd Font
  variant preserves terminal glyphs; the plain FiraCode package was not installed.
- Appdots declares that Linux package and hardcodes the family in shared Ghostty
  configuration. macOS independently declares its Homebrew font package.
- Omarchy's font selection reads fontconfig. Its font setter writes the user's
  monospace preference, updates existing terminal configs, and refreshes the shell.
  A system-wide font package does not itself set every account's font preference.
- The setter edits Ghostty with `sed -i`. Appdots links the whole Ghostty
  directory into its checkout, so changing the family through that setter can
  edit tracked source. Fontconfig alone also cannot reveal app-specific drift.

Proposed design: one small desired-family file in Hyprdots, for example
`config/font.txt` containing `FiraCode Nerd Font`. The existing package manifest
owns package installation; the preference file owns selection. Do not put font
binaries in Git or install a second FiraCode variant. Move Linux package ownership
from Appdots to Hyprdots when the standalone application path is ready; preserve
macOS support.

Use Omarchy's command and fontconfig contract for application. Generated font
settings are installed results, not another desired-family declaration. One
physical config file cannot serve every application's syntax.

Prototype an integration that prevents runtime rewrites of tracked files before
calling the font setter from sync. Candidates are a real local app config merged
from intended settings or supported includes with generated font values. Prove
Ghostty include precedence and Omarchy menu behavior in isolation. Do not accept
dirty source checkouts as a side effect. Record the chosen layout in an accepted
owner ADR after resolving it; these alternatives are still proposals.

Sync repairs font drift and avoids unnecessary shell restarts. If the font
package is missing, return incomplete with the bootstrap repair command rather
than adding privileged package installation to ordinary sync. Preserve per-app
sizes, icons, emoji, and language fallbacks. Do not force proportional app or
website fonts before the scope decision below.

### ZSA Voyager

Normal typing, layouts, layers, and macros use onboard firmware without extra
software. ZSA supports Chromium-based Oryx flashing on Linux with appropriate
udev permissions; Keymapp is optional for that workflow. Sources:
[Voyager FAQ](https://www.zsa.io/voyager/faq/does-the-keyboard-require-software),
[flashing options](https://www.zsa.io/flash), and
[Linux rules](https://github.com/zsa/wally/wiki/Linux-install).

The user's [Oryx layout](https://configure.zsa.io/voyager/layouts/ZlvXJ/latest/2)
did not render through the research tool; no reset-key or firmware-revision
claim is made about that layout.

Add a validated rule for browser/bootloader access to Hyprdots' privileged
bootstrap work and a read-only doctor check. Prefer narrowly scoped access for
the active local user; verify HID and bootloader access separately. Reload rules
and explain when reconnection is required.

Do not copy the current machine's rules blindly. The audit's `udevadm verify`
failed on stray trailing commas, and `TAG+="uaccess"` assignments appeared on
unconditional lines separate from vendor matches. A syntax check alone does
not prove browser access. Never flash firmware as an installation or test step.

### Safe package upgrades

Remove Appdots' standalone `pacman -Sy`. Setupdots coordinates a complete
`omarchy update` before package stages; component package additions must not
independently refresh databases. Stop if the update fails. Standalone Appdots
bootstrap must establish the same prerequisite or explicitly stop with the
supported update instruction. It cannot rely on a hidden assumption that
Setupdots launched it.

If non-Omarchy Arch is an explicitly supported path, use a complete
`pacman -Syu` upgrade/install transaction there. Preserve macOS behavior and
avoid another Omarchy updater. Verify ordering and failure propagation in both
coordinated and standalone paths, including the mechanism used to avoid redundant
updates without trusting a stale success flag. Source:
[Arch package guidance](https://wiki.archlinux.org/index.php?title=Pacman#Installing_packages).

### Generic Git configuration and local identity prompts

Appdots owns the generic main config and a reusable local identity-setup command.
Remove placeholder name/email values, keep conditional home/work includes, and
set `user.useConfigOnly = true` so missing identity prevents inferred commits.

Use the user's requested `~/.gitconfig-home` and `~/.gitconfig-work` names.
Recognize the current dotted filenames on other machines and offer a preserving
migration; do not silently discard or overwrite existing identities. Prompt
for personal name/email and optional work identity using Git's config writer.
Keep answers only in local files outside Git, with no values in installer logs.

Bootstrap invokes this setup; ordinary sync must not prompt or overwrite it.
Reuse valid existing values. An unattended run with missing required input
reports the missing step instead of using placeholders. Doctor checks effective
identity in personal/work/worktree contexts and distinguishes an intentionally
unset optional work identity from a broken active setup. Use synthetic identities
in fixtures. Source: [Git config](https://git-scm.com/docs/git-config).

### External storage and bookmarks

Keep personal payloads and any private restore launcher on external storage.
The launcher may invoke Setupdots but should not copy its implementation.
The public installer may print a manual checklist; it must not enumerate,
upload, log, or commit external data.

Use a bookmark HTML export and the browser's supported import UI. Do not replace
a running browser profile or rewrite its Bookmarks JSON during installation.
Manual data transfer and bookmark import are outside configuration success.
Source: [Chrome bookmark import/export](https://support.google.com/chrome/answer/96816?hl=en-GB).

## Acceptance criteria and verification

| ID | Observable acceptance criterion | Required verification |
| --- | --- | --- |
| C1 | Setupdots installs required Appdots and Wikinotes on macOS and Omarchy Linux, runs only selected Linux-only components on Omarchy Linux, and resumes without resetting existing checkouts. | Platform/manifest fixtures; fresh macOS and Quattro VM build and rerun. |
| C2 | On Omarchy Linux, a complete successful base update precedes package additions; no standalone database refresh remains; standalone Appdots remains safe on both targets. | Stubbed success/failure/order checks for both paths; Quattro VM package transaction and macOS package fixture. |
| C3 | Setupdots initializes Jellyfish and no gaps/borders through owner commands, records verified progress per preference, and preserves later choices without a Hyprdots default or pin changes. | The initialization/recovery fixtures above; fresh-VM theme diagnostics and live Hyprland options; clean source checkouts. |
| C4 | Hyprdots installs the Nerd Font system-wide and restores the agreed scope from one intended-family declaration. | Package check, `omarchy font current`, `fc-match`, effective terminal configs, UI observation. |
| C5 | Font convergence preserves app settings, fallbacks, macOS support, and clean checkouts; unchanged sync avoids restarts. | Symlink/merge/include fixtures; repository status before/after; change font through Omarchy, then sync. |
| C6 | Voyager rule syntax and intended browser/device access pass without flashing firmware. | `udevadm verify`, device-match tests, browser chooser after rule installation/reconnection. |
| C7 | Setupdots uses Agentdots' existing first-install `sync.sh`, then its doctor, and propagates failures. | Existing Agentdots fixtures, coordinator ordering/failure fixture, doctor. |
| C8 | Hyprdots remains the pinned-theme installer; required Wikinotes and selected vault registration work, with limited check coverage explicit. | Coordinator/registry fixtures, existing theme fixtures and doctors. |
| C9 | Generic Git config uses local identities, safely handles legacy filenames, and accurately reports missing identities. | Synthetic home/work/worktree fixtures; doctor after local setup. |
| C10 | Personal data stays external/manual, never enters Git/logs, and no browser profile is implicitly replaced. | Inspect data boundaries and any synthetic launcher fixture; manual HTML import remains separate. |
| C11 | The coordinator captures each stage and child-command failure, skips dependent stages, continues only independent safe work, reports platform/selection skips, returns nonzero, and never claims full success or writes a completion receipt after an error; doctor never recurses, updates, or installs. | Failure injection and command traces for dependent and independent stages; selected component doctors. |
| C12 | Invocation, ownership, recovery, and limitations match implemented behavior; unimplemented work is not called complete. | Document/implementation review, links, recorded owner checks and VM evidence. |
| C13 | Guided Setupdots mode selects repositories only; it keeps the same fixed initial appearance preferences. | Selector fixtures verify the selected repo set and confirm no appearance questions or extra Setupdots selection prompts. |
| C14 | Non-interactive mode defaults to all five components on detected Omarchy, honors explicit lists, and stops clearly when prerequisites or authorization are missing. | Captured-stdin fixtures prove automatic selection, acquisition, installation, explicit overrides, and no prompt/wait. |
| C15 | Both modes produce the same component plan for the same repository selection. | Paired guided/non-interactive plan fixtures compare selected repos, stage order, and explicit optional skips. |
| C16 | Platform detection fails closed; macOS never clones or invokes Hyprdots, Agentdots, or the theme vault; Linux requires Omarchy and runs only eligible selections. | Stubbed command traces prove filtering happens before clone and execution; unknown-platform and Linux-without-Omarchy fixtures fail before mutation. |

Run each changed owner's `./test.sh` and `./doctor.sh` after implementation.
Sync only when appropriate for authorized installed-config changes. Hyprland
changes require `hyprctl reload` and `hyprctl configerrors`. Never bootstrap
the production machine merely to test implementation.

## Open decisions

1. **Font scope:** resolved 2026-12-06: monospace contexts only, Linux only.
   Hyprdots owns it; see Hyprdots' ADR-0002 and
   [font convergence brief](../../../hyprdots/docs/plans/font-convergence.md).
2. **Future identity input:** how should the still-planned owner Git identity
   workflow receive local values? It is not part of this installer milestone.

Explicit mode flags, automatic platform defaults, and overriding `--select`
lists are implemented. Guided mode asks only for repository selection; owner
installation uses unattended mode.

The user settled that both modes exist and that guided Setupdots selection asks
which optional repositories to install. Appdots and Wikinotes are mandatory on
macOS and Omarchy Linux; Hyprdots, Agentdots, and `omarchy-theme-vault` are
Linux-only defaults in non-interactive mode and optional guided choices.
“omarchy-themes” is mapped here to the editable
vault checkout; pinned theme installation remains part of Hyprdots. The current
target therefore includes macOS plus Omarchy Linux. The selector does not
configure initial visual preferences. Initial appearance ownership/lifecycle is
settled in ADR-0002. Font enforcement on every Hyprdots sync is already
requested; the precise adapter requires an isolated prototype governed by
C4/C5. Defer its scope question while resolving the install-mode contract.

## Implementation sequence

1. **Foundation:** establish the ownership ADR, agent instructions, manifest
   contract, and this brief. Runtime requirements remain NOT VERIFIED.
2. **Preflight:** implement parsing, selection, checkout validation, and a
   preview that does not mutate the machine. Add fixtures for malformed paths,
   unexpected origins, missing access, optional skips, and planned ordering.
3. **Owner prerequisites:** fix Appdots package safety and identities, and
   implement Hyprdots' font/rules and any required generic setter. Initial
   appearance values stay in Setupdots. Resolve the font-scope decision before
   its dependent changes. Agentdots' existing `sync.sh` remains its first-install
   entry point.
4. **Execution and recovery:** wire the update, owning installers, interruption
   handling, the initial-preferences stage, local run records, direct doctors,
   and honest final reporting. Exercise selected-component failures, preference
   completion, and retries with stubbed commands.
5. **Fresh-system qualification:** run and rerun the build in disposable macOS
   and Quattro VM environments. Record the tested OS/Omarchy versions and
   evidence. Verify physical keyboard access separately; do not flash it to
   prove access.

Preview must not claim that package resolution, privileged work, or activation
succeeded without the corresponding checks. Test helpers accept explicit roots;
do not redirect `HOME`, run real package commands, or require a live desktop.

## Completion evidence

| Criteria | Verdict | Evidence |
| --- | --- | --- |
| C1-C3, C7-C8, C11-C16 | PARTIAL | Coordinator/owner fixtures pass; fresh Omarchy and macOS builds remain NOT VERIFIED. C2 uses the accepted manual OS-preparation checkpoint. |
| C4-C6, C9 | NOT VERIFIED | Font, keyboard-access, and local Git identity work remain with their owners. |
| C10 | DEFERRED | Personal-file and bookmark restoration remain outside installation. |

2026-11-16 coordinator evidence: `./test.sh` covers existing selection and
initial-preference fixtures plus 18 coordinator cases for ordering, OS-update
failure, reboot/retry, cached package errors, locks, interrupts, platform skips,
owner preflight/install/doctor failures, origin validation, and clone failures.
This is partial evidence for C1/C2/C8/C11/C13-C16, not fresh-VM qualification.
C4-C6 and C9 remain separate owner work. Personal restoration remains deferred.

2026-11-24 selection evidence: `./test.sh` passes, including 25 coordinator
cases. C14-C16 now cover automatic selection and stubbed acquisition of all
five repositories on Omarchy, explicit smaller selections, saved-selection
doctor behavior, guided declines, macOS exclusions, and Linux without Omarchy.
This remains fixture evidence; fresh-VM qualification is still NOT VERIFIED.

Earlier component tests/doctors are baseline evidence only. The invalid ZSA
rules and font setter's writes through the Ghostty symlink are known reasons
to finish owner changes before relying on a new build. Recheck those findings
against the then-current implementation.

Separate guidance cleanup identified by the audit remains outside this task:
Hyprdots README package and shell-size prose differs from its manifests/config.
Those owning files are canonical. Obtain the user's decision before consolidating
that older guidance; moving this plan does not authorize unrelated cleanup.
