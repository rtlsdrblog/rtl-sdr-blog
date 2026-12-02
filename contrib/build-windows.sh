#!/usr/bin/env bash
# Build 32-bit (x86) and 64-bit (x64) Windows binaries of librtlsdr + tools.
#
# Requires MSYS2 at C:/msys64 with:
#   ucrt64 : gcc, ninja, pkg-config, libusb   (pacman -S mingw-w64-ucrt-x86_64-{toolchain,ninja,pkgconf,libusb})
#   mingw32: gcc, ninja, pkg-config           (pacman -S mingw-w64-i686-{toolchain,ninja,pkgconf})
# MSYS2 no longer packages libusb for i686, so the official libusb release
# (MinGW32 static lib) is downloaded into C:/msys64/opt/libusb-<ver>-i686 on
# first run (CMake rejects dependency include paths inside the source tree).
# Also needs a standalone CMake (C:/Program Files/CMake) and 7-Zip.
#
# Output: dist/x86 and dist/x64 (bin/, lib/, include/). Every binary is
# statically linked against libusb, libgcc and winpthread, so it depends only
# on system DLLs.
#
# Usage: contrib/build-windows.sh [x86|x64|all]   (default: all)

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MSYS="/c/msys64"
CMAKE="/c/Program Files/CMake/bin/cmake.exe"
SEVENZIP="/c/Program Files/7-Zip/7z.exe"
LIBUSB_VER="1.0.30"
LIBUSB_X86="$MSYS/opt/libusb-$LIBUSB_VER-i686"

configure_and_build() {
    local arch="$1" env="$2" builddir="$3"
    shift 3
    echo "=== $arch: $builddir ($env)"
    (
        export PATH="$MSYS/$env/bin:$PATH"
        "$CMAKE" -S "$ROOT" -B "$builddir" -G Ninja \
            -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_C_COMPILER="$MSYS/$env/bin/gcc.exe" \
            -DCMAKE_MAKE_PROGRAM="$MSYS/$env/bin/ninja.exe" \
            -DPKG_CONFIG_EXECUTABLE="$MSYS/$env/bin/pkg-config.exe" \
            -DCMAKE_C_FLAGS="-std=gnu17" \
            -DCMAKE_EXE_LINKER_FLAGS="-static" \
            -DCMAKE_SHARED_LINKER_FLAGS="-static" \
            -DCMAKE_INSTALL_PREFIX="$ROOT/dist/$arch" \
            "$@"
        "$CMAKE" --build "$builddir"
        rm -rf "$ROOT/dist/$arch"
        "$CMAKE" --install "$builddir"
    )
}

fetch_libusb_x86() {
    local prefix="$LIBUSB_X86" dl
    if [ -f "$prefix/lib/libusb-1.0.a" ]; then return; fi
    dl="$(mktemp -d)"
    curl -sSLf -o "$dl/libusb-$LIBUSB_VER.7z" \
        "https://github.com/libusb/libusb/releases/download/v$LIBUSB_VER/libusb-$LIBUSB_VER.7z"
    "$SEVENZIP" x -y -o"$dl/x" "$dl/libusb-$LIBUSB_VER.7z" >/dev/null
    mkdir -p "$prefix/lib/pkgconfig" "$prefix/include/libusb-1.0"
    # static lib only, so librtlsdr.dll does not depend on libusb-1.0.dll
    cp "$dl/x/MinGW32/static/libusb-1.0.a" "$prefix/lib/"
    cp "$dl/x/include/libusb.h" "$prefix/include/libusb-1.0/"
    cat > "$prefix/lib/pkgconfig/libusb-1.0.pc" <<EOF
prefix=$(cygpath -m "$prefix")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: libusb-1.0
Description: C API for USB device access from Linux, Mac OS X, Windows, OpenBSD/NetBSD and Solaris userspace
Version: $LIBUSB_VER
Libs: -L\${libdir} -lusb-1.0
Cflags: -I\${includedir}/libusb-1.0
EOF
    rm -rf "$dl"
}

target="${1:-all}"

if [ "$target" = all ] || [ "$target" = x86 ]; then
    fetch_libusb_x86
    PKG_CONFIG_PATH="$(cygpath -m "$LIBUSB_X86/lib/pkgconfig")" \
    PKG_CONFIG_LIBDIR="$(cygpath -m "$LIBUSB_X86/lib/pkgconfig")" \
    LIBRARY_PATH="$(cygpath -m "$LIBUSB_X86/lib")" \
        configure_and_build x86 mingw32 "$ROOT/build32"
fi

if [ "$target" = all ] || [ "$target" = x64 ]; then
    configure_and_build x64 ucrt64 "$ROOT/build"
fi

for arch in x86 x64; do
    [ -d "$ROOT/dist/$arch/bin" ] || continue
    echo "=== dist/$arch"
    for f in "$ROOT/dist/$arch/bin/"*.dll "$ROOT/dist/$arch/bin/rtl_test.exe"; do
        printf '  %-16s %s | deps: %s\n' "$(basename "$f")" \
            "$(file -b "$f" | cut -d, -f1)" \
            "$("$MSYS/ucrt64/bin/objdump.exe" -p "$f" | sed -n 's/.*DLL Name: //p' | grep -vi '^api-ms-win\|^kernel32\|^msvcrt\|^ws2_32\|^advapi32\|^user32' | tr '\n' ' ')"
    done
done
