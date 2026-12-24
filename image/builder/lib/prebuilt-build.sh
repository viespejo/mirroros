#!/usr/bin/bash
# Compiles the recipes listed in image/builder/prebuilt-packages. Runs as root inside the verified build container,
# before mkarchiso (see prebuilt.sh). Root only installs signed official packages; makepkg runs as a user without
# sudoers and without --syncdeps.
#
# Usage: prebuilt-build.sh keys CODE_DIR LIST
#          Prints name, version, cache key, recipe digest and required versions per package, tab separated.
#        prebuilt-build.sh build CODE_DIR LIST OUTPUT_DIR NAME...
#          Leaves one <name>-<version>-x86_64.pkg.tar.zst per NAME in OUTPUT_DIR.
set -Eeuo pipefail

BUILD_USER=mirrorosprebuilt
BUILD_ROOT=/var/tmp/mirroros-prebuilt-build

fail() { printf 'prebuilt-build: %s\n' "$1" >&2; exit 1; }

# The recipe is reviewed project code, but it is still only evaluated without privileges.
recipe_dependencies() {
  # shellcheck disable=SC2016 # The child Bash expands its own positional argument.
  runuser -u nobody -- bash -c 'source /dev/stdin; printf "%s\n" "${depends[@]}" "${makedepends[@]}"' < "$1"
}

print_keys() {
  local recipe abi directory name version digest dependencies versions requirement requires key
  while read -r recipe abi; do
    [[ -n "$recipe" && "$recipe" != \#* ]] || continue
    directory="$CODE_DIR/capabilities/$recipe"
    name=$(awk -F= '$1 == "pkgname" { print $2; exit }' "$directory/PKGBUILD")
    [[ "$name" =~ ^[a-z0-9@._+-]+$ ]] || fail "invalid package name in $recipe"
    version=$(cfg_recipe_version "$directory/PKGBUILD") || fail "invalid version in $recipe"
    digest=$(cfg_recipe_digest "$directory/PKGBUILD") || fail "could not hash $recipe"
    dependencies=$(recipe_dependencies "$directory/PKGBUILD")
    # The databases were just refreshed, so these are the versions that the build stage installs.
    # shellcheck disable=SC2086 # Package names contain no blanks.
    versions=$(pacman -Sddp --print-format '%n %v' -- $dependencies gcc | LC_ALL=C sort -u)
    requires=''
    for requirement in ${abi//,/ }; do
      requirement=$(awk -v name="$requirement" '$1 == name { print $1 "=" $2 }' <<< "$versions")
      [[ -n "$requirement" ]] || fail "$recipe requires an exact version of a package that it does not depend on"
      requires+="${requires:+,}$requirement"
    done
    key=$(printf 'mirroros-prebuilt-v1\n%s\n%s\n%s\n' "$(sha256sum < "$0")" "$digest" "$versions" | sha256sum)
    printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$version" "${key%% *}" "$digest" "$requires"
  done < "$LIST"
}

build_packages() {
  local output="$1" recipe name version directory package dependencies file
  shift
  id -u "$BUILD_USER" > /dev/null 2>&1 || useradd --create-home --shell /usr/bin/bash --user-group "$BUILD_USER"
  rm -rf -- "$BUILD_ROOT" "$output"
  install -d -m 0755 -o "$BUILD_USER" -g "$BUILD_USER" -- "$BUILD_ROOT"
  install -d -m 0755 -- "$output"
  while read -r recipe _; do
    [[ -n "$recipe" && "$recipe" != \#* ]] || continue
    directory="$CODE_DIR/capabilities/$recipe"
    name=$(awk -F= '$1 == "pkgname" { print $2; exit }' "$directory/PKGBUILD")
    [[ " $* " == *" $name "* ]] || continue
    version=$(cfg_recipe_version "$directory/PKGBUILD")
    package="$name-$version-x86_64.pkg.tar.zst"
    dependencies=$(recipe_dependencies "$directory/PKGBUILD")
    # shellcheck disable=SC2086 # Package names contain no blanks.
    pacman -S --needed --noconfirm -- base-devel $dependencies
    install -d -m 0755 -o "$BUILD_USER" -g "$BUILD_USER" -- "$BUILD_ROOT/$name" "$BUILD_ROOT/$name/out"
    install -m 0644 -- "$directory/PKGBUILD" "$BUILD_ROOT/$name/PKGBUILD"
    for file in "$directory"/*.patch "$directory"/*.install; do
      [[ ! -f "$file" ]] || install -m 0644 -- "$file" "$BUILD_ROOT/$name/"
    done
    (cd -- "$BUILD_ROOT/$name" && runuser -u "$BUILD_USER" -- env -i HOME="/home/$BUILD_USER" PATH=/usr/bin LANG=C.UTF-8 \
      PKGDEST="$BUILD_ROOT/$name/out" makepkg --noconfirm --nocolor)
    [[ -f "$BUILD_ROOT/$name/out/$package" && ! -L "$BUILD_ROOT/$name/out/$package" ]] ||
      fail "$name did not produce $package"
    [[ "$(pacman -Qp -- "$BUILD_ROOT/$name/out/$package")" == "$name $version" ]] || fail "$package has another identity"
    install -m 0644 -- "$BUILD_ROOT/$name/out/$package" "$output/$package"
  done < "$LIST"
}

mode="${1:?}" CODE_DIR="${2:?}" LIST="${3:?}"
shift 3
(( EUID == 0 )) || fail 'must run as root to install build dependencies'
# shellcheck source=capabilities/lib/packages.sh
source "$CODE_DIR/capabilities/lib/packages.sh"
case "$mode" in
  keys) print_keys ;;
  build) build_packages "$@" ;;
  *) fail 'unknown mode' ;;
esac
