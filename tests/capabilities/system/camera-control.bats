#!/usr/bin/env bats

setup() {
  camera="$BATS_TEST_DIRNAME/../../../capabilities/system/camera/camera-control"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
  export MIRROROS_CAMERA_BY_ID_DIR="$BATS_TEST_TMPDIR/by-id"
  export CAMERA_CALLS="$BATS_TEST_TMPDIR/calls" CAMERA_DEVICE_VALUES="$BATS_TEST_TMPDIR/values"
  export CAMERA_PW_DUMP="$BATS_TEST_DIRNAME/../../fixtures/camera/pw-dump.json"
  export PATH="$BATS_TEST_TMPDIR/bin:$BATS_TEST_DIRNAME/doubles:$PATH"
  mkdir -p "$MIRROROS_CAMERA_BY_ID_DIR" "$BATS_TEST_TMPDIR/bin"
  ln -s /dev/video4 "$MIRROROS_CAMERA_BY_ID_DIR/usb-C920s-video-index0"
  file="$XDG_STATE_HOME/mirroros/camera/usb-C920s-video-index0.json"
  : >"$CAMERA_CALLS"
}

@test "IR discovery uses one PipeWire query and never calls V4L2" {
  printf '#!/usr/bin/bash\nprintf "pw-dump\\n" >>"$CAMERA_CALLS"\ncat -- "$CAMERA_PW_DUMP"\n' >"$BATS_TEST_TMPDIR/bin/pw-dump"
  chmod +x "$BATS_TEST_TMPDIR/bin/pw-dump"
  run bash "$camera" ir-nodes
  [ "$status" -eq 0 ]
  [ "$output" = '[41]' ]
  [ "$(<"$CAMERA_CALLS")" = pw-dump ]
}

@test "control metadata reports auto locks, range and sparse menu choices" {
  run bash "$camera" controls /dev/video4
  [ "$status" -eq 0 ]
  jq -e '.[1].inactive and .[1].step == 10 and (.[2].options | map(.value)) == [0,1,3]' <<<"$output"
}

@test "invalid device, unknown controls, step, range and menu holes are rejected before writes" {
  run bash "$camera" controls /dev/null
  [ "$status" -ne 0 ]
  [ ! -s "$CAMERA_CALLS" ]
  for pair in unknown=1 white_balance_temperature=4511 white_balance_temperature=6510 power_line_frequency=2 white_balance_automatic=2; do
    run bash "$camera" set-controls /dev/video4 white_balance_automatic=0 "$pair"
    [ "$status" -ne 0 ]
  done
  ! grep -q -- --set-ctrl "$CAMERA_CALLS"
}

@test "manual controls unlock first and only non-default settings persist privately" {
  run bash "$camera" set-controls /dev/video4 white_balance_temperature=4500
  [ "$status" -ne 0 ]
  [ ! -e "$file" ]
  run bash "$camera" set-controls /dev/video4 white_balance_temperature=4500 white_balance_automatic=0 power_line_frequency=1
  [ "$status" -eq 0 ]
  [ "$(<"$CAMERA_DEVICE_VALUES")" = '0 4500 1' ]
  jq -e '. == {white_balance_automatic:0,white_balance_temperature:4500}' "$file"
  [ "$(stat -c %a "${file%/*}")" = 700 ]
  [ "$(stat -c %a "$file")" = 600 ]
}

@test "restore skips absent state without opening devices and ignores invalid saved entries after replug" {
  run bash "$camera" restore /dev/video4
  [ "$status" -eq 0 ]
  [ ! -s "$CAMERA_CALLS" ]
  mkdir -p -m 700 "${file%/*}"
  printf '%s\n' '{"white_balance_automatic":0,"white_balance_temperature":4500,"power_line_frequency":2,"unknown":6}' >"$file"
  ln -sfn /dev/video6 "$MIRROROS_CAMERA_BY_ID_DIR/usb-C920s-video-index0"
  run bash "$camera" restore /dev/video6
  [ "$status" -eq 0 ]
  [ "$(<"$CAMERA_DEVICE_VALUES")" = '0 4500 1' ]
  ! grep -q -- '-d /dev/video4' "$CAMERA_CALLS"
}

@test "restore reports partial application without rewriting saved controls" {
  mkdir -p -m 700 "${file%/*}"
  saved='{"white_balance_automatic":0,"white_balance_temperature":4500}'
  printf '%s\n' "$saved" >"$file"
  for fault in locked ignored; do
    rm -f -- "$CAMERA_DEVICE_VALUES"
    : >"$CAMERA_CALLS"
    export CAMERA_WHITE_BALANCE_FAULT="$fault"
    run bash "$camera" restore /dev/video4
    [ "$status" -ne 0 ]
    [[ "$output" == *'some saved controls were not restored'* ]]
    [ "$(<"$CAMERA_DEVICE_VALUES")" = '0 4000 1' ]
    [ "$(<"$file")" = "$saved" ]
    if [[ $fault == ignored ]]; then
      grep -q -- '--set-ctrl=white_balance_temperature=4500' "$CAMERA_CALLS"
    else
      ! grep -q -- '--set-ctrl=white_balance_temperature' "$CAMERA_CALLS"
    fi
  done
}

@test "reset restores manual defaults before re-enabling automatic mode and clears state" {
  bash "$camera" set-controls /dev/video4 white_balance_automatic=0 white_balance_temperature=4500 power_line_frequency=3
  bash "$camera" set-controls /dev/video4 white_balance_automatic=1
  [ "$(<"$CAMERA_DEVICE_VALUES")" = '1 4500 3' ]
  run bash "$camera" reset-controls /dev/video4
  [ "$status" -eq 0 ]
  [ "$(<"$CAMERA_DEVICE_VALUES")" = '1 4000 1' ]
  [ ! -e "$file" ]
}

@test "devices without a by-id link never persist by video number" {
  bash "$camera" set-controls /dev/video6 white_balance_automatic=0
  [ ! -d "$XDG_STATE_HOME" ]
}

@test "a stale preview PID is never signalled" {
  mkdir -p -m 700 "$XDG_RUNTIME_DIR/mirroros-camera"
  printf '%s 0\n' "$$" >"$XDG_RUNTIME_DIR/mirroros-camera/preview.pid"
  run bash "$camera" preview-running
  [ "$status" -eq 0 ]
  [ "$output" = false ]
  run bash "$camera" stop-preview
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_RUNTIME_DIR/mirroros-camera/preview.pid" ]
}
