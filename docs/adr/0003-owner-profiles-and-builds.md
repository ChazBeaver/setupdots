# ADR-0003: owner-defined profiles, Setupdots builds, and other Linux systems

Status: accepted. Decision and record date: 2026-11-28.
Amends [ADR-0001](0001-coordinate-repository-installation.md): the supported
platforms and the meaning of a build selection. Its ownership table and the
rule that Setupdots only invokes owner entry points are unchanged.

## Context

Setupdots could choose which repositories to install, but each repository was
all-or-nothing, and every installer rejected any Linux that was not Omarchy.
The user wants the same repositories to serve lighter setups, starting with
shell essentials on a Raspberry Pi and other homelab machines, without a new
repository and without a second copy of any config or package list.

## Decision

**Owners define the menu.** Each repository defines named groups of what it
installs and named profiles that list groups. A group that no profile lists is
an add-on. The owner's installer accepts `--profile`, `--with`, `--without`,
and a read-only `--list` that publishes the menu. The owner records the
selection applied to a machine and makes its own sync and doctor follow it.

**Setupdots stores names only.** A build in
[`config/builds.tsv`](../../config/builds.tsv) names the repositories to
install and the profile and add-ons to pass to each. Setupdots checks every
name against the owner's `--list` before any installation and never records
what a profile contains. Choosing a build is choosing a style of install:
`omarchy-full`, `macos-full`, `homelab-lite`, `homelab-devops`.

**A third platform class.** Setupdots recognises macOS, Omarchy Linux, and
other Linux. On other Linux only repositories whose manifest platform is `all`
are eligible, the Omarchy update checkpoint and initial preferences do not
apply, and the default build is `homelab-lite`. Operating systems that are
neither macOS nor Linux still fail closed.

**Configs travel; packages are per platform.** Appdots separates linking
configs, which works anywhere, from installing packages, which needs a
supported package manager. It installs with pacman, apt, or Homebrew and does
not need Omarchy. What a package manager does not carry is reported for the
user to install by hand, and where no package manager is supported Appdots
links configs and reports everything that is missing. Downloading upstream
releases as a fallback was considered and rejected as too much upkeep.

**Wikinotes is no longer mandatory.** Only Appdots is required. Wikinotes is
part of every shipped build, including the lite ones, and can be left out with
an explicit selection.

## Alternatives considered

- **A separate lightweight dotfiles repository:** rejected by the user; it
  would make two repositories maintain one set of configs.
- **Profiles defined in Setupdots:** would copy each owner's package and config
  knowledge into the coordinator, which ADR-0001 already rules out.
- **A per-application interactive menu:** flexible, but hard to run unattended
  and it makes every individual choice a thing doctor must track.
- **Report-only on every non-Arch Linux:** the first version did this; the
  user then asked for Appdots to install regardless of Omarchy, so an apt
  backend was added the same day.
- **Tiers only (lite, core, full):** DevOps tools are wanted on a lite machine
  without the desktop, which a strict ladder of tiers cannot express.

## Consequences

Each owner carries a small selection mechanism and must keep sync and doctor
consistent with it. A lite machine is not always zero-touch: where apt lacks
an application, or no package manager is supported, the user installs the listed programs, and the run stays
incomplete until they are present. Moving Terraform and the GitHub CLI from
Hyprdots to Appdots' `devops` add-on means the `omarchy-full` build must ask
for that add-on to keep the main desktop unchanged, and it now also receives
the rest of that group. A build passes an explicit profile on every run, so
rerunning Setupdots resets a repository to its build's profile and add-ons.

Verification so far is isolated fixtures. No installation on a real Raspberry
Pi, other Linux system, or fresh VM has been performed.
