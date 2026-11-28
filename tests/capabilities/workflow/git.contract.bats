#!/usr/bin/env bats
load ../support

setup() {
  cfg_test_setup
  unset XDG_STATE_HOME
  printf 'CFG_STEPS=(workflow/git)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  STEP=$CFG_SOURCE_ROOT/capabilities/workflow/git
  LINK=.config/systemd/user/graphical-session.target.wants/mirroros-git-invite.service
}
teardown() { cfg_test_teardown; }

git_step() {
  if [[ -n ${CFG_TEST_TARGET_ROOT:-} ]]; then
    "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice --output "$CFG_TEST_DIR/$1"
  else
    "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/$1"
  fi
}

@test "Git delivers exactly the portable defaults and a create-only user seed" {
  run git_step first
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/git: changed'* ]]
  [ -f "$CFG_TEST_INSTALLED/git" ]
  [ -f "$CFG_TEST_INSTALLED/github-cli" ]
  config="$MIRROROS_CONFIGURE_ROOT/etc/gitconfig"
  cmp "$STEP/gitconfig" "$config"
  [ "$(stat -c %a "$config")" = 644 ]
  run env PATH="$CFG_TEST_ORIGINAL_PATH" git config --file "$config" --list
  [ "$status" -eq 0 ]
  [ "$output" = $'merge.conflictstyle=zdiff3\nmerge.tool=nvimdiff\ndiff.colormoved=default\ndiff.algorithm=histogram\ncolumn.ui=auto\nbranch.sort=-committerdate\ntag.sort=version:refname\ncommit.verbose=true\nhelp.autocorrect=prompt\nmergetool.keepbackup=false\nmergetool.prompt=false' ]
  cmp "$STEP/user-config" "$CFG_TEST_HOME/.config/git/config"
  [ -z "$(env PATH="$CFG_TEST_ORIGINAL_PATH" git config --file "$CFG_TEST_HOME/.config/git/config" --list)" ]
  ! grep -q 'managed by MirrorOS configure' "$CFG_TEST_HOME/.config/git/config"
  [ ! -e "$CFG_TEST_HOME/.config/gh" ]
  [ "$(readlink "$CFG_TEST_HOME/$LINK")" = /etc/systemd/user/mirroros-git-invite.service ]
  for command in mirroros-setup-git git-invite; do
    cmp "$STEP/$command" "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/git/$command"
    [ -x "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/git/$command" ]
  done
  cmp "$STEP/mirroros-git-invite.service" "$MIRROROS_CONFIGURE_ROOT/etc/systemd/user/mirroros-git-invite.service"
  run git_step second
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/git: unchanged'* ]]
}

@test "header-less system Git config and a legacy user config are left untouched" {
  printf '# local system file\n' > "$MIRROROS_CONFIGURE_ROOT/etc/gitconfig"
  printf '# local legacy file\n' > "$CFG_TEST_HOME/.gitconfig"
  run git_step first
  [ "$status" -eq 0 ]
  grep -qF 'user-owned: /etc/gitconfig' "$CFG_TEST_DIR/first/configure.log"
  grep -qF 'user-owned: ~/.gitconfig or ~/.config/git/config' "$CFG_TEST_DIR/first/configure.log"
  [ "$(< "$MIRROROS_CONFIGURE_ROOT/etc/gitconfig")" = '# local system file' ]
  [ "$(< "$CFG_TEST_HOME/.gitconfig")" = '# local legacy file' ]
  [ ! -e "$CFG_TEST_HOME/.config/git/config" ]
}

@test "an existing XDG config is left untouched and a running-context marker suppresses enablement" {
  export XDG_STATE_HOME="$CFG_TEST_HOME/custom-state"
  mkdir -p "$CFG_TEST_HOME/.config/git" "$XDG_STATE_HOME/mirroros"
  printf '# local XDG file\n' > "$CFG_TEST_HOME/.config/git/config"
  : > "$XDG_STATE_HOME/mirroros/git-invited"
  run git_step first
  [ "$status" -eq 0 ]
  [ "$(< "$CFG_TEST_HOME/.config/git/config")" = '# local XDG file' ]
  [ ! -e "$CFG_TEST_HOME/.gitconfig" ]
  [ ! -L "$CFG_TEST_HOME/$LINK" ]
  rm "$XDG_STATE_HOME/mirroros/git-invited"
  run git_step reinvite
  [ "$status" -eq 0 ]
  [ -L "$CFG_TEST_HOME/$LINK" ]
}

@test "target context honors a marker, enables offline when absent and reruns unchanged" {
  cfg_test_target_context
  mkdir -p "$CFG_TEST_HOME/.local/state/mirroros"
  : > "$CFG_TEST_HOME/.local/state/mirroros/git-invited"
  run git_step first
  [ "$status" -eq 0 ]
  [ ! -L "$CFG_TEST_HOME/$LINK" ]
  cmp "$STEP/user-config" "$CFG_TEST_HOME/.config/git/config"
  rm "$CFG_TEST_HOME/.local/state/mirroros/git-invited"
  run git_step reinvite
  [ "$status" -eq 0 ]
  [ "$(readlink "$CFG_TEST_HOME/$LINK")" = /etc/systemd/user/mirroros-git-invite.service ]
  run git_step second
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/git: unchanged'* ]]
  ! grep -Eq '(systemctl|busctl|notify-send) ' "$CFG_TEST_CALLS"
}
