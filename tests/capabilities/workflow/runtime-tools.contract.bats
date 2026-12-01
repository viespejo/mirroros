#!/usr/bin/env bats
# Arch runtime and CLI packages through configure in both contexts.
load ../support

setup() {
  cfg_test_setup
  steps=(workflow/utilities workflow/toolchains workflow/cloud-tools)
  printf 'CFG_STEPS=(%s)\n' "${steps[*]}" > "$CFG_TEST_DIR/code/capabilities/configure-steps"
}
teardown() { cfg_test_teardown; }

check_runtime_packages() {
  local index=0 step declaration package repo
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/first-run"
  [ "$status" -eq 0 ]
  for step in "${steps[@]}"; do
    index=$((index + 1))
    [[ "$output" == *"== $index/3 $step =="* ]]
    [[ "$output" == *"$step: changed"* ]]
  done
  for declaration in go/extra python/core uv/extra helm/extra terraform/extra mitmproxy/extra; do
    package=${declaration%/*}
    repo=${declaration#*/}
    [ -f "$CFG_TEST_INSTALLED/$package" ]
    grep -Eq "pacman -S --needed --noconfirm -- .*${repo}/${package}( |$)" "$CFG_TEST_CALLS"
    grep -Fq "$package"$'\t1.0-1\t' "$CFG_TEST_DIR/first-run/packages.tsv"
  done
  ! grep -Eq '(^| )(systemctl|usermod) ' "$CFG_TEST_CALLS"

  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/second-run"
  [ "$status" -eq 0 ]
  for step in "${steps[@]}"; do
    [[ "$output" == *"$step: unchanged"* ]]
  done
  cfg_test_no_install
  ! grep -Eq '(^| )(systemctl|usermod) ' "$CFG_TEST_CALLS"
}

@test "running configure delivers Arch runtime and CLI packages once" {
  check_runtime_packages
}

@test "target configure delivers Arch runtime and CLI packages once" {
  cfg_test_target_context
  check_runtime_packages --target-root "$CFG_TEST_TARGET_ROOT" --user alice
}

check_heidisql_package() {
  printf 'CFG_STEPS=(workflow/database-client)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  export CFG_TEST_MAKEPKG_TAMPER=heidisql
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/tampered"
  [ "$status" -eq 5 ]
  [ ! -f "$CFG_TEST_INSTALLED/heidisql-qt6-bin" ]
  ! grep -q '^pacman -U ' "$CFG_TEST_CALLS"
  unset CFG_TEST_MAKEPKG_TAMPER

  printf '12.21-1\n' > "$CFG_TEST_INSTALLED/heidisql-qt6-bin"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/first-run"
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/database-client: changed'* ]]
  grep -Fxq $'heidisql-qt6-bin\t12.22-1.1\tlocal' "$CFG_TEST_DIR/first-run/packages.tsv"
  grep -Fxq 'ldd /opt/heidisql/heidisql' "$CFG_TEST_CALLS"
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/second-run"
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/database-client: unchanged'* ]]
  ! grep -Eq '^(makepkg|pacman -[SU]) ' "$CFG_TEST_CALLS"

  export CFG_TEST_HEIDISQL_MISSING_LIBRARY=1
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/unresolved"
  [ "$status" -ne 0 ]
  grep -q 'libQt6Pas.so.6 => not found' "$CFG_TEST_DIR/unresolved/configure.log"
}

@test "running HeidiSQL recipe verifies the digest and resolves libraries without rebuilding" {
  check_heidisql_package
}

@test "target HeidiSQL recipe builds as the user and checks libraries inside the chroot" {
  cfg_test_target_context
  check_heidisql_package --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  grep -Fq "arch-chroot $CFG_TEST_TARGET_ROOT env LC_ALL=C ldd /opt/heidisql/heidisql" "$CFG_TEST_CALLS"
}
