load builder-support

setup() { builder_setup; }
teardown() { builder_teardown; }

compiled() { tr '\n' ' ' < "${BUILDER_TEST_ROOT}/prebuilt.args"; }
rebuild() { rm -f -- "${BUILDER_TEST_ROOT}/prebuilt.args"; builder_invoke "$@"; }

@test "the ISO build compiles, embeds and records the listed packages before mkarchiso" {
  builder_invoke
  [ "$BUILDER_COMMAND_STATUS" -eq 0 ]
  [ "$(compiled)" = 'reel reel-hyprland-plugin ' ]
  local metadata build_line iso_line
  metadata=$(find "$BUILDER_REPOSITORY_ROOT/dist" -name artifact-metadata.json -print -quit)
  [ "$(jq -r '.prebuilt_packages.manifest_path' -- "$metadata")" = /usr/local/lib/mirroros/packages/prebuilt.tsv ]
  [ "$(jq -r '.prebuilt_packages.packages[1] | "\(.name) \(.version) \(.requires[0])"' -- "$metadata")" = \
    'reel-hyprland-plugin 0.7.0-1 hyprland=0.57.2-5' ]
  build_line=$(grep -n 'mirroros-prebuilt-build build' "$BUILDER_CALL_LOG" | cut -d: -f1)
  iso_line=$(grep -n 'mkarchiso -v' "$BUILDER_CALL_LOG" | cut -d: -f1)
  [ "$build_line" -lt "$iso_line" ]
}

@test "an unchanged package is reused and only a changed one is compiled" {
  builder_invoke
  [ "$BUILDER_COMMAND_STATUS" -eq 0 ]
  rebuild
  [ "$BUILDER_COMMAND_STATUS" -eq 0 ]
  [ ! -e "${BUILDER_TEST_ROOT}/prebuilt.args" ]
  grep -Fq 'reusing prebuilt reel 0.7.0-5' "$BUILDER_STDOUT_PATH"
  export BUILDER_PLUGIN_KEY=5
  rebuild
  [ "$BUILDER_COMMAND_STATUS" -eq 0 ]
  [ "$(compiled)" = 'reel-hyprland-plugin ' ]
}

@test "a damaged cache entry is compiled again and --no-cache compiles everything" {
  local package
  builder_invoke
  package=$(find "$XDG_CACHE_HOME/mirroros/iso-prebuilt/reel" -name '*.pkg.tar.zst')
  printf 'altered\n' >> "$package"
  rebuild
  [ "$BUILDER_COMMAND_STATUS" -eq 0 ]
  [ "$(compiled)" = 'reel ' ]
  [ "$(< "$package")" = 'synthetic package reel' ]
  rebuild --no-cache
  [ "$BUILDER_COMMAND_STATUS" -eq 0 ]
  [ "$(compiled)" = 'reel reel-hyprland-plugin ' ]
}

@test "a failed compilation stops before mkarchiso and caches nothing" {
  export BUILDER_PREBUILT_STATUS=7
  builder_invoke
  [ "$BUILDER_COMMAND_STATUS" -eq 5 ]
  ! grep -Fq 'mkarchiso -v' "$BUILDER_CALL_LOG"
  [ ! -e "$XDG_CACHE_HOME/mirroros/iso-prebuilt" ]
  grep -Fq '"failed_stage": "prebuilt-build"' "$BUILDER_REPOSITORY_ROOT"/evidence/archiso-build/*/execution-result.json
}

@test "every listed recipe exists, requires only its own dependencies, and grants no privilege to the build" {
  local root="$BUILDER_TEST_SOURCE_ROOT" recipe requires requirement
  while read -r recipe requires; do
    [[ -n "$recipe" && "$recipe" != \#* ]] || continue
    [ -f "$root/capabilities/$recipe/PKGBUILD" ]
    for requirement in ${requires//,/ }; do
      bash -c 'source "$1"; [[ " ${depends[*]} " == *" $2 "* ]]' _ "$root/capabilities/$recipe/PKGBUILD" "$requirement"
    done
  done < "$root/image/builder/prebuilt-packages"
  ! grep -Eq 'sudoers|NOPASSWD|SigLevel|--syncdeps |--nodeps|--skippgpcheck|--skipchecksums|--skipinteg' \
    <(grep -v '^#' "$root/image/builder/lib/prebuilt-build.sh")
}

@test "built packages are never tracked by Git" {
  run git -C "$BUILDER_TEST_SOURCE_ROOT" ls-files -- 'image/archiso/airootfs/usr/local/lib/mirroros/packages' '*.pkg.tar.zst'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
