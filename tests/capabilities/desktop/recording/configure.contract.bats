#!/usr/bin/env bats
# desktop/recording through configure with disposable roots and package/build doubles.
bats_require_minimum_version 1.5.0
load ../../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(desktop/recording)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  export CFG_TEST_REEL_ROOT="$MIRROROS_CONFIGURE_ROOT"
  export CFG_TEST_REEL_COMMIT=11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947
  local header="$CFG_TEST_REEL_ROOT/usr/include/hyprland/src/version.h"
  mkdir -p "${header%/*}"
  printf '#define GIT_COMMIT_HASH    "%s"\n' "$CFG_TEST_REEL_COMMIT" > "$header"
  mv "$CFG_TEST_DIR/bin/pacman" "$CFG_TEST_DIR/bin/pacman-base"
  cat > "$CFG_TEST_DIR/bin/pacman" <<'EOF'
#!/usr/bin/bash
set -Eeuo pipefail
[[ "$1" == -U && "${!#}" == */reel-*.pkg.tar.zst ]] || exec "${0%/*}/pacman-base" "$@"
printf 'pacman %s\n' "$*" >> "$CFG_TEST_CALLS"
root="$CFG_TEST_REEL_ROOT"
installed=$(cat "$CFG_TEST_INSTALLED/reel" 2> /dev/null || true)
# Like pacman, reject plugin files still owned by a reel release that this transaction does not replace.
if [[ "$installed" == 0.7.0-3 && "$*" == */reel-hyprland-plugin-* && "$*" != */reel-0.7.0-5-* ]]; then
  printf 'error: failed to commit transaction (conflicting files)\n' >&2
  exit 1
fi
mkdir -p "$root/usr/bin" "$root/usr/lib/reel"
for package in "$@"; do
  file=${package##*/}
  case "$file" in
    reel-hyprland-plugin-*.pkg.tar.zst)
      version=${file#reel-hyprland-plugin-}
      printf '%s\n' "${version%-x86_64.pkg.tar.zst}" > "$CFG_TEST_INSTALLED/reel-hyprland-plugin"
      printf 'plugin\n' > "$root/usr/lib/reel/reel-capture-exclude.so"
      printf '%s\n' "$CFG_TEST_REEL_COMMIT" > "$root/usr/lib/reel/reel-capture-exclude.so.hash" ;;
    reel-*.pkg.tar.zst)
      version=${file#reel-}
      printf '%s\n' "${version%-x86_64.pkg.tar.zst}" > "$CFG_TEST_INSTALLED/reel"
      install -m755 /dev/null "$root/usr/bin/reel"
      install -m755 /dev/null "$root/usr/lib/reel/reel-editor" ;;
  esac
done
EOF
  cat > "$CFG_TEST_DIR/bin/makepkg" <<'EOF'
#!/usr/bin/bash
set -Eeuo pipefail
printf 'makepkg %s\n' "$*" >> "$CFG_TEST_CALLS"
source ./PKGBUILD
[[ "$pkgname" == reel || "$pkgname" == reel-hyprland-plugin ]]
printf 'build %s\n' "$pkgname" >> "$CFG_TEST_CALLS"
[[ "$PWD" == "$CFG_TEST_HOME/.cache/mirroros/$pkgname"/.build.* ]]
[[ "$PKGDEST" == "$CFG_TEST_HOME/.cache/mirroros/$pkgname" && "$SRCDEST" == "$PWD/sources" && "$BUILDDIR" == "$PWD/build" ]]
if [[ "$pkgname" == reel ]]; then [[ ${#_patches[@]} -ge 6 ]]; else _patches=(); compgen -G '*.patch' > /dev/null && exit 98; fi
for index in "${!_patches[@]}"; do
  printf '%s  %s\n' "${sha256sums[index + 1]}" "${_patches[index]}" | sha256sum --status --check
done
package="$PKGDEST/$pkgname-$pkgver-$pkgrel-x86_64.pkg.tar.zst"
case "$*" in
  --packagelist) printf '%s\n' "$package" ;;
  '--force --noconfirm --nocolor') printf 'fixture package\n' > "$package" ;;
  *) exit 97 ;;
esac
EOF
  chmod 0755 "$CFG_TEST_DIR/bin/pacman" "$CFG_TEST_DIR/bin/makepkg"
}

teardown() { cfg_test_teardown; }

reel_package() { printf '%s/.cache/mirroros/reel/reel-0.7.0-5-x86_64.pkg.tar.zst' "$CFG_TEST_HOME"; }
plugin_package() { printf '%s/.cache/mirroros/reel-hyprland-plugin/reel-hyprland-plugin-0.7.0-1-x86_64.pkg.tar.zst' "$CFG_TEST_HOME"; }

@test "running configure builds both packages as the user, verifies the bridge, and reruns unchanged" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/first/configure.log" >&3; return 1; }
  [[ "$output" == *'desktop/recording: changed'* ]]
  grep -qxF 'runuser -u alice' "$CFG_TEST_CALLS"
  grep -qxF 'makepkg --force --noconfirm --nocolor' "$CFG_TEST_CALLS"
  grep -qxF "pacman -U --needed --noconfirm -- $(reel_package) $(plugin_package)" "$CFG_TEST_CALLS"
  grep -qx $'reel\t0.7.0-5\tlocal' "$CFG_TEST_DIR/first/packages.tsv"
  grep -qx $'reel-hyprland-plugin\t0.7.0-1\tlocal' "$CFG_TEST_DIR/first/packages.tsv"
  grep -q $'^reel\thttps' "$CFG_TEST_DIR/first/sources.tsv"
  grep -q $'^reel-hyprland-plugin\thttps' "$CFG_TEST_DIR/first/sources.tsv"
  [ -L "$CFG_TEST_HOME/.local/state/omarchy/current/theme" ]
  [ ! -e "$CFG_TEST_HOME/.config/reel" ]
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/rerun"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/recording: unchanged'* ]]
  cfg_test_no_install
  run ! grep -Eq '^(pacman -U |makepkg )' "$CFG_TEST_CALLS"
  rm "$CFG_TEST_HOME/.local/state/omarchy/current/theme"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/conflict"
  [ "$status" -ne 0 ]
  grep -q 'not the MirrorOS theme bridge' "$CFG_TEST_DIR/conflict/configure.log"
}

@test "target configure builds inside the target as the selected user and installs there" {
  cfg_test_target_context
  local root="$CFG_TEST_TARGET_ROOT"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice
  [ "$status" -eq 0 ] || { cat "$root"/var/log/mirroros/configure/*/configure.log >&3; return 1; }
  grep -qF "arch-chroot $root runuser -u alice -- env -u BASH_ENV -u ENV bash --noprofile --norc -s -- build " "$CFG_TEST_CALLS"
  grep -qxF "arch-chroot $root env SNAP_PAC_SKIP=y pacman -U --needed --noconfirm -- $(reel_package) $(plugin_package)" "$CFG_TEST_CALLS"
  [ -x "$root/usr/bin/reel" ]
  [ -s "$root/usr/lib/reel/reel-capture-exclude.so" ]
  [ -L "$root/home/alice/.local/state/omarchy/current/theme" ]
}

# Embed both packages as the ISO build does. The first argument is the Hyprland version they were compiled with.
embed_prebuilt() {
  local packages="$CFG_TEST_DIR/code/packages" recording="$CFG_TEST_DIR/code/capabilities/desktop/recording"
  local entry name version requires file sum digest
  mkdir -p "$packages"
  for entry in 'reel 0.7.0-5 qt6-base=1.0-1,qt6-declarative=1.0-1' "reel-hyprland-plugin 0.7.0-1 hyprland=${1:-1.0-1}"; do
    read -r name version requires <<< "$entry"
    file="$name-$version-x86_64.pkg.tar.zst"
    printf 'prebuilt %s\n' "$name" > "$packages/$file"
    sum=$(sha256sum < "$packages/$file")
    digest=$(source "$CFG_SOURCE_ROOT/capabilities/lib/packages.sh"; cfg_recipe_digest "$recording/$name/PKGBUILD")
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$version" "$file" "${sum%% *}" "$digest" "$requires"
  done > "$packages/prebuilt.tsv"
}

prebuilt_configure() { run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice --output "$CFG_TEST_DIR/out"; }

@test "an installation uses the packages embedded in the ISO without compiling" {
  cfg_test_target_context
  embed_prebuilt
  prebuilt_configure
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/out/configure.log" >&3; return 1; }
  run ! grep -q '^makepkg ' "$CFG_TEST_CALLS"
  grep -qxF "arch-chroot $CFG_TEST_TARGET_ROOT env SNAP_PAC_SKIP=y pacman -U --needed --noconfirm -- /var/tmp/mirroros-packages/reel-0.7.0-5-x86_64.pkg.tar.zst /var/tmp/mirroros-packages/reel-hyprland-plugin-0.7.0-1-x86_64.pkg.tar.zst" "$CFG_TEST_CALLS"
  [ -z "$(find "$CFG_TEST_TARGET_ROOT/var/tmp/mirroros-packages" -type f)" ]
  grep -qx $'reel\t0.7.0-5\tlocal' "$CFG_TEST_DIR/out/packages.tsv"
}

@test "a newer Hyprland compiles only the plugin and keeps the embedded editor" {
  cfg_test_target_context
  embed_prebuilt 0.9-1
  prebuilt_configure
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/out/configure.log" >&3; return 1; }
  grep -qxF 'build reel-hyprland-plugin' "$CFG_TEST_CALLS"
  run ! grep -qxF 'build reel' "$CFG_TEST_CALLS"
  grep -qF 'prebuilt reel-hyprland-plugin needs hyprland 0.9-1, found hyprland 1.0-1; building it' "$CFG_TEST_DIR/out/configure.log"
}

@test "an embedded package from another recipe is compiled again" {
  cfg_test_target_context
  embed_prebuilt
  printf '\n# changed\n' >> "$CFG_TEST_DIR/code/capabilities/desktop/recording/reel/PKGBUILD"
  prebuilt_configure
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/out/configure.log" >&3; return 1; }
  grep -qxF 'build reel' "$CFG_TEST_CALLS"
  run ! grep -qxF 'build reel-hyprland-plugin' "$CFG_TEST_CALLS"
}

@test "a damaged embedded package stops configure instead of compiling" {
  cfg_test_target_context
  embed_prebuilt
  printf 'altered\n' >> "$CFG_TEST_DIR/code/packages/reel-0.7.0-5-x86_64.pkg.tar.zst"
  prebuilt_configure
  [ "$status" -eq 6 ]
  grep -qF 'does not match its recorded SHA-256' "$CFG_TEST_DIR/out/configure.log"
  run ! grep -Eq '^makepkg |pacman -U ' "$CFG_TEST_CALLS"
}

@test "a rerun on the installed system ignores embedded packages" {
  embed_prebuilt
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/out"
  [ "$status" -eq 0 ]
  grep -qxF 'build reel' "$CFG_TEST_CALLS"
}

@test "a stale Hyprland hash rebuilds and reinstalls only the plugin" {
  local plugin="$CFG_TEST_REEL_ROOT/usr/lib/reel/reel-capture-exclude.so"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  printf '%040d\n' 0 > "$plugin.hash"
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/rebuild"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/rebuild/configure.log" >&3; return 1; }
  [[ "$output" == *'desktop/recording: changed'* ]]
  grep -qxF 'build reel-hyprland-plugin' "$CFG_TEST_CALLS"
  run ! grep -qxF 'build reel' "$CFG_TEST_CALLS"
  grep -qxF "pacman -U --noconfirm -- $(plugin_package)" "$CFG_TEST_CALLS"
  [ "$(< "$plugin.hash")" = "$CFG_TEST_REEL_COMMIT" ]
}

@test "the plugin files move from the combined reel 0.7.0-3 package in one transaction" {
  local root="$CFG_TEST_REEL_ROOT"
  mkdir -p "$root/usr/bin" "$root/usr/lib/reel"
  install -m755 /dev/null "$root/usr/bin/reel"
  install -m755 /dev/null "$root/usr/lib/reel/reel-editor"
  printf 'plugin\n' > "$root/usr/lib/reel/reel-capture-exclude.so"
  printf '%s\n' "$CFG_TEST_REEL_COMMIT" > "$root/usr/lib/reel/reel-capture-exclude.so.hash"
  printf '0.7.0-3\n' > "$CFG_TEST_INSTALLED/reel"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/transition"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/transition/configure.log" >&3; return 1; }
  [ "$(grep -c '^pacman -U ' "$CFG_TEST_CALLS")" -eq 1 ]
  [ "$(< "$CFG_TEST_INSTALLED/reel")" = 0.7.0-5 ]
  [ "$(< "$CFG_TEST_INSTALLED/reel-hyprland-plugin")" = 0.7.0-1 ]
}

@test "maintenance rebuilds a stale plugin only when its plan approves that recipe" {
  local plugin="$CFG_TEST_REEL_ROOT/usr/lib/reel/reel-capture-exclude.so" sum
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  printf '%040d\n' 0 > "$plugin.hash"
  : > "$CFG_TEST_CALLS"
  run env MIRROROS_MAINTENANCE_RECIPES='' "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/unapproved"
  [ "$status" -ne 0 ]
  grep -q 'reel-hyprland-plugin needs a build outside the approved maintenance plan' "$CFG_TEST_DIR/unapproved/configure.log"
  run ! grep -Eq '^(pacman -U |makepkg )' "$CFG_TEST_CALLS"
  run env MIRROROS_MAINTENANCE_RECIPES=reel-hyprland-plugin "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/approved"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/approved/configure.log" >&3; return 1; }
  run ! grep -qxF 'build reel' "$CFG_TEST_CALLS"
  grep -qxF "pacman -U --noconfirm -- $(plugin_package)" "$CFG_TEST_CALLS"
  sum=$(sha256sum < "$CFG_SOURCE_ROOT/capabilities/desktop/recording/reel-hyprland-plugin/PKGBUILD")
  grep -qxF "reel-hyprland-plugin"$'\t'"0.7.0-1"$'\t'"${sum%% *}" "$CFG_TEST_DIR/approved/local-rebuilds.tsv"
}

@test "Reel settings and state writes leave the theme bridge valid" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  mkdir -p "$CFG_TEST_HOME/.config/reel" "$CFG_TEST_HOME/.local/state/reel"
  printf '{"notifications":true}\n' > "$CFG_TEST_HOME/.config/reel/reel.json"
  printf '[]\n' > "$CFG_TEST_HOME/.local/state/reel/pending-quarantine.json"
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/rerun"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/recording: unchanged'* ]]
  run env HOME="$CFG_TEST_HOME" bash \
    "$CFG_SOURCE_ROOT/capabilities/visual/theme/omarchy-bridge" check --default
  [ "$status" -eq 0 ]
  [ "$(< "$CFG_TEST_HOME/.config/reel/reel.json")" = '{"notifications":true}' ]
  [ "$(< "$CFG_TEST_HOME/.local/state/reel/pending-quarantine.json")" = '[]' ]
}
