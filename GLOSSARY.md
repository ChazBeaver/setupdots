# Glossary

**Component**: an owning repository selected for a setup, invoked through its
own installation and verification entry points.

**Build selection**: the desired components for a new machine: the mandatory
component plus the chosen build's components, or the user's explicit choices.

**Platform default**: the build used when none is named, and so the components
included automatically in an unattended run unless the user supplies a
different build or selection.

**Supported platform**: macOS, Omarchy Linux, or other Linux (any Linux
without Omarchy, such as a Raspberry Pi). The manifest marks a component `all`
(every supported platform) or `linux` (Omarchy Linux only); operating systems
that are neither macOS nor Linux fail closed before repository acquisition or
execution.

**Profile**: a named style of install that an owning repository defines, such
as `lite` or `full`. Setupdots passes the name and never stores its contents.

**Add-on**: a group an owning repository installs only when asked by name,
such as Appdots' `devops`.

**Build**: a named row set in `config/builds.tsv` listing the components to
install and the profile and add-ons to pass to each, for example
`omarchy-full` or `homelab-lite`. Each platform has a default build.

**Install mode**: how the build selection is supplied. Guided mode asks the user
to choose eligible non-required components; non-interactive mode uses platform
defaults or supplied choices without prompting.

**Installed repository registry**: `~/.dotfiles-env.sh`, populated by the owning
repositories to record their installed locations and directory aliases. It is
an observed machine result, separate from the build selection.

**Stage**: a named step with prerequisites, an owning command, and an observable
success condition, such as completing the base update or installing Appdots.

**Initial preference**: a starting choice applied by Setupdots during explicitly
requested initialization, such as the first selected theme. Later user changes
are allowed; it is not an ongoing desired-state requirement.

**Run record**: local progress information used to explain or resume a run.
It is not a configuration source or a substitute for verifying current state.
A completed initial-preference record proves only that initialization was
verified at that time; it does not make a later choice drift.

Theme ownership terms remain defined in
[Hyprdots' glossary](https://github.com/ChazBeaver/hyprdots/blob/main/GLOSSARY.md).
