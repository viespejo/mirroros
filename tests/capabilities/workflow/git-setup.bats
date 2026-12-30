#!/usr/bin/env bats

setup() {
  STEP="$BATS_TEST_DIRNAME/../../../capabilities/workflow/git"
  export HOME="$BATS_TEST_TMPDIR/home" XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  export XDG_CONFIG_HOME="$HOME/.config" GIT_CONFIG_NOSYSTEM=1
  unset GIT_CONFIG_GLOBAL GIT_CONFIG_COUNT
  mkdir -p "$HOME" "$BATS_TEST_TMPDIR/bin"
  cd "$BATS_TEST_TMPDIR"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" CALLS="$BATS_TEST_TMPDIR/calls"
  # Use reserved test data only, with the email domain assembled at runtime.
  primary="primary@$(printf '%s.%s' example invalid)"
  secondary="secondary@$(printf '%s.%s' example invalid)"
}

@test "the Git identity command keeps empty inputs and resolves either GitHub remote condition exactly once" {
  mkdir -p "$XDG_CONFIG_HOME/git"
  cp "$STEP/user-config" "$XDG_CONFIG_HOME/git/config"
  run bash "$STEP/mirroros-setup-git" <<< "$(printf 'Primary Fixture\n%s\ny\nSecondary Fixture\n%s\n' "$primary" "$secondary")"
  [ "$status" -eq 0 ]
  run bash "$STEP/mirroros-setup-git" <<< $'\n\ny\n\n\n'
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.gitconfig" ]
  [ "$(git config --global --get user.name)" = 'Primary Fixture' ]
  [ "$(git config --global --get user.email)" = "$primary" ]
  [ "$(git config --file "$HOME/.config/git/identity-github" --get user.name)" = 'Secondary Fixture' ]
  for pattern in 'https://github.com/**' 'git@github.com:*/**'; do
    [ "$(git config --global --get-all "includeIf.hasconfig:remote.*.url:$pattern.path")" = '~/.config/git/identity-github' ]
  done
  git init -q sample
  [ "$(git -C sample config user.email)" = "$primary" ]
  git -C sample remote add origin https://github.com/fixture/sample
  [ "$(git -C sample config user.email)" = "$secondary" ]
  git -C sample remote set-url origin git@github.com:fixture/sample
  [ "$(git -C sample config user.email)" = "$secondary" ]
}

@test "the optional identity defaults to no and the legacy global file works" {
  : > "$HOME/.gitconfig"
  run bash "$STEP/mirroros-setup-git" <<< "$(printf 'Primary Fixture\n%s' "$primary")"$'\n'
  [ "$status" -eq 0 ]
  [ "$(git config --global --get user.email)" = "$primary" ]
  [ ! -e "$HOME/.config/git/identity-github" ]
}

invite_doubles() {
  export MIRROROS_GIT_INVITE_WAIT_SECONDS=0
  printf '#!/usr/bin/bash\nprintf "b %%s\\n" "${READY:-true}"\n' > "$BATS_TEST_TMPDIR/bin/busctl"
  printf '#!/usr/bin/bash\n[[ -e "$XDG_STATE_HOME/mirroros/git-invited" ]] || exit 97\nprintf "systemctl %%s\\n" "$*" >> "$CALLS"\n' > "$BATS_TEST_TMPDIR/bin/systemctl"
  printf '#!/usr/bin/bash\n[[ -e "$XDG_STATE_HOME/mirroros/git-invited" ]] || exit 97\nprintf "notify-send %%s\\n" "$*" >> "$CALLS"\nprintf "setup\\n"\n' > "$BATS_TEST_TMPDIR/bin/notify-send"
  printf '#!/usr/bin/bash\nprintf "mirroros-launch %%s\\n" "$*" >> "$CALLS"\n' > "$BATS_TEST_TMPDIR/bin/mirroros-launch"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  : > "$CALLS"
}

@test "Git retries without a notification server, then marks, disables and notifies only once" {
  invite_doubles
  READY=false run bash "$STEP/git-invite"
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_STATE_HOME/mirroros/git-invited" ]
  [ ! -s "$CALLS" ]
  run bash "$STEP/git-invite"
  [ "$status" -eq 0 ]
  grep -qxF 'systemctl --user disable mirroros-git-invite.service' "$CALLS"
  grep -q '^notify-send --wait -u critical ' "$CALLS"
  grep -qxF 'mirroros-launch -- foot -e /usr/share/mirroros/git/mirroros-setup-git' "$CALLS"
  : > "$CALLS"
  READY=false run bash "$STEP/git-invite"
  [ "$status" -eq 0 ]
  [ "$(< "$CALLS")" = 'systemctl --user disable mirroros-git-invite.service' ]
}

@test "an existing global email marks and disables the invitation without notifying" {
  invite_doubles
  git config --global user.email "$primary"
  run bash "$STEP/git-invite"
  [ "$status" -eq 0 ]
  [ -e "$XDG_STATE_HOME/mirroros/git-invited" ]
  [ "$(< "$CALLS")" = 'systemctl --user disable mirroros-git-invite.service' ]
  [ -z "$output" ]
}
