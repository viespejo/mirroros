#!/usr/bin/env bats
load ../../support

setup() {
  recipe="$CFG_SOURCE_ROOT/capabilities/desktop/recording/reel/PKGBUILD"
  expected_commit=0d8ed4d
  expected_sha=413c03465d9023181c7f2400ed45edc74a457486bb86ca07b9738d09cae3cff7
  # Only source the reviewed, repository-owned recipe, not anything from the fixture.
  source "$recipe"
}

@test "the Reel recipe pins the reviewed commit and archive SHA-256" {
  [ "$_commit" = "$expected_commit" ]
  [ "${source[0]}" = "reel-${expected_commit}.tar.gz::https://codeload.github.com/omacom/omareel/tar.gz/${expected_commit}" ]
  [ "${sha256sums[0]}" = "$expected_sha" ]
  [ "${#source[@]}" = "${#sha256sums[@]}" ]
}

@test "the plugin recipe uses the same archive without patches and builds only the plugin" {
  local reel_source="${source[0]}"
  source "$CFG_SOURCE_ROOT/capabilities/desktop/recording/reel-hyprland-plugin/PKGBUILD"
  [ "$pkgname" = reel-hyprland-plugin ]
  [ "$_commit" = "$expected_commit" ]
  [ "${source[*]}" = "$reel_source" ]
  [ "${sha256sums[*]}" = "$expected_sha" ]
  declare -f build | grep -qF 'cmake -S editor/plugin'
  grep -qF 'DREEL_BUILD_HYPRLAND_PLUGIN=OFF' "$recipe"
}

@test "the seven integration patches are listed in order and checksummed" {
  [ "${_patches[*]}" = '0001-capture-region.patch 0002-notifications.patch 0003-camera-ir-filter.patch 0004-doctor-and-hints.patch 0005-editor-background.patch 0006-reel-paths.patch 0007-compositor-input-telemetry.patch' ]
  local index
  for index in "${!_patches[@]}"; do
    [ "${source[index + 1]}" = "${_patches[index]}" ]
    printf '%s  %s\n' "${sha256sums[index + 1]}" "${recipe%/*}/${_patches[index]}" | sha256sum --check
  done
}

@test "every recipe patch applies in order to the pinned archive" {
  [ -n "${REEL_SOURCE_ARCHIVE:-}" ] || skip 'set REEL_SOURCE_ARCHIVE to the pinned tarball'
  printf '%s  %s\n' "$expected_sha" "$REEL_SOURCE_ARCHIVE" | sha256sum --check
  tar -xzf "$REEL_SOURCE_ARCHIVE" -C "$BATS_TEST_TMPDIR"
  local tree="$BATS_TEST_TMPDIR/omareel-${expected_commit}" patch_file
  [ -f "$tree/recorder/go.sum" ]
  [ -f "$tree/editor/Cargo.lock" ]
  for patch_file in "${_patches[@]}"; do
    patch --batch --forward --fuzz=0 -Np1 -d "$tree" -i "${recipe%/*}/$patch_file"
  done
  cd "$tree"
  run rg -n 'omarchy-(capture-region|notification-send|osd|pkg-add|capture-webcam-list)' recorder qml editor/crates --glob '!*_test.go' --glob '!**/tests/**'
  [ "$status" -eq 1 ]
  # Input telemetry comes from Hyprland; no device access may remain in the engine.
  [ ! -e recorder/internal/telemetry/evdev.go ]
  run rg -n '"/dev/input|EVIOC|input group' recorder --glob '*.go'
  [ "$status" -eq 1 ]
}
