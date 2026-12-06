#!/usr/bin/env bash
# Exercise the installed interactive hook in a real pane on a private server.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d /tmp/whereami-tmux.XXXXXX)
tmux_cmd=(tmux -S "$work/socket" -f /dev/null)
cleanup() { "${tmux_cmd[@]}" kill-server 2>/dev/null || :; rm -rf "$work"; }
trap cleanup EXIT
export HOME="$work/home" SHELL="$BASH" TERM=xterm-256color
unset XDG_DATA_HOME XDG_CONFIG_HOME BASH_ENV SSH_TTY SSH_CLIENT SSH_CONNECTION TMUX
for var in ${!WHEREAMI_@}; do unset "$var"; done
mkdir "$HOME"
"$root/install.sh" --name build-node --color cyan >/dev/null
printf 'label=on\n' >> "$HOME/.config/whereami/config"
export WHEREAMI_COLOR_ENABLED=0
# A server left running by an older local installation has an exported cache.
export WHEREAMI_SESSION=local
"${tmux_cmd[@]}" new-session -d -s audit 'sleep 30'
"${tmux_cmd[@]}" set-environment -t audit SSH_CONNECTION '192.0.2.1 5000 192.0.2.2 22'
cat > "$HOME/check.sh" <<'CHECK'
type -t whereami > "$HOME/kind"
whereami > "$HOME/status"
whereami ps1 > "$HOME/label"
whereami_tint > "$HOME/tint"
touch "$HOME/done"
CHECK
"${tmux_cmd[@]}" new-window -d -t audit "$BASH" -ic '. "$HOME/check.sh"'
for ((i=0; i<100; i++)); do
  [ ! -f "$HOME/done" ] || break
  sleep 0.05
done
[ -f "$HOME/done" ]
grep -qx function "$HOME/kind"
grep -qx 'session: ssh' "$HOME/status"
grep -qx 'tmux:    yes' "$HOME/status"
grep -qx 'SSH    build-node ' "$HOME/label"
printf '\033Ptmux;\033\033]11;#0a2e33\007\033\\' > "$HOME/expected"
cmp "$HOME/expected" "$HOME/tint"
printf 'tmux pane passed status, label and tint checks\n'
