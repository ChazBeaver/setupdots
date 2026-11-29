#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# Read-only build preview. No manifest field is interpreted as shell code.
# Written for the system Bash 3.2 on macOS.
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
manifest="$root/config/repositories.tsv"
builds="$root/config/builds.tsv"
mode=''
selection=''
build=''

usage() {
  printf '%s\n' 'Usage: ./plan.sh --guided | --non-interactive [--build NAME] [--select repo,repo]'
  printf '%s\n' 'Without --build, the platform default build is used (config/builds.tsv).'
  printf '%s\n' 'Without --select, the build decides which repositories are installed.'
}
while (($#)); do
  case "$1" in
    --guided|--non-interactive)
      [[ -z "$mode" ]] || { usage >&2; exit 2; }
      mode="$1" ;;
    --select)
      (($# >= 2)) || { usage >&2; exit 2; }
      [[ -z "$selection" && -n "$2" ]] || { usage >&2; exit 2; }
      selection="$2"; shift ;;
    --build)
      (($# >= 2)) || { usage >&2; exit 2; }
      [[ -z "$build" && "$2" =~ ^[a-z][a-z0-9-]*$ ]] || { usage >&2; exit 2; }
      build="$2"; shift ;;
    --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done
[[ -n "$mode" ]] || { usage >&2; exit 2; }
[[ "$mode" != --guided || -z "$selection" ]] || { usage >&2; exit 2; }

# Platform classes: macos, linux (Omarchy Quattro), and linux-other (any other
# Linux, such as a Raspberry Pi or homelab server). Anything else fails closed.
case "$(uname -s)" in
  Darwin) os=macos; class=macos; default_build=macos-full ;;
  Linux)
    if [[ -f "${SETUPDOTS_SYSTEM_ROOT:-/}/usr/share/omarchy/default/hypr/bootstrap.lua" ]]; then
      os=linux; class=omarchy; default_build=omarchy-full
    else
      os=linux-other; class=other; default_build=homelab-lite
    fi ;;
  *) printf '%s\n' 'Unsupported operating system.' >&2; exit 1 ;;
esac
[[ -r "$manifest" ]] || { printf '%s\n' 'Manifest is missing.' >&2; exit 1; }
awk -F '\t' 'NF && $0 !~ /^#/ && (NF != 6 || $0 ~ /\r/ || $0 ~ /\t\t/ || $0 ~ /\t$/) {exit 1}' "$manifest" || {
  printf '%s\n' 'Malformed manifest row.' >&2; exit 1;
}
names='|'
required='|'
eligible='|'
while IFS=$'\t' read -r name source platform policy install doctor; do
  [[ -z "$name" || "$name" == \#* ]] && continue
  [[ "$name" =~ ^[a-z][a-z0-9-]*$ && "$name" != setupdots && "$names" != *"|$name|"* ]] || { printf 'Invalid repository: %s\n' "$name" >&2; exit 1; }
  [[ "$source" =~ ^git@github\.com:[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.git$ || "$source" =~ ^https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.git$ ]] || { printf 'Invalid source: %s\n' "$name" >&2; exit 1; }
  [[ "$platform" == all || "$platform" == linux ]] && [[ "$policy" == required || "$policy" == default || "$policy" == optional ]] || { printf 'Invalid policy: %s\n' "$name" >&2; exit 1; }
  case "$name" in
    appdots) [[ "$platform" == all && "$policy" == required ]] || { printf 'Required platform policy violated: %s\n' "$name" >&2; exit 1; } ;;
    wikinotes) [[ "$platform" == all ]] || { printf 'Platform policy violated: %s\n' "$name" >&2; exit 1; } ;;
    hyprdots|agentdots|omarchy-theme-vault) [[ "$platform" == linux ]] || { printf 'Linux-only platform policy violated: %s\n' "$name" >&2; exit 1; } ;;
  esac
  for path in "$install" "$doctor"; do
    [[ "$path" == - && "$path" == "$doctor" ]] && continue
    [[ "$path" =~ ^\./[A-Za-z0-9_/-]+\.sh$ && "$path" != *//* && "$path" != *'/../'* ]] || { printf 'Invalid script path: %s\n' "$name" >&2; exit 1; }
  done
  [[ "$install" != - ]] || { printf 'Missing installer: %s\n' "$name" >&2; exit 1; }
  names+="$name|"
  # "all" rows run on every platform class; "linux" rows only on Omarchy.
  if [[ "$platform" == all || "$os" == linux ]]; then
    eligible+="$name|"
    [[ "$policy" != required ]] || required+="$name|"
  fi
done < "$manifest"
[[ "$required" == *'|appdots|'* ]] || { printf '%s\n' 'Manifest must require Appdots.' >&2; exit 1; }

# Builds: build<TAB>platform<TAB>repository<TAB>profile<TAB>add-ons.
# Setupdots stores names only; each owner defines what a profile contains.
[[ -r "$builds" ]] || { printf '%s\n' 'Build list is missing.' >&2; exit 1; }
awk -F '\t' 'NF && $0 !~ /^#/ && (NF != 5 || $0 ~ /\r/ || $0 ~ /\t\t/ || $0 ~ /\t$/) {exit 1}' "$builds" || {
  printf '%s\n' 'Malformed build row.' >&2; exit 1;
}
seen_rows='|'
while IFS=$'\t' read -r b_name b_platform b_repo b_profile b_addons || [[ -n "$b_name" ]]; do
  [[ -z "$b_name" || "$b_name" == \#* ]] && continue
  [[ "$b_name" =~ ^[a-z][a-z0-9-]*$ ]] || { printf 'Invalid build name: %s\n' "$b_name" >&2; exit 1; }
  [[ "$b_platform" == omarchy || "$b_platform" == macos || "$b_platform" == other || "$b_platform" == any ]] || { printf 'Invalid build platform: %s\n' "$b_name" >&2; exit 1; }
  [[ "$names" == *"|$b_repo|"* ]] || { printf 'Build %s names an unknown repository: %s\n' "$b_name" "$b_repo" >&2; exit 1; }
  [[ "$b_profile" == - || "$b_profile" =~ ^[a-z][a-z0-9-]*$ ]] || { printf 'Invalid profile in build %s: %s\n' "$b_name" "$b_repo" >&2; exit 1; }
  [[ "$b_addons" == - || "$b_addons" =~ ^[a-z][a-z0-9-]*(,[a-z][a-z0-9-]*)*$ ]] || { printf 'Invalid add-ons in build %s: %s\n' "$b_name" "$b_repo" >&2; exit 1; }
  [[ "$b_profile" != - || "$b_addons" == - ]] || { printf 'Build %s gives add-ons without a profile: %s\n' "$b_name" "$b_repo" >&2; exit 1; }
  # Profiles are passed only to ./install.sh, the entry point that offers --list.
  [[ "$b_profile" == - || "$(awk -F '\t' -v r="$b_repo" '$1 == r {print $5; exit}' "$manifest")" == ./install.sh ]] || { printf 'Build %s gives a profile to %s, whose entry point takes none.\n' "$b_name" "$b_repo" >&2; exit 1; }
  [[ "$seen_rows" != *"|$b_name/$b_repo|"* ]] || { printf 'Build %s lists a repository twice: %s\n' "$b_name" "$b_repo" >&2; exit 1; }
  seen_rows+="$b_name/$b_repo|"
done < "$builds"
[[ -n "$build" ]] || build="$default_build"
build_platform="$(awk -F '\t' -v b="$build" '$1 == b {print $2; exit}' "$builds")"
[[ -n "$build_platform" ]] || { printf 'Unknown build: %s\n' "$build" >&2; exit 2; }
mixed="$(awk -F '\t' 'NF && $0 !~ /^#/ { if (($1 in seen) && seen[$1] != $2) print $1; seen[$1] = $2 }' "$builds" | sort -u | tr '\n' ' ')"
[[ -z "$mixed" ]] || { printf 'Build mixes platforms: %s\n' "$mixed" >&2; exit 1; }
[[ "$build_platform" == any || "$build_platform" == "$class" ]] || { printf 'Build %s is for %s, not this platform (%s).\n' "$build" "$build_platform" "$class" >&2; exit 2; }
build_field() { # REPOSITORY COLUMN: profile (4) or add-ons (5), "-" when the build omits it
  awk -F '\t' -v b="$build" -v r="$1" -v c="$2" '$1 == b && $3 == r {print $c; found = 1; exit} END {if (!found) print "-"}' "$builds"
}
build_repos='|'
while IFS= read -r b_repo; do
  [[ "$eligible" == *"|$b_repo|"* ]] || { printf 'Build %s includes %s, which is not available on this platform.\n' "$build" "$b_repo" >&2; exit 1; }
  build_repos+="$b_repo|"
done < <(awk -F '\t' -v b="$build" '$1 == b {print $3}' "$builds")

[[ "$mode" != --guided || -t 0 ]] || { printf '%s\n' 'Guided mode requires a terminal.' >&2; exit 1; }
selected="$required"
if [[ "$mode" == --non-interactive && -z "$selection" ]]; then
  while IFS=$'\t' read -r name source platform policy install doctor; do
    [[ -z "$name" || "$name" == \#* ]] && continue
    [[ "$build_repos" == *"|$name|"* && "$selected" != *"|$name|"* ]] || continue
    selected+="$name|"
  done < "$manifest"
elif [[ "$mode" == --non-interactive ]]; then
  [[ "$selection" != ,* && "$selection" != *, && "$selection" != *,,* ]] || { printf '%s\n' 'Invalid selection.' >&2; exit 2; }
  old_ifs="$IFS"; IFS=',' read -r -a choices <<< "$selection"; IFS="$old_ifs"
  for name in "${choices[@]}"; do
    [[ "$eligible" == *"|$name|"* && "$name" =~ ^[a-z][a-z0-9-]*$ ]] || { printf 'Ineligible or unknown repository: %s\n' "$name" >&2; exit 1; }
    [[ "$selected" == *"|$name|"* ]] || selected+="$name|"
  done
elif [[ "$mode" == --guided ]]; then
  while IFS=$'\t' read -r name source platform policy install doctor; do
    [[ -z "$name" || "$name" == \#* ]] && continue
    [[ "$policy" != required && "$eligible" == *"|$name|"* ]] || continue
    while :; do
      printf 'Install %s? [y/N] ' "$name" >&2
      IFS= read -r answer </dev/tty || { printf '\nSelection cancelled.\n' >&2; exit 1; }
      case "$answer" in y|Y|yes|YES) selected+="$name|"; break;; ''|n|N|no|NO) break;; *) printf '%s\n' 'Enter y or n.' >&2;; esac
    done
  done < "$manifest"
fi
printf 'Platform: %s\n' "$os"
printf 'Build: %s\n' "$build"
# Selected rows end with the profile and add-ons the build passes to the owner
# ("-" means the owner's own default; no option is passed).
while IFS=$'\t' read -r name source platform policy install doctor; do
  [[ -z "$name" || "$name" == \#* ]] && continue
  if [[ "$eligible" != *"|$name|"* ]]; then printf '%-22s %s\n' "$name" 'platform skip'
  elif [[ "$selected" == *"|$name|"* ]]; then
    printf '%-22s %s %s %s\n' "$name" selected "$(build_field "$name" 4)" "$(build_field "$name" 5)"
  else printf '%-22s %s\n' "$name" 'not selected'; fi
done < "$manifest"
printf '%s\n' 'Preview only: no repositories were cloned or installed.'
