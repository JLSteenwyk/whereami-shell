. "$WHEREAMI_ROOT/whereami.sh"

test_name_falls_back_to_short_hostname() {
  whereami_load_config
  assert_eq "$(hostname -s 2>/dev/null || hostname)" "$(whereami name)"
}

test_config_file_sets_name_and_color() {
  mkdir -p "$HOME/.config/whereami"
  printf 'name=threadripper\ncolor=magenta\n' > "$HOME/.config/whereami/config"
  whereami_load_config
  assert_eq threadripper "$(whereami name)"
  assert_eq magenta "$(whereami_effective_color)"
}

test_config_ignores_comments_blank_lines_and_spaces() {
  mkdir -p "$HOME/.config/whereami"
  printf '# comment\n\n  name = dgx-spark-1  \ncolor= cyan\n' > "$HOME/.config/whereami/config"
  whereami_load_config
  assert_eq dgx-spark-1 "$(whereami name)"
  assert_eq cyan "$(whereami_effective_color)"
}

test_config_file_is_not_executed() {
  mkdir -p "$HOME/.config/whereami"
  printf 'name=safe\ntouch %s/pwned\n$(touch %s/pwned2)\n' "$HOME" "$HOME" > "$HOME/.config/whereami/config"
  whereami_load_config
  assert_eq safe "$(whereami name)"
  [ ! -e "$HOME/pwned" ] && [ ! -e "$HOME/pwned2" ]
}

test_env_overrides_config_file() {
  mkdir -p "$HOME/.config/whereami"
  printf 'name=fromfile\ncolor=red\n' > "$HOME/.config/whereami/config"
  WHEREAMI_NAME=fromenv WHEREAMI_COLOR=blue
  whereami_load_config
  assert_eq fromenv "$(whereami name)"
  assert_eq blue "$(whereami_effective_color)"
}

test_whereami_config_env_points_to_alternate_file() {
  printf 'name=alt\n' > "$HOME/alt.conf"
  WHEREAMI_CONFIG="$HOME/alt.conf"
  whereami_load_config
  assert_eq alt "$(whereami name)"
}

test_default_color_is_deterministic_and_in_palette() {
  a=$(whereami_default_color macbook)
  b=$(whereami_default_color macbook)
  c=$(whereami_default_color threadripper)
  assert_eq "$a" "$b"
  case "$a" in red|green|yellow|blue|magenta|cyan) ;; *) echo "bad color $a" >&2; return 1;; esac
  case "$c" in red|green|yellow|blue|magenta|cyan) ;; *) echo "bad color $c" >&2; return 1;; esac
}

test_config_edits_reload_without_overriding_user_environment() {
  export WHEREAMI_CONFIG="$HOME/config"
  printf 'name=first\ncolor=red\ntint=ssh\nlabel=off\n' > "$WHEREAMI_CONFIG"
  whereami_setup
  printf 'name=second\ncolor=cyan\ntint=always\nbackground=#ABCDEF\nlabel=on\n' > "$WHEREAMI_CONFIG"
  whereami > "$HOME/status"
  assert_contains "$(cat "$HOME/status")" "name:    second"
  assert_contains "$(cat "$HOME/status")" "tint:    always (#ABCDEF)"
  assert_contains "$(cat "$HOME/status")" "label:   on"
  assert_contains "$(cat "$HOME/status")" "color:   cyan"
  assert_eq second "$(bash -c 'whereami name')"
  assert_eq "$(printf '\033]11;#ABCDEF\007')" "$(TERM=xterm whereami_tint)"
  assert_contains "$(whereami ps1)" "second"
  export WHEREAMI_NAME=override WHEREAMI_COLOR=blue WHEREAMI_LABEL=off
  export WHEREAMI_TINT=off WHEREAMI_BACKGROUND='#123456'
  whereami > "$HOME/status"
  assert_eq override "$(whereami name)"
  assert_contains "$(cat "$HOME/status")" "tint:    off (#123456)"
  assert_contains "$(cat "$HOME/status")" "color:   blue"
  assert_contains "$(cat "$HOME/status")" "label:   off"
  assert_eq override "$(bash -c 'whereami name')"
  assert_eq "" "$(whereami ps1)"
  assert_eq "" "$(TERM=xterm whereami_tint)"
  unset WHEREAMI_NAME WHEREAMI_COLOR WHEREAMI_LABEL WHEREAMI_TINT WHEREAMI_BACKGROUND
  assert_eq second "$(whereami name)"
}
