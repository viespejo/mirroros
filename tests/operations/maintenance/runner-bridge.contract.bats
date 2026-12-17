#!/usr/bin/env bats

setup_file() {
  export BRIDGE_KEYS="$BATS_FILE_TMPDIR/keys" OTHER_KEYS="$BATS_FILE_TMPDIR/other-keys"
  mkdir -m 0700 "$BRIDGE_KEYS" "$OTHER_KEYS"
  gpg --homedir "$BRIDGE_KEYS" --batch --passphrase '' --quick-generate-key 'Bridge Test <bridge@example.test>' ed25519 sign 0
  gpg --homedir "$OTHER_KEYS" --batch --passphrase '' --quick-generate-key 'Other Test <other@example.test>' ed25519 sign 0
  gpg --homedir "$BRIDGE_KEYS" --batch --export > "$BATS_FILE_TMPDIR/maintainers.gpg"
}

teardown_file() {
  gpgconf --homedir "$BRIDGE_KEYS" --kill gpg-agent
  gpgconf --homedir "$OTHER_KEYS" --kill gpg-agent
}

setup() {
  source "$BATS_TEST_DIRNAME/../../../operations/maintenance-runner-bridge"
  bridge_trusted_path() { [[ -e "$1" && ! -L "$1" ]]; }
  STAGE="$BATS_TEST_TMPDIR/release"
  KEYRING="$BATS_FILE_TMPDIR/maintainers.gpg"
  REVISION=installer-abcdefghij
  BASE="$BATS_TEST_TMPDIR/installed"
  RUNNER="$BASE/revisions/$REVISION/operations/maintenance"
  mkdir -m 0700 "$STAGE"
  mkdir -p "${RUNNER%/*}"
  ln -s "revisions/$REVISION" "$BASE/current"
  printf 'runner fixture\n' > "$RUNNER"
  for file in approved-input.sh execution.sh maintenance-root.sh; do
    printf '%s fixture\n' "$file" > "$STAGE/$file"
  done
  jq -n --arg revision "$REVISION" --arg runner "$(bridge_digest "$RUNNER")" \
    --arg input "$(bridge_digest "$STAGE/approved-input.sh")" --arg exec "$(bridge_digest "$STAGE/execution.sh")" \
    --arg root "$(bridge_digest "$STAGE/maintenance-root.sh")" '
      {schema_version:1,plan_schema_version:1,action:"arch-upgrade-additions",operator:"test-maintainer",
       active_revision:$revision,installed_runner_sha256:$runner,source_revision:("a" * 40),candidate:("b" * 40),
       files:{"approved-input.sh":$input,"execution.sh":$exec,"maintenance-root.sh":$root}}' > "$STAGE/manifest.json"
  sign_release "$BRIDGE_KEYS"
  APPROVED=$(bridge_digest "$STAGE/manifest.json")
}

sign_release() {
  gpg --homedir "$1" --batch --yes --output "$STAGE/manifest.sig" --detach-sign "$STAGE/manifest.json"
}

runuser() { [[ "$1 $2 $3" == '-u test-maintainer --' ]] && shift 3 && command "$@"; }
timeout() { shift; "$@"; }

@test "bridge release verifies exact protected library bytes and baseline" {
  run bridge_verify_release "$STAGE" "$KEYRING" "$APPROVED" test-maintainer
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  run bridge_runner "$BASE" "$STAGE/manifest.json"
  [ "$status" -eq 0 ]
  [ "$output" = "$RUNNER" ]
  printf '\n' >> "$RUNNER"
  run bridge_runner "$BASE" "$STAGE/manifest.json"
  [ "$status" -ne 0 ]
  printf '\n' >> "$STAGE/execution.sh"
  run bridge_verify_release "$STAGE" "$KEYRING" "$APPROVED" test-maintainer
  [ "$status" -ne 0 ]
}

@test "bridge release refuses other signers, operators, approvals, and actions" {
  run bridge_verify_release "$STAGE" "$KEYRING" "$APPROVED" another-maintainer
  [ "$status" -ne 0 ]
  run bridge_verify_release "$STAGE" "$KEYRING" "${APPROVED:1}" test-maintainer
  [ "$status" -ne 0 ]
  sign_release "$OTHER_KEYS"
  run bridge_verify_release "$STAGE" "$KEYRING" "$APPROVED" test-maintainer
  [ "$status" -ne 0 ]
  jq '.action = "recover"' "$STAGE/manifest.json" > "$STAGE/new" && mv -- "$STAGE/new" "$STAGE/manifest.json"
  sign_release "$BRIDGE_KEYS"
  run bridge_verify_release "$STAGE" "$KEYRING" "$(bridge_digest "$STAGE/manifest.json")" test-maintainer
  [ "$status" -ne 0 ]
}

@test "bridge approval binds the imported plan before sourcing libraries" {
  local plan="$BATS_TEST_TMPDIR/plan.json" protected="$BATS_TEST_TMPDIR/protected.json" hash
  jq -n --arg release "$APPROVED" '{runner_bridge:{manifest_sha256:$release}}' > "$plan"
  hash=$(bridge_digest "$plan")
  run bridge_check_approval "$plan" "$protected" "$hash" "$APPROVED" test-maintainer
  [ "$status" -eq 0 ]
  run bridge_check_approval "$plan" "$protected" "$hash" "${APPROVED:1}" test-maintainer
  [ "$status" -ne 0 ]
  printf '\n' >> "$plan"
  run bridge_check_approval "$plan" "$protected" "$hash" "$APPROVED" test-maintainer
  [ "$status" -ne 0 ]
}

@test "bridge import and verification reject extra files and symbolic links" {
  local protected="$BATS_TEST_TMPDIR/protected"
  mkdir -m 0700 "$protected"
  run bridge_import_release "$STAGE" "$protected" test-maintainer
  [ "$status" -eq 0 ]
  run bridge_verify_release "$protected" "$KEYRING" "$APPROVED" test-maintainer
  [ "$status" -eq 0 ]
  touch "$STAGE/extra"
  run bridge_import_release "$STAGE" "$protected" test-maintainer
  [ "$status" -ne 0 ]
  run bridge_verify_release "$STAGE" "$KEYRING" "$APPROVED" test-maintainer
  [ "$status" -ne 0 ]
  rm -- "$STAGE/extra" "$STAGE/approved-input.sh"
  ln -s "$protected/approved-input.sh" "$STAGE/approved-input.sh"
  run bridge_import_release "$STAGE" "$protected" test-maintainer
  [ "$status" -ne 0 ]
  run bridge_verify_release "$STAGE" "$KEYRING" "$APPROVED" test-maintainer
  [ "$status" -ne 0 ]
}
