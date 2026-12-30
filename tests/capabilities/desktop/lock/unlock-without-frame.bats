#!/usr/bin/env bats
# Execute the patched fadeOutAndUnlock against doubles that never draw a frame, as while the outputs are off.
# Supply HYPRLOCK_SOURCE_ARCHIVE on clean clones; no test downloads or package installs.
setup_file() {
  local root="$BATS_TEST_DIRNAME/../../../.."
  local archive="${HYPRLOCK_SOURCE_ARCHIVE:-$root/evidence/lock/quick-fprint-patch/hyprlock-0.9.7.tar.gz}"
  export UNLOCK_TEST_BINARY="$BATS_FILE_TMPDIR/unlock"
  export UNLOCK_TEST_UNAVAILABLE=''
  if [[ ! -f "$archive" ]] || ! command -v g++ > /dev/null; then
    export UNLOCK_TEST_UNAVAILABLE='requires g++ and HYPRLOCK_SOURCE_ARCHIVE (verified hyprlock 0.9.7 tarball)'
    return
  fi
  [ "$(sha256sum "$archive" | cut -d ' ' -f 1)" = 01145790570ffabd31e9b528c517bdccae76f36e72d733f00c2696d9c3bf2c88 ] || return 1
  tar -xzf "$archive" -C "$BATS_FILE_TMPDIR" || return 1
  local source="$BATS_FILE_TMPDIR/hyprlock-0.9.7" patch
  for patch in "$root"/capabilities/desktop/lock/hyprlock/000[1-7]-*.patch; do
    patch --batch --fuzz=0 -d "$source" -Np1 -i "$patch" || return 1
  done
  {
    cat <<'EOF'
#include <cstdio>
#include <cstdlib>
#include <cstring>
namespace Hyprlang { using INT = long; }
static long animations = 0;
struct Config { template <class T> T* getValue(const char* name) { return std::strcmp(name, "animations:enabled") ? nullptr : &animations; } } config, *g_pConfigManager = &config;
struct Logger { template <class... A> void log(A...) {} } sink;
namespace Log { static Logger* logger = &sink; enum { INFO, WARN }; }
static int fades = 0, released = 0, renders = 0;
struct Renderer { void startFadeOut(bool) { ++fades; } } renderer, *g_pRenderer = &renderer;
struct CHyprlock {
    bool m_fadeOutOrTerminate = false;
    struct { bool locked = false; } m_sLockState;
    void releaseSessionLock() { ++released; }
    void renderAllOutputs() { ++renders; }
    void fadeOutAndUnlock();
};
EOF
    sed -n '/^void CHyprlock::fadeOutAndUnlock() {/,/^}/p' "$source/src/core/hyprlock.cpp"
    cat <<'EOF'
int main(int, char** argv) {
    animations = std::atoi(argv[1]);
    CHyprlock lock;
    lock.m_sLockState.locked = std::atoi(argv[2]);
    lock.fadeOutAndUnlock();
    std::printf("released=%d fades=%d renders=%d\n", released, fades, renders);
}
EOF
  } > "$BATS_FILE_TMPDIR/unlock.cpp"
  g++ -std=c++23 "$BATS_FILE_TMPDIR/unlock.cpp" -o "$UNLOCK_TEST_BINARY"
}
setup() { [[ -z "$UNLOCK_TEST_UNAVAILABLE" ]] || skip "$UNLOCK_TEST_UNAVAILABLE"; }

@test "without animations the unlock does not wait for a frame" {
  [ "$("$UNLOCK_TEST_BINARY" 0 1)" = 'released=1 fades=0 renders=0' ]
}

@test "with animations the unlock still waits for the fade out" {
  [ "$("$UNLOCK_TEST_BINARY" 1 1)" = 'released=0 fades=1 renders=1' ]
}

@test "a session that is not locked yet is never released" {
  [ "$("$UNLOCK_TEST_BINARY" 0 0)" = 'released=0 fades=0 renders=0' ]
}
