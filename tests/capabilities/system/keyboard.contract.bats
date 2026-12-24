#!/usr/bin/env bats
# system/keyboard through the configure entry point and static contracts of its recipe, map and session files.
load ../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(system/keyboard)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  # Configure never manages system or user units directly in this step; any systemctl use is unexpected.
  printf '#!/usr/bin/bash\nprintf "systemctl %%s\\n" "$*" >> "$CFG_TEST_CALLS"\nexit 97\n' > "$CFG_TEST_DIR/bin/systemctl"
  chmod 0755 "$CFG_TEST_DIR/bin/systemctl"
  KB_STEP=$CFG_SOURCE_ROOT/capabilities/system/keyboard
  KB_RECIPE=$KB_STEP/kanata/PKGBUILD
}
teardown() { cfg_test_teardown; }
refute() { if "$@"; then return 1; fi; }

# The inline heredoc of the recipe delimited by <<'NAME' and NAME.
kb_block() {
  awk -v name="$1" '$0 == name { inside = 0 } inside { print } index($0, "<<'\''" name "'\''") { inside = 1 }' "$KB_RECIPE"
}

# Content without comment lines, so explanations of what is absent do not count as presence.
kb_code() { grep -vE '^[[:space:]]*(#|;|//)' "$@"; }

kb_assert_delivery() {
  local root="$1"
  cmp "$KB_STEP/ferris.kbd" "$root/usr/share/mirroros/keyboard/ferris.kbd"
  cmp "$KB_STEP/keyboard-mode" "$root/usr/share/mirroros/keyboard/keyboard-mode"
  cmp "$KB_STEP/mirroros-keyboard-mode.service" "$root/etc/systemd/user/mirroros-keyboard-mode.service"
  [ "$(stat -c %a "$root/usr/share/mirroros/keyboard/ferris.kbd")" = 644 ]
  [ "$(stat -c %a "$root/usr/share/mirroros/keyboard/keyboard-mode")" = 755 ]
  [ "$(readlink "$CFG_TEST_HOME/.config/systemd/user/graphical-session.target.wants/mirroros-keyboard-mode.service")" = \
    /etc/systemd/user/mirroros-keyboard-mode.service ]
  # Nothing is started, enabled at system level, or granted to the user.
  refute grep -qE '^(systemctl|usermod|gpasswd|modprobe|udevadm|keyboard-mode)' "$CFG_TEST_CALLS"
}

@test "running configure installs mirroros-kanata from the recipe, delivers the session files and reruns unchanged" {
  local cache="$CFG_TEST_HOME/.cache/mirroros/kanata"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/first/configure.log" >&3; return 1; }
  [[ "$output" == *'system/keyboard: changed'* ]]
  for package in base-devel rust glibc libgcc polkit systemd; do [ -e "$CFG_TEST_INSTALLED/$package" ]; done
  [ "$(grep -c '^makepkg --force --noconfirm --nocolor$' "$CFG_TEST_CALLS")" -eq 1 ]
  grep -qxF "pacman -U --needed --noconfirm -- $cache/mirroros-kanata-1.12.0-1-x86_64.pkg.tar.zst" "$CFG_TEST_CALLS"
  [ "$(< "$CFG_TEST_INSTALLED/mirroros-kanata")" = 1.12.0-1 ]
  refute compgen -G "$cache/.build.*" > /dev/null
  grep -q $'^mirroros-kanata\t1.12.0-1\tlocal$' "$CFG_TEST_DIR/first/packages.tsv"
  grep -q $'^kanata\thttps://github.com/jtroo/kanata/archive/refs/tags/v1.12.0.tar.gz\tv1.12.0\t02242ef761ef43b860eac30067ce86904be7d466\t1.12.0-1$' \
    "$CFG_TEST_DIR/first/sources.tsv"
  kb_assert_delivery "$MIRROROS_CONFIGURE_ROOT"
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/rerun"
  [ "$status" -eq 0 ]
  [[ "$output" == *'system/keyboard: unchanged'* ]]
  refute grep -qE '^(makepkg|pacman -U) ' "$CFG_TEST_CALLS"
  cfg_test_no_install
}

@test "target configure installs mirroros-kanata inside the target" {
  cfg_test_target_context
  local root="$CFG_TEST_TARGET_ROOT"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice
  [ "$status" -eq 0 ] || { cat "$root"/var/log/mirroros/configure/*/configure.log >&3; return 1; }
  grep -qF "arch-chroot $root env SNAP_PAC_SKIP=y pacman -U --needed --noconfirm -- $CFG_TEST_HOME/.cache/mirroros/kanata/mirroros-kanata-1.12.0-1-x86_64.pkg.tar.zst" "$CFG_TEST_CALLS"
  kb_assert_delivery "$root"
}

@test "an installation uses the embedded package, and compiles it when the scriptlet or a required version differs" {
  cfg_test_target_context
  local root="$CFG_TEST_TARGET_ROOT" file=mirroros-kanata-1.12.0-1-x86_64.pkg.tar.zst
  cfg_test_embed_prebuilt mirroros-kanata 1.12.0-1 system/keyboard/kanata glibc=1.0-1
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/first/configure.log" >&3; return 1; }
  refute grep -q '^makepkg ' "$CFG_TEST_CALLS"
  grep -qxF "arch-chroot $root env SNAP_PAC_SKIP=y pacman -U --needed --noconfirm -- /var/tmp/mirroros-packages/$file" "$CFG_TEST_CALLS"
  [ -z "$(find "$root/var/tmp/mirroros-packages" -type f)" ]
  kb_assert_delivery "$root"
  rm "$CFG_TEST_INSTALLED/mirroros-kanata"
  printf '2.0-1\n' > "$CFG_TEST_INSTALLED/glibc"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice --output "$CFG_TEST_DIR/version"
  [ "$status" -eq 0 ]
  grep -qF 'prebuilt mirroros-kanata needs glibc 1.0-1, found glibc 2.0-1; building it' "$CFG_TEST_DIR/version/configure.log"
  rm "$CFG_TEST_INSTALLED/mirroros-kanata"
  printf '# changed\n' >> "$CFG_TEST_DIR/code/capabilities/system/keyboard/kanata/mirroros-kanata.install"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice --output "$CFG_TEST_DIR/recipe"
  [ "$status" -eq 0 ]
  grep -qF 'prebuilt mirroros-kanata does not match this recipe; building it' "$CFG_TEST_DIR/recipe/configure.log"
  [ "$(grep -c '^makepkg --force' "$CFG_TEST_CALLS")" -eq 2 ]
}

@test "a locally edited Ferris map stops the step with exit 4 and is never overwritten" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  printf ';; local change\n' >> "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/keyboard/ferris.kbd"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/conflict"
  [ "$status" -eq 4 ]
  grep -q ';; local change' "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/keyboard/ferris.kbd"
}

@test "apply uses only shared helpers and adds no group, uaccess or TCP access" {
  local apply="$KB_STEP/apply"
  run bash -c 'grep -v "^#" "$1" | grep -E "\b(pacman|systemctl|install|runuser|usermod|gpasswd|modprobe|udevadm|cfg_exec|cfg_run)\b"' bash "$apply"
  [ "$status" -eq 1 ]
  grep -q '^cfg_local_package_ensure mirroros-kanata "$STEP_DIR/kanata/PKGBUILD" "$STEP_DIR/build-kanata"$' "$apply"
  grep -q 'cfg_user_unit_enable mirroros-keyboard-mode.service "$unit" graphical-session.target' "$apply"
  refute grep -qiE 'uaccess|GROUP="input"|--port|pkexec|danger-enable-cmd' <(kb_code "$apply" "$KB_STEP/keyboard-mode" \
    "$KB_STEP/build-kanata" "$KB_STEP/ferris.kbd" "$KB_STEP/mirroros-keyboard-mode.service" "$KB_RECIPE")
}

@test "the recipe builds the pinned tag with the locked graph and default features" {
  grep -qx 'pkgname=mirroros-kanata' "$KB_RECIPE"
  grep -qx 'pkgver=1.12.0' "$KB_RECIPE"
  grep -q '02242ef761ef43b860eac30067ce86904be7d466' "$KB_RECIPE"
  grep -qxF "sha256sums=('7081073d1d22fe4e404cf8e7d1dfa3f72562fb2d96538367c07f64877dcbf87a')" "$KB_RECIPE"
  grep -qx '  cargo build --locked --release --bin kanata' "$KB_RECIPE"
  grep -q 'cargo fetch --locked' "$KB_RECIPE"
  refute grep -qE -- '--features|--all-features|--no-default-features|\bcmd\b' <(kb_code "$KB_RECIPE")
  grep -qx "license=('LGPL-3.0-only')" "$KB_RECIPE"
  grep -qx 'install=mirroros-kanata.install' "$KB_RECIPE"
  for path in /usr/bin/kanata /usr/lib/sysusers.d/mirroros-kanata.conf /usr/lib/udev/rules.d/60-mirroros-kanata.rules \
    /usr/lib/modules-load.d/mirroros-kanata.conf /usr/lib/systemd/system/mirroros-kanata@.service \
    /usr/share/polkit-1/rules.d/50-mirroros-kanata.rules; do
    grep -qF "\"\${pkgdir}$path\"" "$KB_RECIPE"
  done
}

@test "the template unit is session-bound, never enabled and hardened to the two devices" {
  local unit
  unit="$(kb_block UNIT)"
  for line in 'BindsTo=session-%i.scope' 'After=session-%i.scope' 'User=mirroros-kanata' 'Group=mirroros-kanata' \
    'ExecStart=/usr/bin/kanata --cfg /usr/share/mirroros/keyboard/ferris.kbd' 'Restart=no' 'PrivateNetwork=yes' \
    'ProtectSystem=strict' 'ProtectHome=yes' 'CapabilityBoundingSet=' 'NoNewPrivileges=yes' 'DevicePolicy=closed' \
    'DeviceAllow=/dev/input/by-path/platform-i8042-serio-0-event-kbd rw' 'DeviceAllow=/dev/uinput rw' \
    'SystemCallFilter=@system-service'; do
    grep -qxF "$line" <<< "$unit"
  done
  [ "$(grep -c '^DeviceAllow=' <<< "$unit")" -eq 2 ]
  refute grep -qE '^\[Install\]|--port|^Restart=(always|on-)' <(kb_code <<< "$unit")
}

@test "the user, udev grant, uinput loading and polkit rule match the validated design" {
  grep -qx 'u mirroros-kanata - "MirrorOS Kanata keyboard remapping"' <<< "$(kb_block SYSUSERS)"
  local udev
  udev="$(kb_block UDEV)"
  grep -qxF 'SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_PATH}=="platform-i8042-serio-0", GROUP="mirroros-kanata", MODE="0660"' <<< "$udev"
  grep -qxF 'SUBSYSTEM=="misc", KERNEL=="uinput", OPTIONS+="static_node=uinput", GROUP="mirroros-kanata", MODE="0660"' <<< "$udev"
  grep -qxF 'SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_PATH}=="", IMPORT{builtin}="path_id"' <<< "$udev"
  refute grep -qE 'uaccess|TAG\+=|GROUP="input"' <<< "$udev"
  [ "$(grep -v '^#' <<< "$(kb_block MODULES)")" = uinput ]
  local polkit
  polkit="$(kb_block POLKIT)"
  grep -q 'polkit.addRule' <<< "$polkit"
  grep -q '"/usr/bin/loginctl", "--no-pager", "show-session", id' <<< "$polkit"
  refute grep -q 'polkit.log' <<< "$polkit"
  # DEC-017: the scriptlet loads uinput on install and upgrade and never unloads it.
  local scriptlet
  scriptlet="$(< "$KB_STEP/kanata/mirroros-kanata.install")"
  grep -qx 'post_install() {' <<< "$scriptlet"
  grep -q '^  modprobe uinput ' <<< "$scriptlet"
  grep -qx 'post_upgrade() {' <<< "$scriptlet"
  grep -qx '  post_install' <<< "$scriptlet"
  refute grep -qE 'remove|rmmod|modprobe -r' <<< "$scriptlet"
}

@test "the Ferris map holds FN on both Ctrl keys, leaves Caps Lock native and cannot run commands" {
  local map="$KB_STEP/ferris.kbd"
  grep -qx '  linux-dev /dev/input/by-path/platform-i8042-serio-0-event-kbd' "$map"
  grep -qx '  lalt lctl spc ralt rctl' "$map"
  grep -qx '  @nav-thumb @fn-layer @num-thumb @shift-thumb @fn-layer' "$map"
  refute grep -qE '(^|[[:space:](])caps([[:space:])]|$)' "$map"
  refute grep -qE '\bnormal\b|to-normal|to-ferris|danger-enable-cmd|\(cmd' "$map"
  grep -q '^(deflayer ferris$' "$map"
  for layer in nav fn num compose; do grep -q "^(deflayermap ($layer)$" "$map"; done
  grep -q '^(defchordsv2$' "$map"
}

@test "the Ferris navigation layer emits previous and next workspace chords" {
  local nav
  nav=$(awk '/^\(deflayermap \(nav\)/ { inside = 1; next } /^\)/ { inside = 0 } inside' "$KB_STEP/ferris.kbd")
  grep -qxF '  z (t! prefer nop4 f10 M-pgdn)' <<< "$nav"
  grep -qxF '  / M-pgup' <<< "$nav"
  refute grep -qE 'workspace-(up|down)|mwheel' <(kb_code "$KB_STEP/ferris.kbd")
}

@test "the restore unit is an enable-only oneshot of the graphical session" {
  local unit="$KB_STEP/mirroros-keyboard-mode.service"
  for line in 'PartOf=graphical-session.target' 'After=graphical-session.target' 'Type=oneshot' \
    'ExecStart=/usr/share/mirroros/keyboard/keyboard-mode restore' 'WantedBy=graphical-session.target'; do
    grep -qxF "$line" "$unit"
  done
}
