#!/usr/bin/env bats
# Execute the patched size and resource ID functions against doubles: every output uses its own scale.
# Supply HYPRLOCK_SOURCE_ARCHIVE on clean clones; no test downloads or package installs.
setup_file() {
  local root="$BATS_TEST_DIRNAME/../../../.."
  local archive="${HYPRLOCK_SOURCE_ARCHIVE:-$root/evidence/lock/quick-fprint-patch/hyprlock-0.9.7.tar.gz}"
  export SIZES_TEST_BINARY="$BATS_FILE_TMPDIR/sizes"
  export SIZES_TEST_UNAVAILABLE=''
  if [[ ! -f "$archive" ]] || ! command -v g++ > /dev/null; then
    export SIZES_TEST_UNAVAILABLE='requires g++ and HYPRLOCK_SOURCE_ARCHIVE (verified hyprlock 0.9.7 tarball)'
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
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <memory>
#include <string>
namespace Hyprlang { using INT = long; }
namespace Hyprutils::Math { struct Vector2D { double x = 0, y = 0; }; }
static long logical = 0;
struct Config { template <class T> T* getValue(const char* name) { return std::strcmp(name, "general:logical_sizes") ? nullptr : &logical; } } config, *g_pConfigManager = &config;
struct Surface { float fractionalScale = 1.0; };
struct COutput { std::unique_ptr<Surface> m_sessionLockSurface; double getWidgetScale() const; };
struct Layout {
    Hyprutils::Math::Vector2D m_vValues;
    struct { bool x = false, y = false; } m_sIsRelative;
EOF
    sed -n '/Vector2D getAbsolute(/,/^    }/p' "$source/src/config/ConfigDataValues.hpp"
    cat <<'EOF'
};
using ResourceID = size_t;
struct Rgb { double r = 0.8, g = 0.8, b = 0.8; };
struct Color { Rgb asRgb() const { return {}; } };
struct CTextResource { struct STextResourceData { std::string text; Color color; size_t fontSize; int align = 0; }; };
struct CAsyncResourceManager { static ResourceID resourceIDForTextRequest(const CTextResource::STextResourceData&); };
EOF
    sed -n '/^static inline ResourceID scopeResourceID/,/^}/p; /::resourceIDForTextRequest(/,/^}/p' "$source/src/renderer/AsyncResourceManager.cpp"
    sed -n '/^double COutput::getWidgetScale/,/^}/p' "$source/src/core/Output.cpp"
    cat <<'EOF'
int main(int, char** argv) {
    if (!std::strcmp(argv[1], "ids")) {
        int shared = 0;
        for (size_t size = 8; size < 64; ++size)
            shared += CAsyncResourceManager::resourceIDForTextRequest({"Enter Password", {}, size}) == CAsyncResourceManager::resourceIDForTextRequest({"Enter Password", {}, size + 1});
        std::printf("shared=%d\n", shared);
        return 0;
    }
    logical = std::atoi(argv[1]);
    COutput output;
    if (std::strcmp(argv[2], "none")) {
        output.m_sessionLockSurface = std::make_unique<Surface>();
        output.m_sessionLockSurface->fractionalScale = std::atof(argv[2]);
    }
    Layout pixels{{378, 57}, {}}, percent{{50, 10}, {true, true}};
    const auto SIZE = pixels.getAbsolute({2000, 1000}, output.getWidgetScale()), PART = percent.getAbsolute({2000, 1000}, output.getWidgetScale());
    std::printf("%.2f %.2f %.0f %.0f\n", SIZE.x, SIZE.y, PART.x, PART.y);
}
EOF
  } > "$BATS_FILE_TMPDIR/sizes.cpp"
  g++ -std=c++23 "$BATS_FILE_TMPDIR/sizes.cpp" -o "$SIZES_TEST_BINARY"
}
setup() { [[ -z "$SIZES_TEST_UNAVAILABLE" ]] || skip "$SIZES_TEST_UNAVAILABLE"; }

@test "logical sizes follow the scale of each output and percentages stay relative" {
  [ "$("$SIZES_TEST_BINARY" 1 1.25)" = '472.50 71.25 1000 100' ]
  [ "$("$SIZES_TEST_BINARY" 1 2)" = '756.00 114.00 1000 100' ]
  [ "$("$SIZES_TEST_BINARY" 1 none)" = '378.00 57.00 1000 100' ]
}

@test "without the option sizes stay in physical pixels" {
  [ "$("$SIZES_TEST_BINARY" 0 2)" = '378.00 57.00 1000 100' ]
}

@test "the same text at close font sizes never shares a texture" {
  [ "$("$SIZES_TEST_BINARY" ids)" = 'shared=0' ]
}
