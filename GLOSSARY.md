# Glossary

**Component**: an owning repository selected for a setup, invoked through its
own installation and verification entry points.

**Build selection**: the desired components for a new machine, combining
mandatory components with eligible defaults or the user's explicit choices.

**Platform default**: an eligible component included automatically in an
unattended build unless the user supplies a different selection.

**Supported platform**: macOS or Omarchy Linux. The manifest may mark a
component `all` (both targets) or `linux` (Omarchy Linux only); unknown
platforms fail closed before repository acquisition or execution.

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
