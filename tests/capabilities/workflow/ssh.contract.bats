#!/usr/bin/env bats
load ../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(workflow/ssh)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  UNIT=/usr/lib/systemd/user/gcr-ssh-agent.socket
  LINK=.config/systemd/user/sockets.target.wants/gcr-ssh-agent.socket
  ENV_FILE=.config/environment.d/60-mirroros-ssh-agent.conf
  mkdir -p "$MIRROROS_CONFIGURE_ROOT${UNIT%/*}"
  touch "$MIRROROS_CONFIGURE_ROOT$UNIT"
}
teardown() { cfg_test_teardown; }

ssh_step() {
  local -a args=(--output "$CFG_TEST_DIR/$1")
  if [[ -n ${CFG_TEST_TARGET_ROOT:-} ]]; then args+=(--target-root "$CFG_TEST_TARGET_ROOT" --user alice); fi
  "$CFG_TEST_ENTRY" "${args[@]}"
}

assert_delivery() {
  [ -f "$CFG_TEST_INSTALLED/gcr-4" ]
  [ "$(readlink "$CFG_TEST_HOME/$LINK")" = "$UNIT" ]
  grep -qxF 'SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/gcr/ssh' "$CFG_TEST_HOME/$ENV_FILE"
  [ "$(stat -c %a "$CFG_TEST_HOME/$ENV_FILE")" = 644 ]
  [ ! -e "$CFG_TEST_HOME/.ssh" ]
  ! grep -Eq 'systemctl |ssh-add |ssh-agent ' "$CFG_TEST_CALLS"
}

assert_conflict() {
  local log="$CFG_TEST_DIR/$1/configure.log"
  [ "$status" -eq 4 ]
  grep -Fq 'MirrorOS gcr-ssh-agent.socket (gcr-4)' "$log"
  grep -Fq -- "$2" "$log"
  grep -Fq -- "$3" "$log"
  [ ! -e "$CFG_TEST_HOME/$ENV_FILE" ]
  [ ! -e "$CFG_TEST_HOME/$LINK" ]
  [ ! -L "$CFG_TEST_HOME/$LINK" ]
  cfg_test_no_install
}

@test "running context enables only the packaged SSH socket and reruns unchanged" {
  mkdir -p "$CFG_TEST_HOME/.config/environment.d"
  printf '  # SSH_AUTH_SOCK=ignored\nOTHER=unchanged\n' > "$CFG_TEST_HOME/.config/environment.d/10-local.conf"
  run ssh_step first
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/ssh: changed'* ]]
  assert_delivery
  run ssh_step second
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/ssh: unchanged'* ]]
}

@test "target context creates an exact wants link without activating a unit" {
  cfg_test_target_context
  run ssh_step first
  [ "$status" -eq 0 ]
  assert_delivery
  run ssh_step second
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/ssh: unchanged'* ]]
}

@test "either OpenSSH unit enabled globally or for the user blocks delivery" {
  for scope in global user; do
    case "$scope" in
      global) dir="$MIRROROS_CONFIGURE_ROOT/etc/systemd/user"; prefix=/etc/systemd/user; command='sudo systemctl --global disable' ;;
      user) dir="$CFG_TEST_HOME/.config/systemd/user"; prefix='~/.config/systemd/user'; command='systemctl --user disable' ;;
    esac
    for unit in ssh-agent.socket ssh-agent.service; do
      relative="sockets.target.wants/$unit"
      mkdir -p "$dir/${relative%/*}"
      ln -s "/usr/lib/systemd/user/$unit" "$dir/$relative"
      run ssh_step "$scope-$unit"
      assert_conflict "$scope-$unit" "$prefix/$relative (openssh)" "$command $unit"
      [ "$(readlink "$dir/$relative")" = "/usr/lib/systemd/user/$unit" ]
      rm -- "$dir/$relative"
    done
  done
}

@test "another system or user environment assignment blocks delivery without exposing its value" {
  cfg_test_target_context
  for dir in "$CFG_TEST_TARGET_ROOT/etc/environment.d" "$CFG_TEST_HOME/.config/environment.d"; do
    mkdir -p "$dir"
    printf '  SSH_AUTH_SOCK=assignment-not-for-logs\n' > "$dir/70-local.conf"
    result="conflict-${dir%/environment.d}"
    result="conflict-${result##*/}"
    run ssh_step "$result"
    assert_conflict "$result" '/environment.d/70-local.conf' 'remove the competing SSH_AUTH_SOCK assignment'
    ! grep -Fq 'assignment-not-for-logs' "$CFG_TEST_DIR/$result/configure.log"
    grep -qxF '  SSH_AUTH_SOCK=assignment-not-for-logs' "$dir/70-local.conf"
    rm -- "$dir/70-local.conf"
  done
}

@test "a user-owned file at the managed destination is preserved" {
  mkdir -p "$CFG_TEST_HOME/${ENV_FILE%/*}"
  printf 'SSH_AUTH_SOCK=user-owned-value\n' > "$CFG_TEST_HOME/$ENV_FILE"
  run ssh_step owned
  [ "$status" -eq 4 ]
  grep -Fq "~/$ENV_FILE" "$CFG_TEST_DIR/owned/configure.log"
  grep -qxF 'SSH_AUTH_SOCK=user-owned-value' "$CFG_TEST_HOME/$ENV_FILE"
  printf '# local file\n' > "$CFG_TEST_HOME/$ENV_FILE"
  run ssh_step no-assignment
  [ "$status" -eq 4 ]
  grep -Fq "user-owned: $ENV_FILE; left untouched" "$CFG_TEST_DIR/no-assignment/configure.log"
  grep -qxF '# local file' "$CFG_TEST_HOME/$ENV_FILE"
}
