#!/usr/bin/env bats

setup_file() {
  export RECOVERY_KEYS="$BATS_FILE_TMPDIR/keys" OTHER_KEYS="$BATS_FILE_TMPDIR/other-keys"
  mkdir -m 0700 "$RECOVERY_KEYS" "$OTHER_KEYS"
  gpg --homedir "$RECOVERY_KEYS" --batch --passphrase '' --quick-generate-key 'Recovery Test <recovery@example.test>' ed25519 sign 0
  gpg --homedir "$OTHER_KEYS" --batch --passphrase '' --quick-generate-key 'Other Test <other@example.test>' ed25519 sign 0
  gpg --homedir "$RECOVERY_KEYS" --batch --export > "$BATS_FILE_TMPDIR/maintainers.gpg"
}

setup() {
  source "$BATS_TEST_DIRNAME/../../../operations/maintenance-recovery"
  recovery_trusted_path() { [[ -f "$1" && ! -L "$1" ]]; }
  STAGE="$BATS_TEST_TMPDIR/release"
  KEYRING="$BATS_FILE_TMPDIR/maintainers.gpg"
  RUN=12345678-1234-1234-1234-123456789012
  mkdir -m 0700 "$STAGE"
  printf '%s\n' '#!/usr/bin/bash' 'exit 0' > "$STAGE/execution.sh"
  jq -n --arg run "$RUN" --arg payload "$(recovery_digest "$STAGE/execution.sh")" '
    {schema_version:1, run_id:$run, operator:"test-maintainer", active_revision:("a" * 40),
     original_sha256:("b" * 64), runner_sha256:("c" * 64), plan_sha256:("d" * 64),
     replacement_sha256:$payload}' > "$STAGE/manifest.json"
  sign_release "$RECOVERY_KEYS"
}

sign_release() {
  gpg --homedir "$1" --batch --yes --output "$STAGE/manifest.sig" --detach-sign "$STAGE/manifest.json"
}

@test "the recovery release requires the trusted signer, exact approval, and unchanged payload" {
  local approved
  approved=$(recovery_digest "$STAGE/manifest.json")
  run recovery_verify_release "$STAGE" "$KEYRING" "$approved" "$RUN" test-maintainer
  [ "$status" -eq 0 ]
  run recovery_verify_release "$STAGE" "$KEYRING" "${approved:1}" "$RUN" test-maintainer
  [ "$status" -ne 0 ]
  printf '\n' >> "$STAGE/execution.sh"
  run recovery_verify_release "$STAGE" "$KEYRING" "$approved" "$RUN" test-maintainer
  [ "$status" -ne 0 ]
}

@test "other signers, runs, and operators cannot authorize recovery" {
  local approved
  approved=$(recovery_digest "$STAGE/manifest.json")
  run recovery_verify_release "$STAGE" "$KEYRING" "$approved" 22345678-1234-1234-1234-123456789012 test-maintainer
  [ "$status" -ne 0 ]
  run recovery_verify_release "$STAGE" "$KEYRING" "$approved" "$RUN" another-maintainer
  [ "$status" -ne 0 ]
  sign_release "$OTHER_KEYS"
  run recovery_verify_release "$STAGE" "$KEYRING" "$approved" "$RUN" test-maintainer
  [ "$status" -ne 0 ]
}

@test "a changed installed library or active revision does not match the release baseline" {
  local base="$BATS_TEST_TMPDIR/installed" revision=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa runner target
  runner="$base/revisions/$revision/operations/maintenance"
  target="${runner%/*}/lib/maintenance/execution.sh"
  mkdir -p "${target%/*}"
  ln -s "revisions/$revision" "$base/current"
  printf '%s\n' runner > "$runner"
  printf '%s\n' original > "$target"
  jq --arg runner "$(recovery_digest "$runner")" --arg original "$(recovery_digest "$target")" '
    .runner_sha256 = $runner | .original_sha256 = $original
  ' "$STAGE/manifest.json" > "$STAGE/manifest.new"
  mv "$STAGE/manifest.new" "$STAGE/manifest.json"
  run recovery_verify_baseline "$base" "$STAGE/manifest.json" "$runner" "$target" "$revision"
  [ "$status" -eq 0 ]
  ln -sfn revisions/another "$base/current"
  run recovery_verify_baseline "$base" "$STAGE/manifest.json" "$runner" "$target" "$revision"
  [ "$status" -ne 0 ]
  ln -sfn "revisions/$revision" "$base/current"
  printf '\n' >> "$target"
  run recovery_verify_baseline "$base" "$STAGE/manifest.json" "$runner" "$target" "$revision"
  [ "$status" -ne 0 ]
}

@test "a trusted release still cannot specify another file or operation" {
  jq '.command = "apply"' "$STAGE/manifest.json" > "$STAGE/manifest.new"
  mv "$STAGE/manifest.new" "$STAGE/manifest.json"
  sign_release "$RECOVERY_KEYS"
  run recovery_verify_release "$STAGE" "$KEYRING" "$(recovery_digest "$STAGE/manifest.json")" "$RUN" test-maintainer
  [ "$status" -ne 0 ]
}
