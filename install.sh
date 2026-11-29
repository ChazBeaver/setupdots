#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# Simple forms:
#   ./install.sh list            show the builds
#   ./install.sh BUILD           install a build unattended (for example: homelab-lite)
# From a terminal a bare build name is an attended run: you are asked for your
# sudo password once, and each repository installs in this terminal. Add
# --non-interactive for an unattended run that never prompts (it needs sudo
# that works without a password). Without a terminal a bare name is unattended.
mode=''; initialize=false; system_ready=false; args=(); build_word=''; attended=false
if (( $# == 0 )); then
  printf '%s\n' 'Setupdots clones your repositories and runs each one'"'"'s ./install.sh.' '' \
    '  ./install.sh list            show the builds' \
    '  ./install.sh BUILD           install a build (for example: homelab-lite, omarchy-full);' \
    '                               asks for your sudo password once' \
    '  ./install.sh BUILD --non-interactive    the same, never prompting' \
    '  ./plan.sh --non-interactive --build BUILD    preview without changing anything' \
    '  ./doctor.sh                  read-only health check of what was installed' '' \
    'On Omarchy, run ./prepare-system.sh first and add --system-ready. See ./install.sh --help.'
  exit 0
fi
while (($#)); do
  case "$1" in
    list)
      # Which builds fit this machine, what each gives you, and the command to run.
      case "$(uname -s)" in
        Darwin) here=macos; here_name='macOS'; default_build=macos-full; extra='' ;;
        Linux)
          if [[ -f "${SETUPDOTS_SYSTEM_ROOT:-/}/usr/share/omarchy/default/hypr/bootstrap.lua" ]]; then
            here=omarchy; here_name='Omarchy Linux'; default_build=omarchy-full; extra=' --system-ready'
          else
            here=other; here_name='Linux (not Omarchy)'; default_build=homelab-lite; extra=''
          fi ;;
        *) here=none; here_name='an unsupported system'; default_build=''; extra='' ;;
      esac
      printf 'This machine: %s\n\n' "$here_name"
      awk -F '\t' -v here="$here" -v fallback="$default_build" '
        FNR == NR { if (NF == 2 && $0 !~ /^#/) about[$1] = $2; next }
        NF != 5 || $0 ~ /^#/ { next }
        !($1 in platform) { order[++count] = $1; platform[$1] = $2 }
        END {
          printf "  %-17s %s\n", "BUILD", "WHAT YOU GET"
          for (i = 1; i <= count; i++) {
            name = order[i]
            if (platform[name] != "any" && platform[name] != here) { other = other (other == "" ? "" : ", ") name; continue }
            printf "  %-17s %s\n", name (name == fallback ? " *" : ""), about[name]
          }
          printf "\n  * the usual choice here\n"
          if (other != "") printf "  not for this machine: %s\n", other
        }' "$root/config/build-descriptions.tsv" "$root/config/builds.tsv"
      printf '\n  Install:  ./install.sh BUILD%s\n' "$extra"
      [[ -z "$extra" ]] || printf '%s\n' '            (run ./prepare-system.sh first)'
      printf '%s\n' '  Preview:  ./plan.sh --non-interactive --build BUILD'
      exit 0 ;;
    --initialize) initialize=true ;;
    --system-ready) system_ready=true ;;
    --guided|--non-interactive) mode="$1"; args+=("$1") ;;
    --select) (($# >= 2)) || { echo 'Missing --select value' >&2; exit 2; }; args+=("$1" "$2"); shift ;;
    --build) (($# >= 2)) || { echo 'Missing --build value' >&2; exit 2; }; args+=("$1" "$2"); shift ;;
    --help) printf '%s\n' 'Usage: ./install.sh list | BUILD | --guided|--non-interactive [--build NAME] [--select repo,repo] [--initialize] [--system-ready]' 'A build (config/builds.tsv) names the repositories and the profile and add-ons passed to each owner.' 'Without --build, the platform default build is used; --select replaces its repository list.' 'On Omarchy Linux, complete ./prepare-system.sh in a terminal, reboot if required, then acknowledge preparation with --system-ready.'; exit 0 ;;
    -*) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
    *) [[ -z "$build_word" ]] || { printf 'Unexpected word: %s\n' "$1" >&2; exit 2; }
       build_word="$1" ;;
  esac
  shift
done
if [[ -n "$build_word" ]]; then
  args+=(--build "$build_word")
  if [[ -z "$mode" ]]; then
    # Attended when someone is at the terminal; otherwise unattended.
    [[ ! -t 0 ]] || attended=true
    mode=--non-interactive; args+=(--non-interactive)
  fi
fi
# Guided mode is always at a terminal, so it is attended too.
[[ "$mode" != --guided ]] || attended=true
plan="$("$root/plan.sh" ${args[@]+"${args[@]}"})" || exit $?
printf '%s\n' "$plan" | sed '/^Preview only:/d'
# One line per selected repository: name, profile, add-ons ("-" = owner default).
selected="$(printf '%s\n' "$plan" | awk '$2 == "selected" {printf "%s\t%s\t%s\n", $1, $3, $4}')"
build="$(printf '%s\n' "$plan" | awk '$1 == "Build:" {print $2}')"
platform="$(printf '%s\n' "$plan" | awk '$1 == "Platform:" {print $2}')"
[[ "$initialize" != true || "$selected" == *hyprdots* ]] || { echo '--initialize requires Hyprdots.' >&2; exit 2; }
command -v python3 >/dev/null || { echo 'Python 3 is required.' >&2; exit 4; }
exec python3 -B "$root/lib/install.py" "$platform" "$initialize" "$system_ready" "$build" "$selected" "$attended"
