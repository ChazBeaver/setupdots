# Repository manifest contract

[`repositories.tsv`](repositories.tsv) is the initial build selection, not an
installed-machine inventory. It records current, verified entry points.
`plan.sh` validates and previews the selection, and `install.sh` consumes the
selected rows after validating their checkout and script paths.

## Fields

Rows contain exactly six tab-separated fields. Blank lines and lines starting
with `#` are ignored. Row order is installation order; there is no second
numeric ordering field.

| Field | Meaning |
| --- | --- |
| `repository` | Unique checkout name under `~/Projects/home`. |
| `source` | Credential-free Git source used for a missing checkout. |
| `platform` | `all` (macOS, Omarchy Linux, and other Linux) or `linux` (Omarchy Linux only). Operating systems that are neither macOS nor Linux are rejected before checkout or execution. |
| `selection` | `required` (always selected when eligible), `default` (part of its platform's full build), or `optional` (explicit choice only). Guided mode asks about eligible non-required components. |
| `install` | Executable script path relative to that checkout. |
| `doctor` | Read-only executable script path, or `-` if no standalone doctor exists. |

Repository names must match `[a-z][a-z0-9-]*`. Script paths must begin `./`,
contain only ordinary relative path components, and resolve inside the checkout
to executable files. Reject empty components, `.`/`..` components after the
leading `./`, shell syntax, embedded arguments, absolute paths, and symlinks
that escape the checkout. A script path is one argument, never a shell command.

Initially allow GitHub SSH sources of the form
`git@github.com:OWNER/REPOSITORY.git` and HTTPS sources of the form
`https://github.com/OWNER/REPOSITORY.git`, with owner/repository names limited to
letters, digits, dots, underscores, and hyphens. Reject embedded credentials,
query strings, fragments, control characters, and other source forms. Changes
to this small allowlist should have a demonstrated requirement and tests.
SSH and HTTPS forms of the same owner/repository are equivalent when checking
an existing origin.

Reject duplicate repositories, unknown platform or selection values, malformed
rows, missing required commands, and self-inclusion of `setupdots`. Classify
the host before cloning or invoking any component. On macOS, omit every
`platform=linux` row from both choices and execution. On Omarchy Linux, those
rows are selected or offered according to their selection policy. Fail closed on any
unrecognized OS. Validate the whole eligible selection before executing any
component. Do not infer an unlisted repository from the installed registry or
recursively run an aggregate doctor.

Without `--select`, non-interactive mode includes `required` rows and the rows
of the build in effect. An explicit nonempty `--select` list replaces the
build's repository list; required rows are always added. `--select appdots`
requests only the required repository. Guided mode asks about `default` and
`optional` rows and respects declines. The doctor uses the saved explicit selection, so a later default
change does not expand a previously chosen build during verification.

## Builds

[`builds.tsv`](builds.tsv) names the styles of install. Rows contain exactly
five tab-separated fields; a build is all rows sharing a name, in manifest
order of installation.

| Field | Meaning |
| --- | --- |
| `build` | Build name, matching `[a-z][a-z0-9-]*`. |
| `platform` | `omarchy`, `macos`, `other` (Linux without Omarchy), or `any`. One value per build. |
| `repository` | A repository from the manifest that is eligible on that platform. |
| `profile` | The owner's profile to request, or `-` to pass no option (the owner's default). |
| `add-ons` | Comma-separated owner groups to add, or `-`. Requires a profile. |

The default build is `omarchy-full` on Omarchy Linux, `macos-full` on macOS,
and `homelab-lite` on other Linux; `--build NAME` chooses another. A build for
a different platform, or an unknown name, is rejected with exit 2 before any
state is written. The two full builds must list exactly the eligible
`required` and `default` manifest rows; a fixture enforces this.

A build holds names only. It must never list applications, packages, or the
groups inside a profile: those belong to the owner. Only a repository whose
entry point is `./install.sh` may be given a profile; others take `-`. Before any preflight or
installation, Setupdots runs each selected owner's read-only `--list` and
stops with exit 2 if the build names a profile or group the owner does not
offer. A repository selected with `--select` or in guided mode that the build
does not list is installed with the owner's default and no options.

Passing an explicit profile starts a fresh selection in the owner, so
rerunning a build resets that repository to the build's profile and add-ons.

## Execution and verification

Run each script with its checkout as the working directory. Script fields
remain paths without embedded arguments; the coordinator supplies the owner
installation flags explicitly, followed by the build's `--profile` and `--with`
options. Every repository is installed the same way, through its own
`./install.sh`. An exit status of
zero is necessary for success, but final success also requires the selected
component's doctor and documented postconditions. Capture each command's status
and stage, mark dependent stages blocked when a prerequisite fails, and continue
only independent work that remains safe. Package installation must not proceed
after an incomplete required base update. Return an incomplete/nonzero result if
any required or selected stage fails; do not treat interactive cancellation as
completion or write a success receipt.

Any non-required component may be skipped before the run. Once selected, its
failure makes that run incomplete. Display explicit skips in the final report.
For `doctor = -`, verify only the documented postcondition that Setupdots can
establish, such as checkout and registration. Report this limited coverage;
do not claim that the repository passed a doctor it does not have.

The manifest does not lock component revisions. New clones use the remote's
default branch. Existing valid checkouts are reused at their current revisions,
without implicit updates or resets. Record revisions locally for troubleshooting.
Hyprdots continues to own its theme/plugin pins; an installed OS/package snapshot
is not promised by this design.

Authentication is a preflight prerequisite, including access to private sources
referenced by the owning installers. Never put keys or tokens in the manifest.
The SSH URLs below match the current repository origins; this does not prove
that a fresh machine already has access.

## Current entry points

- Appdots is required on every supported platform. Wikinotes is eligible on
  every platform and part of both full builds, but any build or selection may
  omit it. Appdots uses `install.sh`; Wikinotes uses `install.sh` to register
  its working checkout. Appdots decides its own package handling: it installs
  with pacman or apt, and on a Linux with neither it links configs and
  reports missing programs. Its doctor fails until every requirement is
  present, including ones the package manager does not carry.
  Setupdots supplies `--check` before installation and `--non-interactive`
  plus a private `--log-dir` when installing, in both selection modes.
- Hyprdots, Agentdots, and the editable Omarchy theme vault are Linux-only
  defaults for non-interactive installation on detected Omarchy Quattro. They
  remain choices in guided mode or an explicit `--select` list. Hyprdots uses
  `install.sh` with the same flags; the user-facing name
  “omarchy-themes” maps to the `omarchy-theme-vault` checkout here. Hyprdots
  itself installs its pinned themes when selected; the vault installer only
  registers the editable checkout.
- Agentdots uses `install.sh` like every other repository; it runs its
  `sync.sh` and then `doctor.sh`. (Until 2026-11-28 the manifest pointed at
  `sync.sh` directly; the user asked for `install.sh` across the board.)
- Wikinotes and the editable theme vault now expose root doctors that verify
  working-clone registration only. This limited coverage does not imply
  verification of notes, search tools, personal data, or installed themes. Hyprdots still requires access to sources used by its pinned
  themes even when the editable vault is not selected.
- Cyberdots is outside the initial build selection. Adding optional security
  tooling later requires its own integration requirements; it must not silently
  become part of the default setup.
