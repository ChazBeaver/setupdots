#!/usr/bin/env bash
# Shared, read-only validation for the coordinator and doctor.

sd_normalize_origin() {
  case "$1" in
    git@github.com:*) printf '%s\n' "${1#git@github.com:}" ;;
    https://github.com/*) printf '%s\n' "${1#https://github.com/}" ;;
    *) return 1 ;;
  esac
}

sd_checkout() {
  local dir="$1" expected="$2" top actual
  [[ -d "$dir" && ! -L "$dir" ]] || { printf 'Invalid checkout: %s\n' "$dir" >&2; return 1; }
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 1
  [[ "$(cd "$dir" && pwd -P)" == "$top" ]] || { printf 'Not a checkout root: %s\n' "$dir" >&2; return 1; }
  actual="$(git -C "$dir" config --get remote.origin.url)" || return 1
  [[ "$(sd_normalize_origin "$actual")" == "$(sd_normalize_origin "$expected")" ]] || { printf 'Unexpected origin for %s: %s\n' "$dir" "$actual" >&2; return 1; }
}

sd_script() {
  local dir="$1" rel="$2" parent root
  [[ "$rel" =~ ^\./[A-Za-z0-9_/-]+\.sh$ && "$rel" != *//* ]] || return 1
  root="$(cd "$dir" && pwd -P)" || return 1
  parent="$(cd "$dir/$(dirname "$rel")" && pwd -P)" || return 1
  [[ "$parent" == "$root" || "$parent" == "$root/"* ]] || return 1
  [[ -f "$dir/$rel" && -x "$dir/$rel" && ! -L "$dir/$rel" ]] || return 1
}

sd_registration() {
  local name="$1" dir="$2" file="$3" variable alias_name escaped
  case "$name" in
    wikinotes) variable=WIKINOTES_DIR; alias_name=wikinotes ;;
    omarchy-theme-vault) variable=OMARCHY_THEME_VAULT_DIR; alias_name=omarchy-theme-vault ;;
    setupdots) variable=SETUP_DOTS_DIR; alias_name=setupdots ;;
    *) return 1 ;;
  esac
  [[ -r "$file" ]] || return 1
  escaped="${dir//\\/\\\\}"; escaped="${escaped//\"/\\\"}"
  escaped="${escaped//\$/\\\$}"; escaped="${escaped//\`/\\\`}"
  [[ "$(awk -v v="$variable" '$0 ~ "^[[:space:]]*export[[:space:]]+" v "=" {n++} END {print n+0}' "$file")" == 1 ]] || return 1
  [[ "$(awk -v a="$alias_name" '$0 ~ "^[[:space:]]*alias[[:space:]]+" a "=" {n++} END {print n+0}' "$file")" == 1 ]] || return 1
  [[ "$(grep -Fxc "export $variable=\"$escaped\"" "$file")" == 1 ]] || return 1
  grep -Fxq "alias $alias_name=\"cd \\\$$variable\"" "$file" || return 1
  if [[ "$name" == wikinotes ]]; then
    [[ "$(awk '/^[[:space:]]*alias[[:space:]]+w=/ {n++} END {print n+0}' "$file")" == 1 ]] || return 1
    grep -Fxq 'alias w="\$WIKINOTES_DIR/scripts/wiki.sh"' "$file" || return 1
  fi
}

sd_register_setupdots() {
  local dir="$1" file="$2" escaped tmp
  escaped="${dir//\\/\\\\}"; escaped="${escaped//\"/\\\"}"
  escaped="${escaped//\$/\\\$}"; escaped="${escaped//\`/\\\`}"
  [[ -e "$file" ]] || touch "$file" || return 1
  tmp="$(mktemp "${file}.XXXXXX")" || return 1
  if ! SD_EXPORT="export SETUP_DOTS_DIR=\"$escaped\"" SD_ALIAS='alias setupdots="cd \$SETUP_DOTS_DIR"' awk '
    /^[[:space:]]*export[[:space:]]+SETUP_DOTS_DIR=/ { if (!e++) print ENVIRON["SD_EXPORT"]; next }
    /^[[:space:]]*alias[[:space:]]+setupdots=/ { if (!a++) print ENVIRON["SD_ALIAS"]; next }
    { print }
    END { if (!e) print ENVIRON["SD_EXPORT"]; if (!a) print ENVIRON["SD_ALIAS"] }
  ' "$file" > "$tmp"; then rm -f "$tmp"; return 1; fi
  mv "$tmp" "$file"
}
