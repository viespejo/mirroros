#!/usr/bin/env bats
load ../../support

setup() {
  picker="$CFG_SOURCE_ROOT/capabilities/desktop/compositor/providers/hyprland/capture-region"
  export WORK="$BATS_TEST_TMPDIR"
  mkdir "$WORK/bin"
  export PATH="$WORK/bin:$PATH"
  cat > "$WORK/monitors" <<'EOF'
[
  {"name":"DP-1","x":0,"y":0,"width":1920,"height":1080,"scale":1,"transform":0,"focused":true,"activeWorkspace":{"id":1}},
  {"name":"DP-2","x":-720,"y":0,"width":1920,"height":1080,"scale":1.5,"transform":5,"activeWorkspace":{"id":2}},
  {"name":"DP-3","x":0,"y":0,"width":1920,"height":1080,"scale":1,"transform":0,"mirrorOf":"DP-1","activeWorkspace":{"id":3}}
]
EOF
  cat > "$WORK/clients" <<'EOF'
[
  {"at":[-500,50],"size":[300,400],"workspace":{"id":2}},
  {"at":[-450,75],"size":[100,100],"workspace":{"id":2}},
  {"at":[-440,80],"size":[20,20],"workspace":{"id":2},"hidden":true},
  {"at":[-439,80],"size":[20,20],"workspace":{"id":4}},
  {"at":[25,25],"size":[60,60],"workspace":{"id":3}}
]
EOF
  cat > "$WORK/bin/double" <<'EOF'
#!/usr/bin/bash
case ${0##*/} in
  hyprctl)
    case $* in
      'monitors -j') cat "$WORK/monitors" ;;
      'clients -j') cat "$WORK/clients" ;;
      *) exit 97 ;;
    esac ;;
  hyprpicker)
    [[ $* == '-r -z' ]] || exit 97
    trap 'printf "stopped\n" > "$WORK/freeze-stopped"; exit 0' TERM
    printf 'started\n' > "$WORK/freeze-started"
    while :; do sleep .02; done ;;
  slurp)
    for _ in {1..100}; do
      [[ -s $WORK/freeze-started ]] && break
      sleep .01
    done
    [[ -s $WORK/freeze-started ]] || exit 97
    printf '%s\n' "$*" > "$WORK/slurp-args"
    cat > "$WORK/rectangles"
    if [[ ${CANCEL:-0} == 1 ]]; then
      printf 'selection cancelled\n' >&2
      exit 1
    fi
    printf '%s\n' "$PICKED" ;;
  *) exit 97 ;;
esac
EOF
  chmod 0755 "$WORK/bin/double"
  for tool in hyprctl hyprpicker slurp; do
    ln -s double "$WORK/bin/$tool"
  done
}

@test "region returns freeform geometry without candidate rectangles" {
  run env PICKED='-600,80 200x150' bash "$picker" region
  [ "$status" -eq 0 ]
  [ "$output" = '-600,80 200x150' ]
  [ ! -s "$WORK/rectangles" ]
  [ -s "$WORK/freeze-stopped" ]
}

@test "smart clicks snap to the smallest visible window on any laid-out monitor" {
  run env PICKED='-435,85 2x2' bash "$picker" smart --match-monitor
  [ "$status" -eq 0 ]
  [ "$output" = '-450,75 100x100' ]
  [ "$(< "$WORK/rectangles")" = $'0,0 1920x1080\n-720,0 720x1280\n-450,75 100x100\n-500,50 300x400' ]
  [ -s "$WORK/freeze-stopped" ]
}

@test "windows restricts slurp to supplied rectangles and matches a transformed monitor exactly" {
  run env PICKED='-720,0 720x1280' bash "$picker" windows --match-monitor
  [ "$status" -eq 0 ]
  [ "$output" = 'monitor:DP-2' ]
  [ "$(< "$WORK/slurp-args")" = '-r' ]
}

@test "smart keeps a dragged area that does not exactly match the monitor" {
  run env PICKED='-720,0 720x1279' bash "$picker" smart --match-monitor
  [ "$status" -eq 0 ]
  [ "$output" = '-720,0 720x1279' ]
}

@test "fullscreen returns the focused monitor without interactive tools" {
  run bash "$picker" fullscreen
  [ "$status" -eq 0 ]
  [ "$output" = '0,0 1920x1080' ]
  run bash "$picker" fullscreen --match-monitor
  [ "$status" -eq 0 ]
  [ "$output" = 'monitor:DP-1' ]
  [ ! -e "$WORK/slurp-args" ]
  [ ! -e "$WORK/freeze-started" ]
}

@test "cancelling the selection returns 1 with no output and cleans up the freeze" {
  run env CANCEL=1 bash "$picker" smart --match-monitor
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [ -s "$WORK/freeze-stopped" ]
}
