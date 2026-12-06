#!/usr/bin/env bash
# Install whereami-shell for the current user.
# Usage: ./install.sh [--name NAME] [--color COLOR] [--prefix DIR]
set -eu

SRC=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/whereami-shell"
NAME=""; COLOR=""

while [ $# -gt 0 ]; do
  case "$1" in
    --name|--color|--prefix)
      if [ -z "${2:-}" ]; then printf 'install.sh: %s requires a value\n' "$1" >&2; exit 2; fi
      case "$1" in --name) NAME=$2 ;; --color) COLOR=$2 ;; --prefix) PREFIX=$2 ;; esac
      shift 2 ;;
    -h|--help) sed -n '2,3p' "$0"; exit 0 ;;
    *) printf 'install.sh: unknown option %s\n' "$1" >&2; exit 2 ;;
  esac
done

WHEREAMI_NO_SETUP=1 . "$SRC/whereami.sh"
if [ -n "$NAME" ]; then whereami_name_valid "$NAME" || exit 2; fi
if [ -n "$COLOR" ] && ! whereami_color_valid "$COLOR"; then
  printf 'install.sh: unknown color "%s"\n' "$COLOR" >&2; exit 2
fi

# Serialize updates to the launcher, startup files and machine config.
bindir="$HOME/.local/bin"
mkdir -p "$bindir"
lock="$bindir/.whereami-install.lock"
if ! mkdir "$lock"; then
  printf 'install.sh: could not acquire installation lock %s\n' "$lock" >&2; exit 1
fi
config_tmp=""
payload=""
cleanup() {
  if [ -n "$config_tmp" ]; then rm -f "$config_tmp"; fi
  if [ -n "$payload" ]; then rm -rf "$payload"; fi
  rm -rf "$lock"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

launcher="$bindir/whereami"
mkdir -p "$PREFIX/bin"
PREFIX=$(CDPATH= cd -- "$PREFIX" && pwd -P)
if [ -e "$launcher" ] || [ -L "$launcher" ]; then
  if [ ! -f "$launcher" ] || ! grep -Eq '^# (whereami-shell launcher$|Standalone entry point: `whereami` )' "$launcher"; then
    printf 'install.sh: %s already belongs to another program\n' "$launcher" >&2; exit 1
  fi
fi
if [ ! "$SRC" -ef "$PREFIX" ]; then
  payload=$(mktemp -d "$PREFIX/.whereami-install.XXXXXX")
  mkdir "$payload/bin"
  for file in whereami.sh bin/whereami install.sh; do
    cp "$SRC/$file" "$payload/$file"
  done
  chmod +x "$payload/bin/whereami" "$payload/install.sh"
  for file in whereami.sh bin/whereami install.sh; do
    mv -f "$payload/$file" "$PREFIX/$file"
  done
else
  chmod +x "$PREFIX/bin/whereami" "$PREFIX/install.sh"
fi
if [ ! "$bindir" -ef "$PREFIX/bin" ]; then
  printf '#!/usr/bin/env bash\n# whereami-shell launcher\nexec %q "$@"\n' "$PREFIX/bin/whereami" > "$lock/launcher"
  chmod +x "$lock/launcher"
  mv -f "$lock/launcher" "$launcher"
fi

# Keep the hook valid in .profile even when a POSIX shell also reads it.
printf -v quoted_prefix '%q' "$PREFIX"
printf -v quoted_script '%q' "$PREFIX/whereami.sh"
hook="if [ -n \"\${BASH_VERSION:-}\" ] && [ -f $quoted_script ] && { ! declare -F whereami >/dev/null || [ \"\${WHEREAMI_DIR:-}\" != $quoted_prefix ]; }; then . $quoted_script; fi  # whereami-shell"
old_hook="[ -f \"$PREFIX/whereami.sh\" ] && . \"$PREFIX/whereami.sh\"  # whereami-shell"
add_hook() {
  local rc=$1
  if [ -f "$rc" ] && grep -qxF -e "$hook" -e "$old_hook" "$rc"; then return 0; fi
  printf '\n%s\n' "$hook" >> "$rc"
}

add_hook "$HOME/.bashrc"
profile="$HOME/.bash_profile"
for candidate in .bash_profile .bash_login .profile; do
  if [ -f "$HOME/$candidate" ] && [ -r "$HOME/$candidate" ]; then profile="$HOME/$candidate"; break; fi
done
# Recognize the customary unconditional source (including its file check).
# For profiles with other control flow the hook checks the loaded function at runtime.
rc_path='"?(~|\$HOME|\$\{HOME\})/\.bashrc"?'
rc_guard="(\[[[:blank:]]+-[rf][[:blank:]]+${rc_path}[[:blank:]]+\][[:blank:]]*&&[[:blank:]]*)?"
rc_source="^[[:blank:]]*${rc_guard}(source|\.)[[:blank:]]+${rc_path}[[:blank:]]*(#.*)?$"
if [ ! -f "$profile" ] || ! grep -Eq "$rc_source" "$profile" ||
   grep -Eq '^[[:blank:]]*(if|case|while|for|function)[[:blank:]]|\(\)[[:blank:]]*\{' "$profile"; then
  add_hook "$profile"
fi

update_config() {
  local config target parent hops=0
  config=$(whereami_config_path)
  # Keep a dotfile manager's symlink and replace its target atomically.
  while [ -L "$config" ]; do
    if [ "$hops" -ge 40 ]; then printf 'install.sh: symlink loop at %s\n' "$config" >&2; return 1; fi
    hops=$((hops + 1))
    target=$(readlink "$config")
    case "$target" in /*) config=$target ;; *) config=$(dirname -- "$config")/$target ;; esac
  done
  if [ -e "$config" ] && [ ! -f "$config" ]; then
    printf 'install.sh: expected a regular config file at %s\n' "$config" >&2; return 1
  fi
  if [ -f "$config" ] && [ -z "$NAME$COLOR" ]; then return 0; fi
  if [ ! -f "$config" ]; then
    NAME=${NAME:-${WHEREAMI_DEPLOY_DEFAULT_NAME:-$(whereami_hostname)}}
    whereami_name_valid "$NAME"
    COLOR=${COLOR:-$(whereami_default_color "$NAME")}
  fi
  parent=$(dirname -- "$config")
  mkdir -p "$parent"
  config_tmp=$(mktemp "$parent/.whereami-config.XXXXXX")
  if [ -f "$config" ]; then
    cp -p "$config" "$config_tmp"
    # Environment values reach awk as literal data, including backslashes.
    new_name=$NAME new_color=$COLOR awk '
      BEGIN { name=ENVIRON["new_name"]; color=ENVIRON["new_color"] }
      /^[[:space:]]*name[[:space:]]*=/ && name != "" { print "name=" name; wrote_name=1; next }
      /^[[:space:]]*color[[:space:]]*=/ && color != "" { print "color=" color; wrote_color=1; next }
      { print }
      END {
        if (name != "" && !wrote_name) print "name=" name
        if (color != "" && !wrote_color) print "color=" color
      }' "$config" > "$config_tmp"
  else
    printf 'name=%s\ncolor=%s\n' "$NAME" "$COLOR" > "$config_tmp"
  fi
  mv -f "$config_tmp" "$config"
  config_tmp=""
}

if [ -n "$NAME$COLOR${WHEREAMI_DEPLOY_DEFAULT_NAME:-}" ]; then update_config; fi
printf 'installed to %s\nOpen a new Bash shell, or source %q\n' "$PREFIX" "$HOME/.bashrc"
