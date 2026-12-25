#!/usr/bin/env bats
# The one-pass process helper of the resource panel, over a disposable /proc tree.

setup() {
  TEST_DIR="$(mktemp -d)"
  SCRIPT="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/shell/panels/resources/processes"
  PROC="$TEST_DIR/proc"
  PAGE="$(getconf PAGESIZE)"
  mkdir "$PROC"
  printf 'cpu  10 20 30 40 50 60 70 80 900 900\ncpu0 1 1 1 1 1 1 1 1 0 0\n' > "$PROC/stat"
}

teardown() { rm -rf -- "$TEST_DIR"; }

# process <pid> <name> <user ticks> <system ticks> <start> <rss pages>
process() {
  mkdir "$PROC/$1"
  printf '%s (%s) S 1 1 1 0 -1 4194560 1 1 1 1 %s %s 7 7 20 0 1 0 %s 1000 %s 18446744073709551615 1\n' \
    "$1" "$2" "$3" "$4" "$5" "$6" > "$PROC/$1/stat"
}

@test "prints the machine total and one row per process" {
  process 12 init 3 4 55 2
  run bash "$SCRIPT" "$PROC"
  [ "$status" -eq 0 ]
  [ "$output" = $'total\t360\n12\t55\t7\t'"$((2 * PAGE))"$'\tinit' ]
}

@test "names with spaces, parentheses, tabs and line breaks stay in one row" {
  process 1 'a b' 1 1 5 1
  process 2 '(sd-pam)' 1 1 5 1
  process 3 'x) S 9 (y' 1 1 5 1
  process 4 $'t\tab\nline' 1 1 5 1
  run bash "$SCRIPT" "$PROC"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 5 ]
  [ "${lines[1]}" = $'1\t5\t2\t'"$PAGE"$'\ta b' ]
  [ "${lines[2]}" = $'2\t5\t2\t'"$PAGE"$'\t(sd-pam)' ]
  [ "${lines[3]}" = $'3\t5\t2\t'"$PAGE"$'\tx) S 9 (y' ]
  [ "${lines[4]}" = $'4\t5\t2\t'"$PAGE"$'\tt ab line' ]
}

@test "a process that vanishes while being read is skipped" {
  mkdir "$PROC/7"
  process 8 kept 1 1 5 1
  mkdir "$PROC/9"
  : > "$PROC/9/stat"
  run bash "$SCRIPT" "$PROC"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[1]}" == *$'\tkept' ]]
}

@test "without processes only the total is printed" {
  run bash "$SCRIPT" "$PROC"
  [ "$status" -eq 0 ]
  [ "$output" = $'total\t360' ]
}

@test "an unreadable machine total fails" {
  rm "$PROC/stat"
  run bash "$SCRIPT" "$PROC"
  [ "$status" -ne 0 ]
}

@test "the real /proc lists this shell" {
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  grep -qE "^$$"$'\t''[0-9]+'$'\t''[0-9]+'$'\t''[1-9][0-9]*'$'\t' <<< "$output"
}
