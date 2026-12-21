#!/usr/bin/env bats
# desktop/music through configure with disposable roots and package/build doubles.
load ../../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(desktop/music)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
}
teardown() { cfg_test_teardown; }

@test "music declares its prerequisites and pins the reviewed cliamp source" {
  local music="$CFG_SOURCE_ROOT/capabilities/desktop/music" package
  grep -qx 'base-devel core' "$music/packages"
  for package in go alsa-lib flac libvorbis libogg mpg123 yt-dlp spotify-launcher; do
    grep -qx "$package extra" "$music/packages"
  done
  grep -qx 'ffmpeg extra' "$CFG_SOURCE_ROOT/capabilities/desktop/files/packages"
  grep -qx 'pkgver=3.0.2' "$music/cliamp/PKGBUILD"
  grep -qx 'pkgrel=1' "$music/cliamp/PKGBUILD"
  grep -Fq 'https://github.com/bjarneo/cliamp/archive/refs/tags/v${pkgver}.tar.gz' "$music/cliamp/PKGBUILD"
  grep -qx "sha256sums=('0172ae9c88a69f76834c0d90fa6be5049b921ed67f3e9e93c6cef27663f777fd')" "$music/cliamp/PKGBUILD"
  ! grep -q 'python-secretstorage' "$music/packages" "$music/cliamp/PKGBUILD"
}

@test "running configure builds cliamp once, installs the music packages and reruns unchanged" {
  local cache="$CFG_TEST_HOME/.cache/mirroros/cliamp"
  local spotify="$MIRROROS_CONFIGURE_ROOT/etc/spotify-launcher.conf"
  # The unmodified upstream v0.6.7 file installed by Arch extra 0.6.7-3.
  cat > "$spotify" <<'EOF'
[spotify]
## Pass extra arguments to the spotify executable
## You can test this with `spotify-launcher -v --skip-update --no-exec`
#extra_arguments = []
## On HiDPI displays spotify doesn't pick up the scale factor automatically
#extra_arguments = ["--force-device-scale-factor=2.0"]
## On wayland you might need
#extra_arguments = ["--enable-features=UseOzonePlatform", "--ozone-platform=wayland"]
## How often to try to resume the download until giving up (0 for unlimited)
#download_attempts = 5
EOF
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/first/configure.log" >&3; return 1; }
  [[ "$output" == *'desktop/music: changed'* ]]
  [ -f "$CFG_TEST_INSTALLED/yt-dlp" ]
  [ -f "$CFG_TEST_INSTALLED/spotify-launcher" ]
  [ "$(< "$CFG_TEST_INSTALLED/cliamp")" = 3.0.2-1 ]
  grep -qxF 'runuser -u alice' "$CFG_TEST_CALLS"
  grep -qxF 'makepkg --force --noconfirm --nocolor' "$CFG_TEST_CALLS"
  grep -qxF "pacman -U --needed --noconfirm -- $cache/cliamp-3.0.2-1-x86_64.pkg.tar.zst" "$CFG_TEST_CALLS"
  grep -qx $'cliamp\t3.0.2-1\tlocal' "$CFG_TEST_DIR/first/packages.tsv"
  [ ! -e "$CFG_TEST_HOME/.config/cliamp" ]
  [ ! -e "$CFG_TEST_HOME/.config/spotify-launcher.conf" ]
  grep -qxF 'extra_arguments = ["--enable-features=UseOzonePlatform", "--ozone-platform=wayland"]' "$spotify"
  ! compgen -G "$cache/.build.*" > /dev/null
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/rerun"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/music: unchanged'* ]]
  cfg_test_no_install
  ! grep -q '^makepkg ' "$CFG_TEST_CALLS"
  printf '\ndownload_attempts = 2\n' >> "$spotify"
  cp "$spotify" "$CFG_TEST_DIR/edited"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/local-edit"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/music: unchanged'* ]]
  cmp -s "$spotify" "$CFG_TEST_DIR/edited"
}

@test "installer configure builds cliamp as the target user and installs it inside the target" {
  cfg_test_target_context
  local root="$CFG_TEST_TARGET_ROOT" package="$CFG_TEST_HOME/.cache/mirroros/cliamp/cliamp-3.0.2-1-x86_64.pkg.tar.zst"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice
  [ "$status" -eq 0 ] || { cat "$root"/var/log/mirroros/configure/*/configure.log >&3; return 1; }
  grep -qF "arch-chroot $root runuser -u alice -- env -u BASH_ENV -u ENV bash --noprofile --norc -s -- build " "$CFG_TEST_CALLS"
  grep -qxF 'makepkg --force --noconfirm --nocolor' "$CFG_TEST_CALLS"
  grep -qxF "arch-chroot $root env SNAP_PAC_SKIP=y pacman -U --needed --noconfirm -- $package" "$CFG_TEST_CALLS"
  [ -f "$package" ]
  [ "$(< "$CFG_TEST_INSTALLED/cliamp")" = 3.0.2-1 ]
  cmp -s "$root/etc/spotify-launcher.conf" "$CFG_SOURCE_ROOT/capabilities/desktop/music/spotify-launcher.conf"
}

@test "a failed cliamp build does not install a local package" {
  export CFG_TEST_MAKEPKG_FAIL=1
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/failed"
  [ "$status" -eq 5 ]
  grep -q 'makepkg failed' "$CFG_TEST_DIR/failed/configure.log"
  [ ! -e "$CFG_TEST_INSTALLED/cliamp" ]
  ! grep -q '^pacman -U ' "$CFG_TEST_CALLS"
}
