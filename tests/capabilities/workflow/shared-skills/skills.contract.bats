#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

setup() {
  step="$BATS_TEST_DIRNAME/../../../../capabilities/workflow/shared-skills"
  export HOME="$BATS_TEST_TMPDIR/home with spaces"
  unset XDG_DATA_HOME PI_CODING_AGENT_DIR
  export SKILLS_TEST_LOG="$BATS_TEST_TMPDIR/fetches"
  export SKILLS_TEST_PINS="$step/external-skills"
  export SKILLS_TEST_DECLARATION="$BATS_TEST_TMPDIR/external-skills"
  cp "$SKILLS_TEST_PINS" "$SKILLS_TEST_DECLARATION"
  local node_bin="$HOME/.nvm/versions/node/v24.15.0/bin"
  mkdir -p "$node_bin"
  ln -s "$(command -v node)" "$node_bin/node"
  store="$HOME/.local/share/mirroros/skills"
  : > "$SKILLS_TEST_LOG"

  cat > "$node_bin/git" <<'EOF'
#!/usr/bin/bash
set -eu
if [[ "$1" == init ]]; then mkdir -p -- "$3"; exit; fi
[[ "$1 $2 $3" == '-c core.hooksPath=/dev/null -C' ]]
directory=$4
shift 4
case "$1" in
  fetch)
    [[ "$2 $3" == '--quiet --depth=1' ]]
    printf '%s %s\n' "$4" "$5" >> "$SKILLS_TEST_LOG"
    grep -qF "$4 $5 " "$SKILLS_TEST_DECLARATION"
    printf '%s\n' "$5" > "$directory/commit"
    echo license > "$directory/LICENSE"
    while read -r url commit subdir names; do
      [[ "$url $commit" == "$4 $5" ]] || continue
      for name in $names; do
        if [[ "$names" == "$name" ]]; then path="$directory/$subdir"; else path="$directory/$subdir/$name"; fi
        mkdir -p "$path"
        printf -- '---\nname: %s\ndescription: Test external skill.\n---\n' "$name" > "$path/SKILL.md"
      done
    done < "$SKILLS_TEST_DECLARATION"
    ;;
  checkout) [[ "$2 $3 $4" == "--quiet --detach $(< "$directory/commit")" ]] ;;
  rev-parse)
    [[ "$2" == HEAD ]]
    if [[ ${SKILLS_TEST_BAD_COMMIT:-} == yes ]]; then printf '%040d\n' 0; else cat "$directory/commit"; fi ;;
  *) exit 1 ;;
esac
EOF
  cat > "$node_bin/npx" <<'EOF'
#!/usr/bin/bash
set -eu
[[ "$1 $2 $3 $4" == '--yes --package=skills@1.7.2 skills add' ]]
[[ "$NPM_CONFIG_IGNORE_SCRIPTS" == true ]]
[[ "$6" == --skill ]]
source=$5
shift 6
mkdir -p .agents/skills
while [[ "$1" != --agent ]]; do
  if [[ -f "$source/SKILL.md" ]]; then cp -r "$source" ".agents/skills/$1"
  else cp -r "$source/$1" ".agents/skills/$1"; fi
  shift
done
[[ "$*" == '--agent pi --copy --yes' ]]
EOF
  chmod +x "$node_bin/git" "$node_bin/npx"
}

apply_skills() {
  local owned=${1:-$step/skills} payload
  payload=$(tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 -C "$owned" -cf - . | gzip -n | base64 -w0)
  bash "$step/init-skills" apply v24.15.0 "$payload" "$(base64 -w0 < "$SKILLS_TEST_DECLARATION")" \
    "$(base64 -w0 < "$step/manual-skill.mjs")"
}

@test 'verified pins publish the complete skill store, while unchanged inputs do not fetch' {
  run --separate-stderr apply_skills
  [ "$status" -eq 0 ]
  [[ "$output" == 'changed initialized'* ]]
  diff -u <(cut -d' ' -f1,2 "$SKILLS_TEST_PINS") "$SKILLS_TEST_LOG"
  grep -qx 'disable-model-invocation: true' "$store/teach/SKILL.md"
  [ -f "$store/teach/LICENSE" ]
  cmp "$store/mirroros-maintenance/SKILL.md" "$step/skills/mirroros-maintenance/SKILL.md"
  bash "$step/init-skills" check
  : > "$SKILLS_TEST_LOG"
  run apply_skills
  [ "$status" -eq 0 ]
  [ "$output" = 'unchanged preserved' ]
  [ ! -s "$SKILLS_TEST_LOG" ]
}

@test 'maintenance launches Foot as a service and treats a launcher timeout as uncertain' {
  apply_skills
  local skill="$store/mirroros-maintenance/SKILL.md"
  grep -Fxq 'tmux new-window -t "$(tmux display-message -p '\''#{session_id}'\'')" -n maintenance \' "$skill"
  grep -Fxq 'uwsm app -t service -- foot -- sudo -- "$runner" apply --plan "$plan_path" --sha256 "$plan_sha256"' "$skill"
  ! grep -Fq 'uwsm app -- foot' "$skill"
  grep -Fq 'A launcher timeout does not establish that apply failed to start.' "$skill"
  grep -Fq 'check the terminal and recovery state; do not launch apply a second time.' "$skill"
  grep -Fq 'After launch, check `maintenance recover --run RUN-ID`' "$skill"
  grep -Fq 'do not enter a blocking wait' "$skill"
  grep -Fq 'Only with a recorded open step, run one unprivileged `maintenance wait --run RUN-ID`' "$skill"
}

@test 'maintenance delegates documented blockers without treating review as apply' {
  apply_skills
  local skill="$store/mirroros-maintenance/SKILL.md"
  grep -Fq 'read `docs/procedures/maintenance.md` and its linked contracts' "$skill"
  grep -Fq 'explicitly offer that review as the next step' "$skill"
  grep -Fq 'the review authorizes no installation' "$skill"
  grep -Fq 'If there is no documented review path, report the blocker and stop.' "$skill"
  grep -Fq 'inventory the required inputs and tools yourself' "$skill"
  grep -Fq 'A review-only result is not an executable plan.' "$skill"
  grep -Fq 'requires separate approval of its exact scope and command' "$skill"
}

@test 'changed owned content or external pins refresh the store without replacing its consumers' {
  apply_skills
  mkdir -p "$HOME/.pi/agent/skills"
  local link="$HOME/.pi/agent/skills/mirroros-maintenance" owned="$BATS_TEST_TMPDIR/owned"
  ln -s "$store/mirroros-maintenance" "$link"
  cp -r "$step/skills" "$owned"
  printf '\nTest revision.\n' >> "$owned/mirroros-maintenance/SKILL.md"
  local original=$(stat -c %i "$store")
  run --separate-stderr apply_skills "$owned"
  [ "$status" -eq 0 ]
  [[ "$output" == 'changed refreshed'* ]]
  [ "$(stat -c %i "$store")" != "$original" ]
  [ "$(readlink "$link")" = "$store/mirroros-maintenance" ]
  grep -qx 'Test revision.' "$link/SKILL.md"

  local pin=0123456789abcdef0123456789abcdef01234567
  awk -v pin="$pin" 'NR == 1 { $2 = pin } { print }' "$SKILLS_TEST_PINS" > "$SKILLS_TEST_DECLARATION"
  run --separate-stderr apply_skills "$owned"
  [ "$status" -eq 0 ]
  [[ "$output" == 'changed refreshed'* ]]
  [[ "$output" == *"declared $pin"* ]]
}

@test 'a mismatched checked-out commit leaves the previous store active' {
  apply_skills
  local original=$(stat -c %i "$store")
  local owned="$BATS_TEST_TMPDIR/owned"
  cp -r "$step/skills" "$owned"
  printf '\nUnpublished revision.\n' >> "$owned/mirroros-maintenance/SKILL.md"
  export SKILLS_TEST_BAD_COMMIT=yes
  run apply_skills "$owned"
  [ "$status" -eq 4 ]
  [[ "$output" == *'did not check out'* ]]
  [ "$(stat -c %i "$store")" = "$original" ]
  cmp "$store/mirroros-maintenance/SKILL.md" "$step/skills/mirroros-maintenance/SKILL.md"
}

@test 'a legacy store refreshes and an existing Pi config gets only a one-time link recommendation' {
  local name
  for name in aikido-mcp archify atlassian-mcp show-me teach wait-what; do
    mkdir -p "$store/$name"
    touch "$store/$name/SKILL.md"
  done
  mkdir -p "$HOME/.pi/agent"
  printf 'user data\n' > "$HOME/.pi/agent/settings.json"
  run --separate-stderr apply_skills
  [ "$status" -eq 0 ]
  [[ "$output" == 'changed refreshed'* ]]
  [ "$(< "$HOME/.pi/agent/settings.json")" = 'user data' ]
  [ ! -e "$HOME/.pi/agent/skills" ]
  local command=${stderr##*run: }
  [[ "$command" == 'mkdir -p -- '* ]]
  bash -c "$command"
  [ "$(readlink "$HOME/.pi/agent/skills/mirroros-maintenance")" = "$store/mirroros-maintenance" ]
  run apply_skills
  [ "$output" = 'unchanged preserved' ]
}

@test 'unrecognized stores are preserved without downloads' {
  mkdir -p "$store"
  touch "$store/user-owned"
  run apply_skills
  [ "$status" -eq 4 ]
  [ -f "$store/user-owned" ]
  [ ! -s "$SKILLS_TEST_LOG" ]
}
