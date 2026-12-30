#!/usr/bin/env bats
# desktop/lock through the configure entry point, in both contexts, with test doubles.
load ../../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(desktop/lock)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  LOCK_CODE="$CFG_TEST_DIR/code/capabilities/desktop/lock"
  cat > "$CFG_TEST_DIR/bin/makepkg" <<'EOF'
#!/usr/bin/bash
set -Eeuo pipefail
printf 'makepkg %s\n' "$*" >> "$CFG_TEST_CALLS"
[[ "$PWD" == "$CFG_TEST_HOME/.cache/mirroros/hyprlock/.build."* ]] || exit 97
[[ -f PKGBUILD && $(find . -maxdepth 1 -name '*.patch' | wc -l) -eq 6 ]] || exit 97
version="$(awk -F= '$1 == "pkgver" { v = $2 } $1 == "pkgrel" { r = $2 } END { print v "-" r }' PKGBUILD)"
package="$PKGDEST/hyprlock-mirroros-$version-x86_64.pkg.tar.zst"
case "$*" in
  --packagelist) printf '%s\n' "$package" ;;
  '--force --noconfirm --nocolor') printf 'fixture package\n' > "$package" ;;
  *) exit 97 ;;
esac
EOF
  lock_packaged_unit "$MIRROROS_CONFIGURE_ROOT"
}
teardown() { cfg_test_teardown; }

# The packaged unit is supplied by hypridle; the pacman double installs no files.
lock_packaged_unit() {
  mkdir -p "$1/usr/lib/systemd/user"
  printf '[Unit]\nDescription=packaged hypridle\n' > "$1/usr/lib/systemd/user/hypridle.service"
}

@test "running configure delivers lock configuration and enables hypridle for the user without starting it" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/lock: changed'* ]]
  [ ! -e "$CFG_TEST_INSTALLED/hyprlock" ]
  [ "$(< "$CFG_TEST_INSTALLED/hyprlock-mirroros")" = 0.9.7-2.5 ]
  [ -e "$CFG_TEST_INSTALLED/hypridle" ]
  cmp "$LOCK_CODE/hypridle.conf" "$CFG_TEST_HOME/.config/hypr/hypridle.conf"
  cmp "$LOCK_CODE/hyprlock.conf" "$CFG_TEST_HOME/.config/hypr/hyprlock.conf"
  cmp "$LOCK_CODE/systemd/10-mirroros.conf" "$MIRROROS_CONFIGURE_ROOT/etc/systemd/user/hypridle.service.d/10-mirroros.conf"
  cmp "$LOCK_CODE/lock-screen" "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/lock/lock-screen"
  [ "$(stat -c %a "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/lock/lock-screen")" = 755 ]
  cmp "$LOCK_CODE/fingerprint-prompt" "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/lock/fingerprint-prompt"
  [ "$(stat -c %a "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/lock/fingerprint-prompt")" = 755 ]
  cmp "$LOCK_CODE/idle-suspend-allowed" "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/lock/idle-suspend-allowed"
  [ "$(stat -c %a "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/lock/idle-suspend-allowed")" = 755 ]
  grep -q $'^hyprlock-mirroros\t0.9.7-2.5\tlocal$' "$CFG_TEST_DIR/first/packages.tsv"
  grep -q $'^hyprlock\thttps://github.com/hyprwm/hyprlock/archive/v0.9.7/hyprlock-0.9.7.tar.gz\tv0.9.7\t01145790570ffabd31e9b528c517bdccae76f36e72d733f00c2696d9c3bf2c88\t0.9.7-2.5$' "$CFG_TEST_DIR/first/sources.tsv"
  [ "$(readlink "$CFG_TEST_HOME/.config/systemd/user/graphical-session.target.wants/hypridle.service")" = \
    /usr/lib/systemd/user/hypridle.service ]
  run grep -qE '^(systemctl|sudo|qs|hyprctl|hyprlock|hypridle|loginctl) ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/lock: unchanged'* ]]
  cfg_test_no_install
  ! grep -qE '^(makepkg |pacman -U )' "$CFG_TEST_CALLS"
}

@test "the lock configuration keeps the approved policy and never depends on the shell to lock" {
  local idle="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/lock/hypridle.conf"
  local lock="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/lock/hyprlock.conf"
  grep -qxF '    lock_cmd = pidof hyprlock || /usr/share/mirroros/lock/lock-screen' "$idle"
  grep -qxF '    before_sleep_cmd = loginctl lock-session' "$idle"
  grep -qE '^    on_lock_cmd = touch "\$\{XDG_RUNTIME_DIR:\?\}/mirroros-shell-locked"; qs ipc .* call notifications lockChanged$' "$idle"
  grep -qE '^    on_unlock_cmd = hyprctl dispatch .*; rm -f "\$\{XDG_RUNTIME_DIR:\?\}/mirroros-shell-locked"; qs ipc .* call notifications lockChanged$' "$idle"
  # Resuming and unlocking turn the screen on; the listeners below do it on activity.
  grep -qxF "    after_sleep_cmd = hyprctl dispatch 'hl.dsp.dpms({action = \"on\"})'; hyprctl dispatch 'hl.dsp.force_idle(0)'" "$idle"
  # A fingerprint is not activity, so unlocking also restarts the idle count.
  grep -qF "on_unlock_cmd = hyprctl dispatch 'hl.dsp.dpms({action = \"on\"})'; hyprctl dispatch 'hl.dsp.force_idle(0)'; " "$idle"
  # The four steps, in full: lock, screen off, screen off while locked, and suspend with its condition and retry.
  [ "$(sed -n '/^listener {/,/^}/p' "$idle")" = "$(cat <<'EOF'
listener {
    timeout = 300
    on-timeout = loginctl lock-session
}
listener {
    timeout = 330
    on-timeout = hyprctl dispatch 'hl.dsp.dpms({action = "off"})'
    on-resume = hyprctl dispatch 'hl.dsp.dpms({action = "on"})'
}
listener {
    timeout = 30
    ignore_inhibit = true
    condition_cmd = test -e "${XDG_RUNTIME_DIR:?}/mirroros-shell-locked"
    on-timeout = hyprctl dispatch 'hl.dsp.dpms({action = "off"})'
    on-resume = hyprctl dispatch 'hl.dsp.dpms({action = "on"})'
}
listener {
    timeout = 900
    condition_cmd = /usr/share/mirroros/lock/idle-suspend-allowed
    condition_retry = 60
    on-timeout = systemctl suspend
}
EOF
)" ]
  # Only the screen off of a locked session ignores inhibitors, so Stay Awake prevents the other steps.
  [ "$(grep -vE '^[[:space:]]*#' "$idle" | grep -c 'ignore_')" -eq 1 ]
  run grep -qi 'brightness' <<< "$(grep -viE '^[[:space:]]*#' "$idle")"
  [ "$status" -eq 1 ]
  run grep -q 'qs ' <<< "$(grep -E '^[[:space:]]*lock_cmd' "$idle")"
  [ "$status" -eq 1 ]
  run grep -qiE 'screenshot|path *= *screenshot|notification' <<< "$(grep -viE '^[[:space:]]*#' "$lock")"
  [ "$status" -eq 1 ]
}

@test "the lock shows the field and fingerprint line with theme colors after literal fallbacks" {
  local lock="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/lock/hyprlock.conf"
  local theme="$BATS_TEST_DIRNAME/../../../../capabilities/visual/theme/default/hyprlock.conf"
  local source_lines=$'source = ~/.local/state/mirroros/current/theme/hyprlock.conf\nsource = ~/.cache/mirroros/lock/geometry.conf'
  # ADR 0031 amends ADR 0021 for one fingerprint label; no clock or layout labels.
  [ "$(grep -c '^label {' "$lock")" -eq 1 ]
  grep -qxF '    text = cmd[update:0] /usr/share/mirroros/lock/fingerprint-prompt "$FPRINTPROMPT" "$fprint_glyph_size"' "$lock"
  grep -qxF '    font_size = $fprint_font_size' "$lock"
  grep -qxF '    position = 0, $fprint_offset' "$lock"
  grep -qxF '    color = $foreground' "$lock"
  grep -qxF 'auth {' "$lock"
  grep -qxF '    fingerprint:enabled = true' "$lock"
  grep -qxF '    fingerprint:ready_message = Use your fingerprint or password' "$lock"
  grep -qxF '    fingerprint:present_message = Reading fingerprint…' "$lock"
  grep -qxF '    placeholder_text = <span alpha="60%">Enter Password</span>' "$lock"
  [ "$(grep -c '^input-field {' "$lock")" -eq 1 ]
  grep -qxF '    path = ~/.local/state/mirroros/current/background' "$lock"
  grep -qxF '    color = $background' "$lock"
  grep -qxF '    fail_timeout = 5000' "$lock"
  # Patch 0006 unlocks with the screen off only while animations are disabled.
  [ "$(sed -n '/^animations {/,/^}/p' "$lock")" = $'animations {\n    enabled = false\n}' ]
  grep -qxF '    fail_text = <i>$PAMFAIL$FPRINTFAIL</i>' "$lock"
  # DEC-012: the field geometry comes from lock-screen's file, with the DEC-009 values as fallbacks.
  grep -qxF '    size = $field_size' "$lock"
  grep -qxF '    outline_thickness = $field_border' "$lock"
  grep -qxF '$field_size = 31.5%, 8.4%' "$lock"
  grep -qxF '$field_border = 5' "$lock"
  grep -qxF '$fprint_font_size = 22' "$lock"
  grep -qxF '$fprint_glyph_size = 29491' "$lock"
  grep -qxF '$fprint_offset = -100' "$lock"
  # The theme, then the geometry, are sourced after every fallback variable and before every section.
  [ "$(grep '^source' "$lock")" = "$source_lines" ]
  local source_at last_variable first_section
  source_at="$(grep -n '^source' "$lock" | head -1 | cut -d: -f1)"
  last_variable="$(grep -n '^\$' "$lock" | tail -1 | cut -d: -f1)"
  first_section="$(grep -n '{$' "$lock" | head -1 | cut -d: -f1)"
  [ "$last_variable" -lt "$source_at" ] && [ "$((source_at + 1))" -lt "$first_section" ]
  [ "$(sed -n "$((source_at + 1))p" "$lock")" = 'source = ~/.cache/mirroros/lock/geometry.conf' ]
  # The theme file only defines variables, exactly the color fallbacks of the lock.
  [ -z "$(grep -vE '^(#.*|\$[a-z_]+ = rgba?\([0-9., ]+\))$' "$theme")" ]
  [ "$(grep -o '^\$[a-z_]*' "$theme" | sort)" = "$(grep -o '^\$[a-z_]*' "$lock" | grep -vxE '\$(font|field_size|field_border|fprint_font_size|fprint_glyph_size|fprint_offset)' | sort)" ]
}

@test "lock owns its local package and build dependencies after system fingerprint" {
  local root="$BATS_TEST_DIRNAME/../../../.." patch
  local recipe="$root/capabilities/desktop/lock/hyprlock/PKGBUILD"
  [ "$(< "$LOCK_CODE/packages")" = $'hypridle extra\ncmake extra\nhyprwayland-scanner extra\npatchutils extra\npango extra' ]
  grep -qxF 'cfg_local_package_replace hyprlock hyprlock-mirroros "$STEP_DIR/hyprlock/PKGBUILD" \' "$LOCK_CODE/apply"
  grep -qxF '  "$STEP_DIR/build-hyprlock" /etc/pam.d/hyprlock' "$LOCK_CODE/apply"
  grep -qxF 'cfg_require cfg_local_package_present hyprlock-mirroros "$STEP_DIR/hyprlock/PKGBUILD"' "$LOCK_CODE/apply"
  grep -qxF 'cfg_system_file "$STEP_DIR/fingerprint-prompt" /usr/share/mirroros/lock/fingerprint-prompt 0755' "$LOCK_CODE/apply"
  grep -qxF 'cfg_require cfg_system_file_present /usr/share/mirroros/lock/fingerprint-prompt' "$LOCK_CODE/apply"
  grep -qxF 'backup=(etc/pam.d/hyprlock)' "$recipe"
  for patch in 0001-pam-defer-start-until-input.patch 0002-fprint-release-on-match.patch \
    0003-fprint-retry-claim-when-in-use.patch 0004-fprint-clear-prompt-when-disabled.patch \
    0005-fprint-ignore-unowned-verification-signals.patch \
    0006-unlock-without-frame-when-animations-disabled.patch; do
    [ -f "${recipe%/*}/$patch" ]
    awk '/^source=/{inside=1} inside {print} inside && /\)$/ {exit}' "$recipe" | grep -qF "'$patch'"
  done
  local fingerprint_at lock_at
  fingerprint_at="$(grep -n '^  system/fingerprint$' "$root/capabilities/configure-steps" | cut -d: -f1)"
  lock_at="$(grep -n '^  desktop/lock$' "$root/capabilities/configure-steps" | cut -d: -f1)"
  [ "$fingerprint_at" -lt "$lock_at" ]
}

@test "the Hyprgraphics compatibility backport is pinned and leaves the Nix lockfile untouched" {
  local recipe="$LOCK_CODE/hyprlock/PKGBUILD"
  grep -Fq 'https://github.com/hyprwm/hyprlock/commit/1c8367b01bb416146f863a5841c8d35229968581.patch' "$recipe"
  grep -Fq 'b022346a92833e914991fed659651ba8b4314bbbad0440de3ea27caa7a3fbefd' "$recipe"
  grep -Fq 'filterdiff -x '\''*/flake.lock'\'' "$srcdir/1c8367b0.patch" | patch --fuzz=0 -Np1' "$recipe"
}

@test "configure replaces the previously shipped lock and preserves personal or linked lock files" {
  mkdir -p "$CFG_TEST_HOME/.config/hypr"
  cp "$BATS_TEST_DIRNAME/hyprlock-legacy.conf" "$CFG_TEST_HOME/.config/hypr/hyprlock.conf"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  cmp "$LOCK_CODE/hyprlock.conf" "$CFG_TEST_HOME/.config/hypr/hyprlock.conf"
  printf 'general {\n}\n' > "$CFG_TEST_HOME/.config/hypr/hyprlock.conf"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/owned"
  [ "$status" -eq 0 ]
  grep -qF 'user-owned: .config/hypr/hyprlock.conf' "$CFG_TEST_DIR/owned/configure.log"
  [ "$(< "$CFG_TEST_HOME/.config/hypr/hyprlock.conf")" = $'general {\n}' ]
  rm "$CFG_TEST_HOME/.config/hypr/hyprlock.conf"
  cp "$BATS_TEST_DIRNAME/hyprlock-legacy.conf" "$CFG_TEST_DIR/personal-lock"
  ln -s "$CFG_TEST_DIR/personal-lock" "$CFG_TEST_HOME/.config/hypr/hyprlock.conf"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  [ -L "$CFG_TEST_HOME/.config/hypr/hyprlock.conf" ]
  cmp "$BATS_TEST_DIRNAME/hyprlock-legacy.conf" "$CFG_TEST_DIR/personal-lock"
}

@test "the drop-in only adds the session slice, OOM score, ignorable marker cleanup and a shell reread before the packaged command" {
  local dropin="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/lock/systemd/10-mirroros.conf"
  [ "$(grep -vE '^(#|$)' "$dropin")" = $'[Service]\nSlice=session.slice\nOOMScoreAdjust=100\nExecStartPre=-/usr/bin/rm -f %t/mirroros-shell-locked\nExecStartPre=-/usr/bin/qs ipc -p /usr/share/mirroros/shell call notifications lockChanged' ]
  command -v systemd-analyze > /dev/null || skip 'systemd-analyze is not installed'
  mkdir -p "$CFG_TEST_DIR/units/hypridle.service.d"
  printf '[Unit]\nPartOf=graphical-session.target\nAfter=graphical-session.target\n[Service]\nExecStart=/usr/bin/true\n' \
    > "$CFG_TEST_DIR/units/hypridle.service"
  sed 's#/usr/bin/qs #/usr/bin/true #' "$dropin" > "$CFG_TEST_DIR/units/hypridle.service.d/10-mirroros.conf"
  run systemd-analyze verify --user --man=no "$CFG_TEST_DIR/units/hypridle.service"
  [ "$status" -eq 0 ]
  [[ "$output" != *hypridle* ]]
}

@test "a missing packaged unit or a locally edited drop-in fails the step and user-owned files survive" {
  mkdir -p "$CFG_TEST_HOME/.config/hypr"
  printf 'general {\n}\n' > "$CFG_TEST_HOME/.config/hypr/hypridle.conf"
  rm "$MIRROROS_CONFIGURE_ROOT/usr/lib/systemd/user/hypridle.service"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/missing"
  [ "$status" -eq 4 ]
  grep -qF 'Postcondition failed: cfg_system_file_present /usr/lib/systemd/user/hypridle.service' "$CFG_TEST_DIR/missing/configure.log"
  lock_packaged_unit "$MIRROROS_CONFIGURE_ROOT"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/owned"
  [ "$status" -eq 0 ]
  grep -qF 'user-owned: .config/hypr/hypridle.conf' "$CFG_TEST_DIR/owned/configure.log"
  [ "$(< "$CFG_TEST_HOME/.config/hypr/hypridle.conf")" = $'general {\n}' ]
  printf '# managed by MirrorOS configure\n[Service]\n' > "$MIRROROS_CONFIGURE_ROOT/etc/systemd/user/hypridle.service.d/10-mirroros.conf"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ]
  [ "$(< "$MIRROROS_CONFIGURE_ROOT/etc/systemd/user/hypridle.service.d/10-mirroros.conf")" = $'# managed by MirrorOS configure\n[Service]' ]
}

@test "target configure enables hypridle as the user through the chroot without services" {
  cfg_test_target_context
  lock_packaged_unit "$CFG_TEST_TARGET_ROOT"
  run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  [ "$status" -eq 0 ]
  [ "$(readlink "$CFG_TEST_HOME/.config/systemd/user/graphical-session.target.wants/hypridle.service")" = \
    /usr/lib/systemd/user/hypridle.service ]
  cmp "$LOCK_CODE/hypridle.conf" "$CFG_TEST_HOME/.config/hypr/hypridle.conf"
  [ -f "$CFG_TEST_TARGET_ROOT/etc/systemd/user/hypridle.service.d/10-mirroros.conf" ]
  run grep -qE '^(systemctl |arch-chroot [^ ]+ systemctl )' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/lock: unchanged'* ]]
}

@test "an installation uses the embedded locker, and a damaged one stops before changing packages" {
  cfg_test_target_context
  local root="$CFG_TEST_TARGET_ROOT" file=hyprlock-mirroros-0.9.7-2.5-x86_64.pkg.tar.zst
  cfg_test_embed_prebuilt hyprlock-mirroros 0.9.7-2.5 desktop/lock/hyprlock hyprutils=1.0-1
  : > "$CFG_TEST_INSTALLED/hyprutils"
  cp "$CFG_TEST_DIR/code/packages/$file" "$CFG_TEST_DIR/intact"
  printf 'altered\n' >> "$CFG_TEST_DIR/code/packages/$file"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice --output "$CFG_TEST_DIR/damaged"
  [ "$status" -eq 6 ]
  run grep -Eq '^makepkg |pacman (-U|-Rdd) ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  cp "$CFG_TEST_DIR/intact" "$CFG_TEST_DIR/code/packages/$file"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/first/configure.log" >&3; return 1; }
  grep -qF "pacman -U --needed --noconfirm -- /var/tmp/mirroros-packages/$file" "$CFG_TEST_CALLS"
  run grep -q '^makepkg ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  [ -z "$(find "$root/var/tmp/mirroros-packages" -type f)" ]
}
