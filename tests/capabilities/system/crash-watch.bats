#!/usr/bin/env bats
# system/memory crash-watch with journal records, a fixed clock and doubles for the sender and systemctl.
load ../support

setup() {
  cfg_test_setup
  export HOME="$CFG_TEST_HOME" XDG_DATA_HOME="$CFG_TEST_DIR/share" XDG_DATA_DIRS="$CFG_TEST_DIR/none"
  export NOTICES="$CFG_TEST_DIR/notices" WATCH_SESSION=active WATCH_UNIT=$'OOMPolicy=stop\nActiveState=failed'
  : > "$NOTICES"
  mkdir -p "$XDG_DATA_HOME/applications"
  printf '[Desktop Entry]\nName=Google Chrome\n[Desktop Action new]\nName=New window\n' \
    > "$XDG_DATA_HOME/applications/google-chrome.desktop"
  printf '[Desktop Entry]\nName=Foot\n' > "$XDG_DATA_HOME/applications/foot.desktop"
  cat > "$CFG_TEST_DIR/bin/crash-watch-sender" <<'EOF'
#!/usr/bin/bash
[[ ! -e "$CFG_TEST_DIR/no-server" ]] || exit 1
printf '[%s]' "$@" >> "$NOTICES"
printf '\n' >> "$NOTICES"
EOF
  cat > "$CFG_TEST_DIR/bin/systemctl" <<'EOF'
#!/usr/bin/bash
if [[ "$*" == *graphical-session.target ]]; then printf '%s\n' "$WATCH_SESSION"; else printf '%s\n' "$WATCH_UNIT"; fi
EOF
  chmod 0755 "$CFG_TEST_DIR/bin/crash-watch-sender" "$CFG_TEST_DIR/bin/systemctl"
}
teardown() { cfg_test_teardown; }

# <script>: runs it with the functions loaded and helpers that take journal records at the time in $clock.
watch() {
  run /usr/bin/bash -Eeuo pipefail -c '
    source "$1/capabilities/system/memory/crash-watch"
    [[ "$sender" == /usr/share/mirroros/shell/notifications/mirroros-notification-send ]]
    sender="$CFG_TEST_DIR/bin/crash-watch-sender"
    clock=1000000
    crash_watch_now() { printf "%s\n" "$clock"; }
    record() {
      local line
      line=$(crash_watch_fields)
      if [[ -n "$line" ]]; then crash_watch_handle "$line"; fi
      crash_watch_flush
    }
    # <pid> <executable> [uid] [slice]
    crash() {
      jq -nc --arg id "$COREDUMP_ID" --arg pid "$1" --arg exe "$2" --arg uid "${3:-$UID}" \
        --arg slice "${4:-system-systemd\\x2dcoredump.slice}" --arg at "${clock}000000" \
        "{MESSAGE_ID: \$id, _UID: \$uid, _SYSTEMD_SLICE: \$slice, COREDUMP_PID: \$pid, COREDUMP_EXE: \$exe,
          COREDUMP_COMM: \"short\", COREDUMP_TIMESTAMP: \$at}" | record
    }
    # <message id> <unit> [uid] [origin]
    kill_record() {
      jq -nc --arg id "$1" --arg unit "$2" --arg uid "${3:-$UID}" --arg origin "${4:-init.scope}" \
        --arg at "${clock}000000" \
        "{MESSAGE_ID: \$id, _UID: \$uid, _SYSTEMD_USER_UNIT: \$origin, USER_UNIT: \$unit,
          __REALTIME_TIMESTAMP: \$at}" | record
    }
    pass() { clock=$(( clock + $1 )); crash_watch_flush; }
    shopt -s lastpipe
    source /dev/stdin
  ' bash "$CFG_SOURCE_ROOT" <<< "$1"
  [ "$status" -eq 0 ]
}

notice_count() { [ "$(wc -l < "$NOTICES")" -eq "$1" ]; }

@test "a crash names the program and shows the coredumpctl command as text" {
  watch 'crash 4242 "/usr/bin/quickshell (deleted)"
[[ ! -s "$NOTICES" ]]
pass 5'
  notice_count 1
  grep -qF '[--][quickshell crashed][Details: coredumpctl info 4242]' "$NOTICES"
  run grep -Eq -- '--app-name|--exec|--action' "$NOTICES"
  [ "$status" -eq 1 ]
}

@test "a systemd-oomd kill names the closed application" {
  watch 'kill_record "$OOMD_KILL_ID" "app-Hyprland-google\\x2dchrome\\x2dstable-5ab4d154.scope"
kill_record "$OOMD_KILL_ID" tmux-spawn-78bc857e-3af2-4afa-b0e0-8153f9a8009a.scope
kill_record "$OOMD_KILL_ID" app-com.example.Viewer-812.scope
kill_record "$OOMD_KILL_ID" app-graphical.slice'
  notice_count 3
  grep -qF '[Out of memory][Google Chrome was closed.]' "$NOTICES"
  grep -qF '[Out of memory][tmux was closed.]' "$NOTICES"
  grep -qF '[Out of memory][Viewer was closed.]' "$NOTICES"
}

@test "a kernel kill distinguishes a stopped process from a closed application" {
  export WATCH_UNIT=$'OOMPolicy=continue\nActiveState=active'
  watch 'kill_record "$KERNEL_KILL_ID" app-Hyprland-foot-a5c23a66.scope'
  grep -qF '[A process in Foot was stopped. Foot is still open.]' "$NOTICES"
  export WATCH_UNIT=$'OOMPolicy=stop\nActiveState=active'
  : > "$NOTICES"
  watch 'kill_record "$KERNEL_KILL_ID" app-Hyprland-foot-a5c23a66.scope'
  grep -qF '[Foot was closed.]' "$NOTICES"
}

@test "events of another user and forged origins are ignored" {
  watch 'crash 10 /usr/bin/other 4000000
crash 11 /usr/bin/forged "$UID" app.slice
kill_record "$OOMD_KILL_ID" app-Hyprland-foot-a5c23a66.scope 4000000
kill_record "$OOMD_KILL_ID" app-Hyprland-foot-a5c23a66.scope "$UID" app-forged-1.scope
pass 5'
  notice_count 0
}

@test "a hostile name stays literal text" {
  watch 'crash 12 "/tmp/\$(touch \$CFG_TEST_DIR/ran)<b>x[\$(touch \$CFG_TEST_DIR/ran)]"
crash 13 "/tmp/--exec"
pass 5
kill_record "$OOMD_KILL_ID" "app-Hyprland-..\\x2f..\\x2fetc-a5c23a66.scope"'
  notice_count 3
  [ ! -e "$CFG_TEST_DIR/ran" ]
  grep -qF '[--][--exec crashed]' "$NOTICES"
  run grep -q '[<>]' "$NOTICES"
  [ "$status" -eq 1 ]
}

@test "one application has at most one notice per minute" {
  watch 'crash 20 /usr/bin/loop
crash 21 /usr/bin/loop
crash 22 /usr/bin/different
pass 5
crash 23 /usr/bin/loop
pass 59
[[ "$(wc -l < "$NOTICES")" -eq 2 ]]
crash 24 /usr/bin/loop
pass 5'
  notice_count 3
  grep -qF 'coredumpctl info 24]' "$NOTICES"
}

@test "crashes around a memory kill show only the memory notice" {
  watch 'crash 30 /usr/bin/before
clock=$(( clock + 2 ))
kill_record "$OOMD_KILL_ID" "app-Hyprland-google\\x2dchrome-5ab4d154.scope"
clock=$(( clock + 10 ))
crash 31 /usr/bin/after
pass 6
[[ "$(wc -l < "$NOTICES")" -eq 1 ]]
crash 32 /usr/bin/unrelated
pass 5'
  notice_count 2
  grep -qF 'unrelated crashed' "$NOTICES"
}

@test "a crash at the end of the session shows no notice" {
  export WATCH_SESSION=deactivating
  watch 'crash 40 /usr/bin/Hyprland
pass 5
(( ${#crashes[@]} + ${#notices[@]} == 0 ))'
  notice_count 0
}

@test "a notice waits for the notification server for a limited time" {
  watch 'touch "$CFG_TEST_DIR/no-server"
crash 50 /usr/bin/quickshell
pass 5
rm "$CFG_TEST_DIR/no-server"
pass 3'
  notice_count 1
  : > "$NOTICES"
  watch 'touch "$CFG_TEST_DIR/no-server"
crash 51 /usr/bin/quickshell
pass 5
pass 60
rm "$CFG_TEST_DIR/no-server"
pass 1'
  notice_count 0
  [[ "$output" == *'Notice not delivered: quickshell crashed'* ]]
}

@test "the watcher follows only new records and fails when the journal stream ends" {
  cat > "$CFG_TEST_DIR/bin/journalctl" <<'EOF'
#!/usr/bin/bash
printf '%s\n' "$*" > "$CFG_TEST_DIR/journal-arguments"
EOF
  chmod 0755 "$CFG_TEST_DIR/bin/journalctl"
  run timeout 10 /usr/bin/bash "$CFG_SOURCE_ROOT/capabilities/system/memory/crash-watch"
  [ "$status" -eq 1 ]
  [[ "$output" == *'The journal stream ended.'* ]]
  grep -q -- "--follow --lines=0 .*_UID=$UID " "$CFG_TEST_DIR/journal-arguments"
}
