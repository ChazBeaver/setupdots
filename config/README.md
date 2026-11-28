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
| `platform` | `all` (supported macOS and Omarchy Linux) or `linux` (Omarchy Linux only). Unknown platforms are rejected before checkout or execution. |
| `selection` | `required` (always selected when eligible), `default` (automatically selected in non-interactive mode without an explicit list), or `optional` (explicit choice only). Guided mode asks about eligible non-required components. |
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

Without `--select`, non-interactive mode includes eligible `required` and
`default` rows. An explicit nonempty `--select` list replaces the defaults;
required rows are always added. `--select appdots,wikinotes` requests only the
required pair. Guided mode asks about `default` and `optional` rows and respects
declines. The doctor uses the saved explicit selection, so a later default
change does not expand a previously chosen build during verification.

## Execution and verification

Run each script with its checkout as the working directory. Script fields
remain paths without embedded arguments; the coordinator supplies the owner
installation flags explicitly. Agentdots receives no installer flags. An exit status of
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

- Appdots and Wikinotes are required on both supported platforms. Appdots uses
  `install.sh`; Wikinotes uses `install.sh` to register its working checkout.
  Setupdots supplies `--check` before installation and `--non-interactive`
  plus a private `--log-dir` when installing, in both selection modes.
- Hyprdots, Agentdots, and the editable Omarchy theme vault are Linux-only
  defaults for non-interactive installation on detected Omarchy Quattro. They
  remain choices in guided mode or an explicit `--select` list. Hyprdots uses
  `install.sh` with the same flags; the user-facing name
  “omarchy-themes” maps to the `omarchy-theme-vault` checkout here. Hyprdots
  itself installs its pinned themes when selected; the vault installer only
  registers the editable checkout.
- Agentdots uses `sync.sh` for first installation and convergence, followed by
  `doctor.sh`. Keep the manifest pointed at this documented entry point; a
  filename convention alone is not a reason to add a wrapper.
- Wikinotes and the editable theme vault now expose root doctors that verify
  working-clone registration only. This limited coverage does not imply
  verification of notes, search tools, personal data, or installed themes. Hyprdots still requires access to sources used by its pinned
  themes even when the editable vault is not selected.
- Cyberdots is outside the initial build selection. Adding optional security
  tooling later requires its own integration requirements; it must not silently
  become part of the default setup.
