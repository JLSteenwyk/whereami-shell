test_runner_reports_early_assertion_and_fails_suite() {
  local fixture="$HOME/fixture/tests" result
  mkdir -p "$fixture"
  cp "$WHEREAMI_ROOT/tests/run.sh" "$fixture/"
  printf '%s\n' 'test_early_failure() {' '  assert_eq expected wrong' \
    '  assert_eq ok ok' '}' > "$fixture/test_sample.sh"
  result=0
  "$fixture/run.sh" > "$HOME/result" || result=$?
  assert_eq 1 "$result"
  assert_contains "$(cat "$HOME/result")" "FAIL test_early_failure"
  assert_contains "$(cat "$HOME/result")" "0 passed, 1 failed"
}
