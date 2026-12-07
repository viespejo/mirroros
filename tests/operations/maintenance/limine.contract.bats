setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  source "$REPO_ROOT/operations/lib/maintenance-root.sh"
  source "$REPO_ROOT/operations/lib/maintenance/approved-input.sh"
  operator='mirroros-test'
  BUILDER="$REPO_ROOT/image/builder"
  CANDIDATE="$(printf '%040d' 1)"
  PRIVATE="$BATS_TEST_TMPDIR/private"
  SET="$BATS_TEST_TMPDIR/package set"
  PLAN="$BATS_TEST_TMPDIR/plan.json"
  CALLS="$BATS_TEST_TMPDIR/pacman.calls"
  mkdir -- "$PRIVATE" "$SET" "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/runuser" <<'EOF'
#!/usr/bin/bash
[[ "$1" == -u && "$2" == mirroros-test && "$3" == -- ]] || exit 1
shift 3
exec "$@"
EOF
  chmod +x -- "$BATS_TEST_TMPDIR/bin/runuser"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  jq -r '.packages[] | [.name,"1.0-1",(.name + "-1.0-1-x86_64.pkg.tar.zst"),.aur_commit,.upstream_commit] | @tsv' \
    "$BUILDER/aur/limine-tools.json" > "$SET/packages.tsv"
  while IFS=$'\t' read -r name version file rest; do
    printf '%s %s\n' "$name" "$version" > "$SET/$file"
  done < "$SET/packages.tsv"
  node "$BUILDER/build-documents.mjs" write-package-manifest --recipe "$BUILDER/aur/limine-tools.json" \
    --directory "$SET" --output "$SET/packages.json" --revision "$CANDIDATE" --image-digest "sha256:$(printf '%064d' 1)"
  rm -- "$SET/packages.tsv"
  write_plan
}

write_plan() {
  jq --arg path "$SET" --arg sum "$(maintenance_digest "$SET/packages.json")" \
    '{actions:[{kind:"limine-update",directory:$path,manifest_sha256:$sum,
      recipe_sha256:.package_set.recipe_sha256,packages:[.packages[]|{name,version}]}]}' -- "$SET/packages.json" > "$PLAN"
}

pacman() {
  case "$1" in
    -Qp) [[ "$3" == "$PRIVATE/limine/"* ]] && head -n 1 -- "$3" ;;
    -U) printf '%s\n' "$@" >> "$CALLS" ;;
    *) return 1 ;;
  esac
}

@test "the active verifier imports a B-bound set and installs only protected copies" {
  maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$CANDIDATE" false
  rm -- "$SET"/*.pkg.tar.zst "$SET/packages.json"
  maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$CANDIDATE" true
  maintenance_limine_install "$PRIVATE"
  grep -Fxq -- '-U' "$CALLS"
  [ "$(grep -Fc -- "$PRIVATE/limine/" "$CALLS")" -eq 2 ]
}

@test "the active verifier accepts a reused set only after it is bound to the exact candidate" {
  candidate_b="$(printf '%040d' 2)"
  run maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$candidate_b" false
  [ "$status" -ne 0 ]
  rm -r -- "$PRIVATE/limine"
  source_set="$SET"
  SET=$(node --input-type=module - "$REPO_ROOT" "$source_set" "$candidate_b" "$BATS_TEST_TMPDIR/dist" <<'EOF'
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
const [, , root, source, candidate, dist] = process.argv;
const { reuseLimineSet } = await import(join(root, 'operations/lib/maintenance/limine.mjs'));
const repo = { read(_show, oidPath) { return readFileSync(join(root, oidPath.slice(41))); } };
process.stdout.write(await reuseLimineSet(repo, candidate, source, dist));
EOF
  )
  chmod u+w -- "$SET"
  [ "$(jq -r '.package_set.revision' "$source_set/packages.json")" = "$CANDIDATE" ]
  write_plan
  maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$candidate_b" false
  maintenance_limine_install "$PRIVATE"
  grep -Fxq -- '-U' "$CALLS"
}

@test "the active verifier rejects a modified archive before installation" {
  printf 'unexpected bytes\n' >> "$SET/limine-snapper-sync-1.0-1-x86_64.pkg.tar.zst"
  run maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$CANDIDATE" false
  [ "$status" -ne 0 ]
  [ ! -e "$CALLS" ]
}

@test "an approved manifest digest cannot authorize a different revision or recipe" {
  run maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$(printf '%040d' 2)" false
  [ "$status" -ne 0 ]
  rm -r -- "$PRIVATE/limine"
  jq '.package_set.recipe_sha256 = ("a" * 64)' "$SET/packages.json" > "$SET/changed"
  mv -- "$SET/changed" "$SET/packages.json"
  write_plan
  run maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$CANDIDATE" false
  [ "$status" -ne 0 ]
  [ ! -e "$CALLS" ]
}

@test "a closed apply plan requires the complete pair, exact digests, and a reboot" {
  jq --arg revision "$CANDIDATE" --arg plan "$PLAN" --arg path "$SET" '
    .actions[0] as $set | {
      schema_version:1,ready:true,blockers:[],risks:[],mode:"maintenance",candidate:$revision,
      run_id:"00000000-0000-0000-0000-000000000001",active:{exact:true,legacy:false},
      staged:{directory:$path,manifest:$plan,sha256:("a" * 64)},arch:{available:true,blockers:[],updates:[]},
      packages:{user_managed:[]},restart:"reboot-required",
      actions:[{kind:"arch-upgrade",updates:[]},$set,{kind:"configure",revision:$revision,packages:[]},
        {kind:"activate",revision:$revision},{kind:"verify"}]
    }' -- "$PLAN" > "$PRIVATE/approved.json"
  maintenance_plan_valid "$PRIVATE/approved.json"
  for mutation in '.restart = "none"' '.actions[1].packages |= .[:1]' '.actions[1].manifest_sha256 = "bad"' \
    '.packages.user_managed = [{name:"limine-snapper-sync"}]'; do
    jq "$mutation" -- "$PRIVATE/approved.json" > "$PRIVATE/bad.json"
    run maintenance_plan_valid "$PRIVATE/bad.json"
    [ "$status" -ne 0 ]
  done
}

@test "install rechecks the protected copies immediately before pacman" {
  maintenance_limine_import "$PLAN" "$PRIVATE" "$BUILDER" "$CANDIDATE" false
  printf 'unexpected bytes\n' >> "$PRIVATE/limine/limine-snapper-sync-1.0-1-x86_64.pkg.tar.zst"
  run maintenance_limine_install "$PRIVATE"
  [ "$status" -eq 6 ]
  [ ! -e "$CALLS" ]
}
