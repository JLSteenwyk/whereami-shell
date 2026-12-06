. "$WHEREAMI_ROOT/whereami.sh"

# Fake ssh: runs the remote command locally with HOME set to a "remote" dir.
fake_ssh() {
  mkdir -p "$HOME/fakebin" "$HOME/remote"
  cat > "$HOME/fakebin/ssh" <<'SSH'
#!/usr/bin/env bash
echo "$*" >> "$FAKE_SSH_LOG"
# skip options, take host, rest is the command
while [ $# -gt 0 ]; do case "$1" in -*) shift 2;; *) break;; esac; done
host=$1; shift
HOME="$FAKE_REMOTE_HOME" exec bash -c "$*"
SSH
  chmod +x "$HOME/fakebin/ssh"
  export FAKE_SSH_LOG="$HOME/ssh.log" FAKE_REMOTE_HOME="$HOME/remote"
  PATH="$HOME/fakebin:$PATH"
}

test_deploy_installs_on_remote_with_name_and_color() {
  fake_ssh
  whereami deploy threadripper --name threadripper --color magenta >/dev/null
  grep -q '^threadripper' "$FAKE_SSH_LOG"
  [ -f "$HOME/remote/.local/share/whereami-shell/whereami.sh" ]
  grep -q 'whereami-shell/whereami.sh' "$HOME/remote/.bashrc"
  assert_eq "name=threadripper
color=magenta" "$(cat "$HOME/remote/.config/whereami/config")"
}

test_deploy_defaults_name_to_host() {
  fake_ssh
  whereami deploy dgx-spark-1 >/dev/null
  grep -q 'name=dgx-spark-1' "$HOME/remote/.config/whereami/config"
}

test_deploy_strips_user_from_default_name() {
  fake_ssh
  whereami deploy jacob@dgx-spark-1 >/dev/null
  grep -q 'name=dgx-spark-1' "$HOME/remote/.config/whereami/config"
}

test_deploy_requires_host() {
  assert_fails whereami deploy >/dev/null 2>&1
}

test_deploy_rejects_bad_color() {
  fake_ssh
  assert_fails whereami deploy box --color purple >/dev/null 2>&1
  [ ! -e "$FAKE_SSH_LOG" ]
}

test_deploy_treats_name_as_data_and_updates_only_requested_fields() {
  fake_ssh
  local cli="$WHEREAMI_ROOT/bin/whereami" config="$FAKE_REMOTE_HOME/.config/whereami/config"
  local label="O'Brien's work station"
  "$cli" deploy person@work.example --name "$label" --color green >/dev/null
  assert_eq "$label" "$(HOME="$FAKE_REMOTE_HOME" "$FAKE_REMOTE_HOME/.local/bin/whereami" name)"
  cat >> "$config" <<'CONFIG'
# custom settings
tint=always
background=#123456
label=on
future=keep
CONFIG
  cp "$config" "$HOME/original"
  "$cli" deploy person@work.example >/dev/null
  cmp "$HOME/original" "$config"
  "$cli" deploy person@work.example --color blue >/dev/null
  sed 's/^color=green$/color=blue/' "$HOME/original" > "$HOME/expected"
  cmp "$HOME/expected" "$config"
  "$cli" deploy person@work.example --name 'render node' >/dev/null
  sed -e 's/^name=.*/name=render node/' -e 's/^color=green$/color=blue/' "$HOME/original" > "$HOME/expected"
  cmp "$HOME/expected" "$config"
}

test_deploy_missing_values_return_usage_before_ssh() {
  fake_ssh
  local opt result pid tick
  for opt in --name --color; do
    result=0
    "$WHEREAMI_ROOT/bin/whereami" deploy machine "$opt" 2>"$HOME/err" &
    pid=$!
    for ((tick=0; tick<40; tick++)); do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.05
    done
    if kill -0 "$pid" 2>/dev/null; then
      kill "$pid"; wait "$pid" 2>/dev/null || :
      printf 'deploy hung on %s\n' "$opt" >&2; return 1
    fi
    wait "$pid" || result=$?
    assert_eq 2 "$result"
    assert_contains "$(cat "$HOME/err")" "$opt requires a value"
    [ ! -e "$FAKE_SSH_LOG" ]
  done
}

test_deploy_initializes_color_from_default_host_name() {
  fake_ssh
  "$WHEREAMI_ROOT/bin/whereami" deploy person@compute.example >/dev/null
  assert_eq "name=compute
color=$(whereami_default_color compute)" "$(cat "$FAKE_REMOTE_HOME/.config/whereami/config")"
}
