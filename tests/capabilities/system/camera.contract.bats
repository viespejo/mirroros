#!/usr/bin/env bats
# system/camera through configure with disposable roots and package doubles.
load ../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(system/camera)\n' >"$CFG_TEST_DIR/code/capabilities/configure-steps"
}
teardown() { cfg_test_teardown; }

@test "running configure delivers the camera command and converges without device access" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  [[ "$output" == *'system/camera: changed'* ]]
  [ -f "$CFG_TEST_INSTALLED/v4l-utils" ]
  [ -f "$CFG_TEST_INSTALLED/jq" ]
  : >"$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/rerun"
  [ "$status" -eq 0 ]
  [[ "$output" == *'system/camera: unchanged'* ]]
  cfg_test_no_install
  ! grep -Eq 'v4l2-ctl|pw-dump' "$CFG_TEST_CALLS"
}

@test "installer configure delivers the tracked executable in the target root" {
  cfg_test_target_context
  local root="$CFG_TEST_TARGET_ROOT"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice
  [ "$status" -eq 0 ]
  [ -x "$root/usr/share/mirroros/camera/camera-control" ]
  [ -x "$root/usr/share/mirroros/camera/webcam-list" ]
  [ -f "$CFG_TEST_INSTALLED/v4l-utils" ]
  [ -f "$CFG_TEST_INSTALLED/jq" ]
  [ ! -e "$CFG_TEST_HOME/.local/state/mirroros/camera" ]
}
