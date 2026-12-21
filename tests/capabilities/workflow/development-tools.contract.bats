#!/usr/bin/env bats
# Development workflow steps through the configure entry point in both contexts.
load ../support

setup() {
  cfg_test_setup
  steps=(workflow/virtualization workflow/dev-tools workflow/utilities)
  printf 'CFG_STEPS=(%s)\n' "${steps[*]}" > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  printf '%s\n' bats bind cosign edk2-ovmf fastfetch gitleaks go-yq libisoburn lsof mitmproxy openbsd-netcat \
    pv qemu-desktop rsync shellcheck strace virt-viewer wget > "$CFG_TEST_DIR/expected-packages"
  printf '%s\n' '#!/usr/bin/bash' 'printf "systemctl %s\n" "$*" >> "$CFG_TEST_CALLS"' 'exit 97' \
    > "$CFG_TEST_DIR/bin/systemctl"
  chmod 0755 "$CFG_TEST_DIR/bin/systemctl"
}
teardown() { cfg_test_teardown; }

configuration_snapshot() {
  local lock="$1/run/mirroros/configure.lock"
  # The configure entry point owns the runtime lock, not the package steps.
  find "$1" "$CFG_TEST_HOME" ! -path "$lock" -printf '%y %m %p %l\n' | LC_ALL=C sort
  find "$1" "$CFG_TEST_HOME" ! -path "$lock" -type f -exec sha256sum -- {} + | LC_ALL=C sort
}

check_package_steps() {
  local root="$1" step package file
  local path=/usr/share/mirroros/utilities
  local delivery="$root$path" records="$root/var/lib/mirroros/configure/delivered$path"
  shift
  mkdir -p "$delivery" "$records"
  configuration_snapshot "$root" > "$CFG_TEST_DIR/before"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/first-run"
  [ "$status" -eq 0 ]
  for step in "${steps[@]}"; do
    [[ "$output" == *"$step: changed"* ]]
  done
  diff -u "$CFG_TEST_DIR/expected-packages" <(find "$CFG_TEST_INSTALLED" -type f -printf '%f\n' | LC_ALL=C sort)
  while IFS= read -r package; do
    grep -Fxq "$package"$'\t1.0-1\textra' "$CFG_TEST_DIR/first-run/packages.tsv"
  done < "$CFG_TEST_DIR/expected-packages"
  run grep -qE '(^| )(systemctl|usermod) ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  configuration_snapshot "$root" > "$CFG_TEST_DIR/after"
  diff -u "$CFG_TEST_DIR/before" <(grep -Fv -e "$delivery/" -e "$records/" "$CFG_TEST_DIR/after")
  for file in about about.jsonc about-logo.txt; do
    cmp "$CFG_TEST_DIR/code/capabilities/workflow/utilities/$file" "$delivery/$file"
    [ "$(< "$records/$file.sha256")" = "$(sha256sum < "$delivery/$file" | cut -d' ' -f1)" ]
  done
  [ "$(stat -c '%a' "$delivery/about" "$delivery/about.jsonc" "$delivery/about-logo.txt")" = $'755\n644\n644' ]
  mv "$CFG_TEST_DIR/after" "$CFG_TEST_DIR/before"

  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/second-run"
  [ "$status" -eq 0 ]
  for step in "${steps[@]}"; do
    [[ "$output" == *"$step: unchanged"* ]]
  done
  cfg_test_no_install
  run grep -qE '(^| )(systemctl|usermod) ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  configuration_snapshot "$root" > "$CFG_TEST_DIR/after"
  diff -u "$CFG_TEST_DIR/before" "$CFG_TEST_DIR/after"
}

@test "running configure installs workflow packages and About files and reruns unchanged" {
  check_package_steps "$MIRROROS_CONFIGURE_ROOT"
}

@test "target configure installs workflow packages and About files and reruns unchanged" {
  cfg_test_target_context
  check_package_steps "$CFG_TEST_TARGET_ROOT" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
}
