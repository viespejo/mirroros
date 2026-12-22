#!/usr/bin/env bats

setup() {
  list="$BATS_TEST_DIRNAME/../../../capabilities/system/camera/webcam-list"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  cat >"$BATS_TEST_TMPDIR/bin/v4l2-ctl" <<'EOF'
#!/usr/bin/bash
case "$*" in
  --list-devices)
    printf 'Integrated Camera: Integrated C (usb-0000:00:14.0-8):\n\t/dev/video0\n\t/dev/video1\n\t/dev/video2\n\t/dev/media0\n\n'
    printf 'HD Pro Webcam C920 (usb-0000:00:14.0-1):\n\t/dev/video4\n\t/dev/video5\n\t/dev/media2\n\n'
    printf 'qcom-camss (platform:acb3000.camss):\n\t/dev/video6\n' ;;
  '--device /dev/video0 --info'|'--device /dev/video2 --info'|'--device /dev/video4 --info')
    printf 'Driver Info:\n\tDevice Caps      : 0x04200001\n\t\tVideo Capture\n\t\tStreaming\n' ;;
  '--device /dev/video6 --info')
    printf 'Driver Info:\n\tDevice Caps      : 0x04201001\n\t\tVideo Capture\n\t\tI/O MC\n' ;;
  *) printf 'Driver Info:\n\tDevice Caps      : 0x04a00000\n\t\tMetadata Capture\n' ;;
esac
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/v4l2-ctl"
}

@test "lists one named capture node per camera and skips media-controller stages" {
  run bash "$list"
  [ "$status" -eq 0 ]
  [ "$output" = $'/dev/video0  Integrated Camera: Integrated C (usb-0000:00:14.0-8):\n/dev/video4  HD Pro Webcam C920 (usb-0000:00:14.0-1):' ]
}

@test "a failing V4L2 query lists no camera and still succeeds" {
  printf '#!/usr/bin/bash\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/v4l2-ctl"
  run bash "$list"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
