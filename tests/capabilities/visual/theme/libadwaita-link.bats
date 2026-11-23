#!/usr/bin/env bats
# libadwaita stylesheet link preparation (ADR 0034), independent of its visual/gtk4 consumer.
setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)"
  WORK="$(mktemp -d)"
  export HOME="$WORK/home"
  mkdir -p "$HOME" "$WORK/bin"
  export PATH="$WORK/bin:$PATH"
  SCRIPT="$ROOT/capabilities/visual/theme/libadwaita-link"
  LINK="$HOME/.config/gtk-4.0/gtk.css"
  WANT="$HOME/.local/state/mirroros/current/theme/libadwaita.css"
  cat > "$WORK/bin/systemctl" <<'EOF'
#!/usr/bin/bash
[[ "$*" == '--user show-environment' ]] || exit 97
[[ "${MANAGER_UNAVAILABLE:-false}" != true ]] || exit 1
printf '%s\n' "${MANAGER_ENV:-}"
EOF
  chmod 0755 "$WORK/bin/systemctl"
}
teardown() { rm -rf -- "$WORK"; }

@test "link check is read-only and apply creates exactly the expected link then remains unchanged" {
  run bash "$SCRIPT" check --default
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/.config" ]
  run bash "$SCRIPT" apply --default
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  [ "$(readlink "$LINK")" = "$WANT" ]
  [ "$(find "$HOME/.config" -mindepth 1 -printf '%P\n' | LC_ALL=C sort)" = $'gtk-4.0\ngtk-4.0/gtk.css' ]
  [ "$(stat -c %a "$HOME/.config/gtk-4.0")" = 755 ]
  [ ! -e "$HOME/.local" ]
  local before
  before="$(stat -c '%i:%Y' "$LINK")"
  run bash "$SCRIPT" apply --default
  [ "$status" -eq 0 ]
  [ "$output" = unchanged ]
  [ "$(stat -c '%i:%Y' "$LINK")" = "$before" ]
  run bash "$SCRIPT" check --default
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "link uses manager homes with spaces rather than the administrator's environment" {
  export XDG_STATE_HOME=/administrator/state XDG_CONFIG_HOME=/administrator/config
  export MANAGER_ENV="XDG_STATE_HOME=$HOME/session state"$'\n'"XDG_CONFIG_HOME=$HOME/session config"
  run bash "$SCRIPT" apply --session
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/session config/gtk-4.0/gtk.css")" = "$HOME/session state/mirroros/current/theme/libadwaita.css" ]
  [ ! -e "$LINK" ]
  run bash "$SCRIPT" check --session
  [ "$status" -eq 0 ]
}

@test "link default mode and unavailable manager retain default home resolution" {
  export XDG_STATE_HOME=/administrator/state XDG_CONFIG_HOME=/administrator/config
  export MANAGER_ENV='XDG_CONFIG_HOME=/session/config' MANAGER_UNAVAILABLE=true
  run bash "$SCRIPT" apply --session
  [ "$status" -eq 0 ]
  [ "$(readlink "$LINK")" = "$WANT" ]
  run bash "$SCRIPT" apply --default
  [ "$status" -eq 0 ]
  [ "$output" = unchanged ]
}

@test "link rejects relative and duplicate manager homes without creating state" {
  local environment
  for environment in 'XDG_STATE_HOME=relative' 'XDG_CONFIG_HOME=relative' \
    $'XDG_STATE_HOME=/one\nXDG_STATE_HOME=/two' $'XDG_CONFIG_HOME=/one\nXDG_CONFIG_HOME=/two'; do
    export MANAGER_ENV="$environment"
    run bash "$SCRIPT" apply --session
    [ "$status" -eq 4 ]
    [ ! -e "$HOME/.config" ]
  done
}

@test "a user stylesheet file directory or other link is preserved and reported without failing" {
  mkdir -p "${LINK%/*}"
  local kind mode
  for kind in file directory link dangling; do
    case "$kind" in
      file) printf '/* mine */\n' > "$LINK" ;;
      directory) mkdir "$LINK"; printf 'keep\n' > "$LINK/personal" ;;
      link) printf '/* mine */\n' > "$WORK/mine.css"; ln -s "$WORK/mine.css" "$LINK" ;;
      dangling) ln -s /missing/personal.css "$LINK" ;;
    esac
    run bash "$SCRIPT" apply --default
    [ "$status" -eq 0 ]
    [ "$output" = "user-owned: $LINK; left untouched" ]
    run bash "$SCRIPT" check --default
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    case "$kind" in
      file) [ "$(< "$LINK")" = '/* mine */' ] ;;
      directory) [ "$(< "$LINK/personal")" = keep ] ;;
      link) [ "$(readlink "$LINK")" = "$WORK/mine.css" ] ;;
      dangling) [ "$(readlink "$LINK")" = /missing/personal.css ] ;;
    esac
    rm -rf -- "$LINK"
  done
}

@test "a non-directory or linked gtk-4.0 path is the user's and is left untouched" {
  mkdir -p "$HOME/.config"
  printf 'keep\n' > "$HOME/.config/gtk-4.0"
  run bash "$SCRIPT" apply --default
  [ "$status" -eq 0 ]
  [ "$output" = "user-owned: $HOME/.config/gtk-4.0; left untouched" ]
  [ "$(< "$HOME/.config/gtk-4.0")" = keep ]
  rm "$HOME/.config/gtk-4.0"
  mkdir "$WORK/elsewhere"
  ln -s "$WORK/elsewhere" "$HOME/.config/gtk-4.0"
  run bash "$SCRIPT" apply --default
  [ "$status" -eq 0 ]
  [[ "$output" == user-owned:* ]]
  [ -z "$(ls -A "$WORK/elsewhere")" ]
  run bash "$SCRIPT" check --default
  [ "$status" -eq 0 ]
}

@test "link rejects invalid preparation usage" {
  run bash "$SCRIPT" apply --unknown
  [ "$status" -eq 6 ]
  [[ "$output" == *'Usage:'* ]]
  [ ! -e "$HOME/.config" ]
}
