test_install_copies_files_and_appends_source_line() {
  touch "$HOME/.bashrc"
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  [ -f "$HOME/.local/share/whereami-shell/whereami.sh" ]
  [ -x "$HOME/.local/share/whereami-shell/bin/whereami" ]
  grep -q 'whereami-shell/whereami.sh' "$HOME/.bashrc"
}

test_install_is_idempotent() {
  touch "$HOME/.bashrc"
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  n=$(grep -c 'whereami-shell/whereami.sh' "$HOME/.bashrc")
  assert_eq 1 "$n"
}

test_install_creates_bashrc_when_missing() {
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  grep -q 'whereami-shell/whereami.sh' "$HOME/.bashrc"
}

test_install_with_name_writes_config() {
  "$WHEREAMI_ROOT/install.sh" --name macbook --color green >/dev/null
  assert_eq "name=macbook
color=green" "$(cat "$HOME/.config/whereami/config")"
}

test_installed_copy_works_from_bashrc() {
  "$WHEREAMI_ROOT/install.sh" --name box --color red >/dev/null
  out=$(bash -ic 'whereami name' 2>/dev/null)
  assert_eq box "$out"
}

test_install_also_hooks_bash_profile_that_skips_bashrc() {
  printf 'export PATH=/x:$PATH\n' > "$HOME/.bash_profile"
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  grep -q 'whereami-shell/whereami.sh' "$HOME/.bash_profile"
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  assert_eq 1 "$(grep -c 'whereami-shell/whereami.sh' "$HOME/.bash_profile")"
}

test_install_leaves_bash_profile_alone_when_it_sources_bashrc() {
  printf '[ -f ~/.bashrc ] && . ~/.bashrc\n' > "$HOME/.bash_profile"
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  assert_fails grep -q 'whereami-shell' "$HOME/.bash_profile"
}

test_install_copies_installer_so_deploy_works_from_prefix() {
  "$WHEREAMI_ROOT/install.sh" >/dev/null
  [ -x "$HOME/.local/share/whereami-shell/install.sh" ]
}

test_login_shell_shows_prompt_after_install() {
  printf 'export PATH=/x:$PATH\n' > "$HOME/.bash_profile"
  "$WHEREAMI_ROOT/install.sh" --name box --color red >/dev/null
  out=$(bash -lic 'whereami name' 2>/dev/null)
  assert_eq box "$out"
}

test_fresh_login_and_nonlogin_shells_find_function_and_executable() {
  local prefix="$HOME/My Tools/where am I" rc command
  local install="$WHEREAMI_ROOT/install.sh"
  printf '%s\n' '# Keep my interactive settings' > "$HOME/.bashrc"
  "$install" --prefix "$prefix" --name workstation >/dev/null
  "$install" --prefix "$prefix" >/dev/null
  assert_eq 1 "$(grep -cF '# whereami-shell' "$HOME/.bashrc")"
  assert_eq 1 "$(grep -cF '# whereami-shell' "$HOME/.bash_profile")"
  grep -qxF '# Keep my interactive settings' "$HOME/.bashrc"
  cd "$HOME"
  command='type -t whereami && whereami name && bash -c "whereami name"'
  for rc in -lic -ic; do
    assert_eq 'function
workstation
workstation' "$(bash "$rc" "$command" 2>/dev/null)"
  done
  assert_eq workstation "$(PATH="$HOME/.local/bin:$PATH" bash --noprofile --norc -c 'whereami name')"
  assert_eq workstation "$(bash --noprofile --norc -c '"$HOME/.local/bin/whereami" name')"
}

test_login_file_precedence_preserves_existing_profiles() {
  local choice other rc
  for choice in .profile .bash_login .bash_profile; do
    printf 'export STARTED_FROM=%s\n# .bashrc is for interactive shells\n' "$choice" > "$HOME/$choice"
    for other in .profile .bash_login; do
      if [ "$other" != "$choice" ] && [ -f "$HOME/$other" ]; then cp "$HOME/$other" "$HOME/$other.saved"; fi
    done
    "$WHEREAMI_ROOT/install.sh" --name loginbox >/dev/null
    assert_eq "$choice loginbox" "$(bash -lic 'echo "$STARTED_FROM $(whereami name)"' 2>/dev/null)"
    for other in .profile .bash_login; do
      if [ "$other" != "$choice" ] && [ -f "$HOME/$other.saved" ]; then cmp "$HOME/$other" "$HOME/$other.saved"; fi
    done
    if [ "$choice" != .bash_profile ]; then [ ! -e "$HOME/.bash_profile" ]; fi
  done
}

test_existing_profile_hook_and_noninteractive_command() {
  printf '%s\n' '[ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"' > "$HOME/.bash_profile"
  printf '%s\n' 'case $- in *i*) ;; *) return ;; esac' > "$HOME/.bashrc"
  cp "$HOME/.bash_profile" "$HOME/original"
  "$WHEREAMI_ROOT/install.sh" --name host-a >/dev/null
  cmp "$HOME/original" "$HOME/.bash_profile"
  assert_eq host-a "$(bash -lic 'whereami name' 2>/dev/null)"
  cd "$HOME"
  assert_eq host-a "$(bash -c '. ~/.bashrc; ~/.local/bin/whereami name')"
}

test_conditional_bashrc_in_login_profile_has_working_fallback() {
  cat > "$HOME/.bash_profile" <<'PROFILE'
if [ -n "${OTHER_PROFILE:-}" ]; then
  . ~/.bashrc
fi
PROFILE
  "$WHEREAMI_ROOT/install.sh" --name conditional >/dev/null
  assert_eq 'function conditional' "$(bash -lic 'echo "$(type -t whereami) $(whereami name)"' 2>/dev/null)"
}

test_named_reinstall_preserves_symlinked_config_and_unknown_keys() {
  local dir="$HOME/.config/whereami"
  mkdir -p "$dir"
  printf ' name = before\ncolor=red\n# keep\ncustom=unrelated\n' > "$HOME/dotfile"
  ln -s ../../dotfile "$dir/config"
  "$WHEREAMI_ROOT/install.sh" --name "builder's Mac" >/dev/null
  [ -L "$dir/config" ]
  assert_eq "name=builder's Mac
color=red
# keep
custom=unrelated" "$(cat "$HOME/dotfile")"
}

test_local_prefix_uses_the_executable_directly() {
  local prefix="$HOME/.local"
  "$WHEREAMI_ROOT/install.sh" --prefix "$prefix" --name local-prefix >/dev/null
  "$WHEREAMI_ROOT/install.sh" --prefix "$prefix" >/dev/null
  cmp "$WHEREAMI_ROOT/bin/whereami" "$prefix/bin/whereami"
  cd "$HOME"
  assert_eq local-prefix "$(PATH="$prefix/bin:$PATH" bash -c 'whereami name')"
}
