setup() {
  source "$BATS_TEST_DIRNAME/../../../operations/lib/maintenance-root.sh"
  ROOT="$BATS_TEST_TMPDIR/target"
  BASE="$ROOT/usr/local/lib/mirroros"
  LAUNCHER="$ROOT/usr/local/bin/mirroros-configure"
  A=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  B=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
  FAILED=cccccccccccccccccccccccccccccccccccccccc
  OLD=dddddddddddddddddddddddddddddddddddddddd
  mkdir -p "$BASE/operations/lib" "$BASE/capabilities" "${LAUNCHER%/*}"
  printf '#!/usr/bin/bash\n[[ "$1" == --help ]]\n' > "$BASE/operations/configure"
  chmod 0755 "$BASE/operations/configure"
  touch "$BASE/operations/lib/lifecycle-discovery.sh" "$BASE/operations/lib/timing.sh" "$BASE/capabilities/configure-steps"
  printf 'boot command\n' > "$BASE/operations/boot-first"
  printf 'UEFI helper\n' > "$BASE/operations/lib/uefi-boot-entry.sh"
  printf 'unrelated file\n' > "$BASE/unrelated"
  printf '{"commit":"%s","dirty":false}\n' "$A" > "$BASE/identity.json"
  ln -s /usr/local/lib/mirroros/operations/configure "$LAUNCHER"
  ln -s /usr/local/lib/mirroros/operations/boot-first "${LAUNCHER%/*}/mirroros-boot-first"
}

# Contract tests exercise the real file operations as the invoking user.
chown() { :; }

make_revision() {
  local path="$BASE/revisions/$1/operations"
  mkdir -p "$path"
  printf '#!/usr/bin/bash\nexit %s\n' "${2:-0}" > "$path/configure"
  chmod 0755 "$path/configure"
}

@test "clean legacy payload becomes exact A and only configure-owned paths move" {
  run maintenance_migrate_legacy_configure "$ROOT"
  [ "$status" -eq 0 ]
  [ "$output" = "$A" ]
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
  [ "$(readlink "$LAUNCHER")" = /usr/local/lib/mirroros/current/operations/configure ]
  "$ROOT$(readlink "$LAUNCHER")" --help
  [ ! -e "$BASE/operations/configure" ]
  [ ! -e "$BASE/operations/lib/lifecycle-discovery.sh" ]
  [ ! -e "$BASE/operations/lib/timing.sh" ]
  [ ! -e "$BASE/identity.json" ]
  [ ! -e "$BASE/capabilities" ]
  [ -f "$BASE/current/capabilities/configure-steps" ]
  [ ! -e "$BASE/current/targets" ]
  [ ! -e "$BASE/current/operations/boot-first" ]
  [ ! -e "$BASE/current/operations/lib/uefi-boot-entry.sh" ]
  [ "$(< "$BASE/operations/boot-first")" = 'boot command' ]
  [ "$(< "$BASE/operations/lib/uefi-boot-entry.sh")" = 'UEFI helper' ]
  [ "$(readlink "${LAUNCHER%/*}/mirroros-boot-first")" = /usr/local/lib/mirroros/operations/boot-first ]
  [ -f "$BASE/unrelated" ]
}

@test "installer delivery includes maintenance analysis and registry in current, not the boot-first payload" {
  local source="$BATS_TEST_TMPDIR/source" revision
  mkdir -p "$source/operations/lib/maintenance" "$source/capabilities/system/maintenance"
  cp "$BASE/operations/configure" "$source/operations/"
  cp "$BASE/operations/lib/"{lifecycle-discovery.sh,timing.sh} "$source/operations/lib/"
  cp "$BASE/identity.json" "$source/"
  cp "$BATS_TEST_DIRNAME/../../../operations/maintenance" "$source/operations/"
  cp "$BATS_TEST_DIRNAME/../../../operations/lib/maintenance-root.sh" "$source/operations/lib/"
  cp "$BATS_TEST_DIRNAME/../../../operations/lib/maintenance/"{main.mjs,approved-input.sh,execution.sh} "$source/operations/lib/maintenance/"
  touch "$source/capabilities/system/maintenance/external-packages.json"
  mkdir -p "$source/targets/example"
  printf '{}\n' > "$source/targets/example/target.json"
  revision="$(maintenance_stage_configure "$BASE" "$source" installer "$A")"
  maintenance_activate_revision "$BASE" "$revision"
  [ -x "$BASE/current/operations/maintenance" ]
  [ -f "$BASE/current/operations/lib/maintenance/main.mjs" ]
  [ -f "$BASE/current/operations/lib/maintenance-root.sh" ]
  [ -f "$BASE/current/operations/lib/maintenance/approved-input.sh" ]
  [ -f "$BASE/current/operations/lib/maintenance/execution.sh" ]
  [ -f "$BASE/current/capabilities/system/maintenance/external-packages.json" ]
  cmp "$source/targets/example/target.json" "$BASE/current/targets/example/target.json"
  [ "$(stat -c %a "$BASE/current/targets" "$BASE/current/targets/example/target.json")" = $'755\n644' ]
  [ ! -e "$BASE/current/operations/boot-first" ]
  [ -f "$BASE/operations/boot-first" ]
}

@test "installer delivery rejects targets that is a link or a regular file" {
  mkdir "$BATS_TEST_TMPDIR/elsewhere"
  ln -s "$BATS_TEST_TMPDIR/elsewhere" "$BASE/targets"
  run maintenance_stage_configure "$BASE" "$BASE" installer "$A"
  [ "$status" -ne 0 ]
  rm "$BASE/targets"
  touch "$BASE/targets"
  run maintenance_stage_configure "$BASE" "$BASE" installer "$A"
  [ "$status" -ne 0 ]
  [ ! -e "$BASE/revisions/$A" ]
}

@test "dirty legacy identity is preserved without mislabeling A as its commit" {
  printf '{"commit":"%s","dirty":true}\n' "$A" > "$BASE/identity.json"
  run maintenance_migrate_legacy_configure "$ROOT"
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^legacy-[a-zA-Z0-9]{10}$ ]]
  [ "$(readlink "$BASE/current")" = "revisions/$output" ]
  [ "$(jq -r '.dirty' "$BASE/current/identity.json")" = true ]
  [ ! -e "$BASE/revisions/$A" ]
}

@test "legacy payload with no identity remains usable as an inexact A" {
  rm "$BASE/identity.json"
  run maintenance_migrate_legacy_configure "$ROOT"
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^legacy-[a-zA-Z0-9]{10}$ ]]
  [ ! -e "$BASE/current/identity.json" ]
  "$ROOT$(readlink "$LAUNCHER")" --help
}

@test "dirty installer payload receives an inexact installer revision without replacing an existing revision" {
  local revision
  printf '{"commit":"%s","dirty":true}\n' "$A" > "$BASE/identity.json"
  revision="$(maintenance_stage_configure "$BASE" "$BASE" installer)"
  [[ "$revision" =~ ^installer-[a-zA-Z0-9]{10}$ ]]
  cmp "$BASE/identity.json" "$BASE/revisions/$revision/identity.json"
  printf '{"commit":"%s","dirty":false}\n' "$A" > "$BASE/identity.json"
  make_revision "$A" 42
  run maintenance_stage_configure "$BASE" "$BASE" installer "$A"
  [ "$status" -ne 0 ]
  run "$BASE/revisions/$A/operations/configure"
  [ "$status" -eq 42 ]
}

@test "failed legacy help leaves the original launcher and payload in place" {
  printf '#!/usr/bin/bash\nexit 6\n' > "$BASE/operations/configure"
  run maintenance_migrate_legacy_configure "$ROOT"
  [ "$status" -ne 0 ]
  [ "$(readlink "$LAUNCHER")" = /usr/local/lib/mirroros/operations/configure ]
  [ ! -L "$BASE/current" ]
  [ ! -e "$BASE/revisions/$A" ]
  [ -x "$BASE/operations/configure" ]
  [ -f "$BASE/operations/lib/timing.sh" ]
  [ -f "$BASE/identity.json" ]
  [ -f "$BASE/capabilities/configure-steps" ]
}

@test "successful B switches current by renaming a prepared link over the still-active A" {
  make_revision "$A"
  make_revision "$B"
  maintenance_activate_revision "$BASE" "$A"
  mv() {
    [[ "$1" == -Tf && "$4" == "$BASE/current" ]] || return 1
    [[ "$(readlink "$BASE/current")" == "revisions/$A" ]] || return 1
    [[ "$(readlink "$3")" == "revisions/$B" ]] || return 1
    command mv "$@"
  }
  maintenance_configure_and_activate "$BASE" "$B"
  [ "$(readlink "$BASE/current")" = "revisions/$B" ]
}

@test "failed configure from B leaves A active and B available for diagnosis" {
  make_revision "$A"
  make_revision "$B" 5
  maintenance_activate_revision "$BASE" "$A"
  run maintenance_configure_and_activate "$BASE" "$B"
  [ "$status" -eq 5 ]
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
  [ -d "$BASE/revisions/$B" ]
}

@test "retention after activation prunes older revisions but preserves active, previous, and unresolved failures" {
  make_revision "$A"
  make_revision "$B"
  make_revision "$FAILED"
  make_revision "$OLD"
  mkdir "$BASE/revisions/unrecognized"
  maintenance_activate_revision "$BASE" "$A"
  run maintenance_prune_revisions "$BASE" "$B" "$A" "$FAILED"
  [ "$status" -ne 0 ]
  [ -d "$BASE/revisions/$OLD" ]
  maintenance_configure_and_activate "$BASE" "$B"
  run maintenance_prune_revisions "$BASE" "$B" "$A" "$FAILED"
  [ "$status" -eq 0 ]
  [ "$output" = "$OLD" ]
  [ ! -e "$BASE/revisions/$OLD" ]
  [ -d "$BASE/revisions/$B" ]
  [ -d "$BASE/revisions/$A" ]
  [ -d "$BASE/revisions/$FAILED" ]
  [ -d "$BASE/revisions/unrecognized" ]
}
