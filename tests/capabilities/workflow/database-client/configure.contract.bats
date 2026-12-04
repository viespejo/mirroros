#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)"
  export STEP_DIR="$ROOT/capabilities/workflow/database-client"
  export CONFIGURE_CONTEXT=target
  source "$ROOT/capabilities/lib/files.sh"
  export -f cfg_managed

  cfg_exec() {
    case "$*" in
      'env LC_ALL=C ldd /opt/heidisql/heidisql'|'env LC_ALL=C ldd -r /usr/lib/qt6/plugins/'*) printf 'resolved\n' ;;
      *) return 1 ;;
    esac
  }
  cfg_packages_ensure() { printf 'official %s\n' "$1"; }
  cfg_recipe_version() { printf '0.0-0\n'; }
  cfg_source_record() { printf 'source %s\n' "$1"; }
  cfg_tracked_file() { cfg_managed "$1" && printf 'publish %s %s\n' "$2" "$3"; }
  cfg_local_package_ensure() {
    case "$1" in
      heidisql-qt6-bin) grep -q '^heidisql_desktop=' "$3" ;;
      *) return 1 ;;
    esac || return 1
    printf 'install %s\n' "$1"
  }
  cfg_local_package_present() { printf 'verify package %s\n' "$1"; }
  cfg_tracked_file_present() { printf 'verify file %s\n' "$1"; }
  cfg_packages_present() { [[ -f "$1" ]]; }
  cfg_require() { "$@"; }
  export -f cfg_exec cfg_packages_ensure cfg_recipe_version cfg_source_record cfg_tracked_file \
    cfg_local_package_ensure cfg_local_package_present cfg_tracked_file_present cfg_packages_present cfg_require
}

@test 'configure uses official qt6ct and tracks the default and launcher in both contexts' {
  for CONFIGURE_CONTEXT in target installed; do
    run bash "$STEP_DIR/apply"
    [ "$status" -eq 0 ]
    [[ "$output" == *"official $STEP_DIR/packages"* ]]
    grep -Fx 'qt6ct extra' "$STEP_DIR/packages"
    [[ "$output" != *'install qt6ct'* ]]
    [[ "$output" == *'publish /usr/share/mirroros/heidisql/qt6ct.conf 0644'* ]]
    [[ "$output" == *'install heidisql-qt6-bin'* ]]
    [[ "$output" == *'publish /usr/lib/mirroros/heidisql/launch 0755'* ]]
    [[ "$output" == *'publish /usr/lib/mirroros/heidisql/seed-fonts 0644'* ]]
  done
}
