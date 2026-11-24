# ADR-0002: own initial preferences in Setupdots

Status: accepted for ownership and lifecycle. Recorded: 2026-10-29.
Implementation remains planned; the detailed workflow is a recommendation.
Amends [ADR-0001](0001-coordinate-repository-installation.md) for initial
appearance ownership and the previously open appearance-lifecycle question.

Amended 2026-11-03: the user no longer requires Setupdots to set opacity.

## Context

The user clarified that a new system needs some choices applied once, including
its first selected theme. A preferred or static theme does not belong in
Hyprdots. Capturing these installation-specific choices is a purpose of
Setupdots, alongside coordinating repository installers.

Theme availability, source pins, installed content, active content, and current
selection are separate concerns. Hyprdots already manages the first three and
checks active content through its existing activation workflow. Omarchy supplies
the theme-selection command. Adding another theme installation or verification
system to Setupdots would duplicate a complex existing mechanism.

## Decision

Setupdots owns **initial preferences**: the intended starting choices and when
to apply them during an explicitly requested initialization. The initial theme
is `purple-jellyfish`; gapless/borderless appearance follows the same one-time
lifecycle. These values belong in a small Setupdots data file when
the installer is implemented, not in Hyprdots' normal convergence configuration.

| Concern | Owner |
| --- | --- |
| Which appearance to start a new system with, initialization ordering, and local completion records | Setupdots |
| Theme contents and wallpaper assets | Their existing theme sources, including the vault |
| Theme pins, checkouts/links, reconciliation, active-content verification, and previews | Hyprdots |
| Selecting and staging a theme through the supported CLI | Omarchy |
| Later selection through menus or commands | The user |

The initial-preferences stage runs after the required component installations
and before final build verification. It invokes supported owner commands. It
does not copy theme files, modify source pins, write Omarchy's current-theme
files, invent activation receipts, or introduce login/sync hooks that keep
selecting Jellyfish.

Hyprdots does not need a preferred starting theme. Its ordinary sync continues
to preserve selection and refresh whichever managed theme is currently chosen.
Generic setters needed to make an operation safely repeatable may belong in
the owning repository, but the initial value and decision to invoke them remain
in Setupdots. Opacity is left to the desktop's normal settings.

Initial preferences have a different lifecycle from maintained configuration:

- Applying them requires explicit new-build intent. An absent local record
  cannot distinguish a new system from an existing workstation.
- Record each preference as complete only after its application is verified.
  Retry unfinished work safely; a later stage's failure must not replay a
  successfully completed theme selection.
- Once complete, preserve later choices on installer reruns, normal sync, and
  doctor. Editing the starting preference in Git affects future initialization;
  it does not reset previously initialized machines.
- A deliberate reapply is a separate, explicit operation. It must not be
  triggered by a missing record, an updated config hash, or ordinary maintenance.
- Doctor may report incomplete initialization and verify the health of the
  current theme through Hyprdots. A healthy current theme other than Jellyfish
  is not a violation of the initial preference.

The user's request to restore FiraCode during Hyprdots sync remains an ongoing
configuration requirement. It is not moved into this one-time lifecycle.

## Why this fits the existing implementation

The inspected Omarchy setter stages content, generates app configurations,
handles backgrounds, and invokes theme hooks. Hyprdots' `themes.sh sync` then
uses its existing activation helper to verify active files and previews and
write its own evidence. Sync may defer activation without a nonzero exit when
the desktop is unavailable; a checked selection and a passing theme diagnostic
are needed before Setupdots records completion.

The [implementation brief](../plans/new-machine-install.md#desktop-appearance-lifecycle)
specifies the proposed call order, retry rules, and qualification tests. These
are implementation requirements, not a claim that every application repaint
or a fresh-machine installation has already been verified.

## Alternatives and consequences

- Putting Jellyfish in Hyprdots bootstrap or sync would make a maintained
  desktop layer carry a new-build preference and risk resetting later choices.
- Copying a current-theme directory or writing a selection file would bypass
  Omarchy's staging and Hyprdots' verification.
- A single global "setup done" marker would lose the distinction between a
  completed preference and an unrelated later failure.

Setupdots gains a small amount of installation policy and local progress state.
The complicated theme machinery stays in its existing owners. New one-time
preferences should follow the same contract instead of becoming a general
arbitrary-command hook system.
