#!/usr/bin/env bats
# mirroros-launch with a uwsm double, and the rule that every application opens through it (ADR 0057).

setup() {
  root="$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)"
  launch="$root/capabilities/desktop/terminal/mirroros-launch"
  mkdir "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/bash\ncat /proc/self/oom_score_adj\nprintf "<%%s>\\n" "$@"\nexit 7\n' > "$BATS_TEST_TMPDIR/bin/uwsm"
  chmod 0755 "$BATS_TEST_TMPDIR/bin/uwsm"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "an application gets 200, its arguments unchanged and its own status" {
  run bash "$launch" -t service -- foot -e 'a  b' ''
  [ "$status" -eq 7 ]
  [ "$output" = $'200\n<app>\n<-t>\n<service>\n<-->\n<foot>\n<-e>\n<a  b>\n<>' ]
}

@test "a higher adjustment is kept" {
  run bash -c 'printf "300\n" > /proc/self/oom_score_adj && exec bash "$1" -- foot' _ "$launch"
  [ "$status" -eq 7 ]
  [ "${lines[0]}" = 300 ]
}

# A direct `uwsm app` started by Hyprland or the shell inherits their lower OOM score, so low memory could close the
# session instead of the application. Use mirroros-launch. An exception needs a reason here.
@test "nothing opens applications with uwsm directly" {
  local found
  found="$(cd "$root" && grep -rnIE "uwsm[\"']?,? *[\"']?app\b|uwsm-(app|terminal)" capabilities targets operations install \
    --include='*' --exclude='*.md' | cut -d: -f1 | sort | uniq -c | awk '{ print $1, $2 }')"
  # The launcher itself, twice, and a comment about the terminal list that uwsm reads.
  [ "$found" = '1 capabilities/desktop/terminal/check-terminal-list
2 capabilities/desktop/terminal/mirroros-launch' ]
  # The maintenance skill asks for a service: the user manager starts it with 200.
  found="$(cd "$root" && grep -rhE 'uwsm(-| )app' capabilities --include=SKILL.md)"
  [ "$found" = 'uwsm app -t service -- foot -- sudo -- "$runner" apply --plan "$plan_path" --sha256 "$plan_sha256"' ]
}
