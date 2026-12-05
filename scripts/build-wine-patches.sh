#!/usr/bin/env bash
# Build patched Wine DLLs from source matching the installed Wine version, and deploy them
# as per-application *native* overrides (system Wine is never modified).
#   scripts/build-wine-patches.sh            build + deploy
#   SW_DEPLOY_ONLY=1 scripts/...              deploy existing build
# Requires: git, mingw-w64-gcc, gcc, flex, bison.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/scripts/sw-env.sh"
PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
SRC="$(dirname "$PREFIX")/src"
VER="$(wine --version | sed -E 's/^wine-([0-9.]+).*/\1/')"
DIST="$(dirname "$PREFIX")/dlls"
mkdir -p "$SRC" "$DIST"

if [ "${SW_DEPLOY_ONLY:-0}" != 1 ]; then
  if [ ! -d "$SRC/wine/.git" ]; then
    git clone -q --depth 1 --branch "wine-$VER" https://gitlab.winehq.org/wine/wine.git "$SRC/wine"
  fi
  (cd "$SRC/wine" && git checkout -q -- . && for p in "$HERE"/patches/wine/*.patch; do echo "apply $(basename "$p")"; git apply "$p"; done)
  mkdir -p "$SRC/build"
  if [ ! -f "$SRC/build/Makefile" ]; then
    (cd "$SRC/build" && ../wine/configure --enable-archs=i386,x86_64 --disable-tests \
      --without-x --without-freetype --without-wayland --without-vulkan --without-opengl \
      --without-gstreamer --without-pulse --without-alsa --without-cups --without-sane \
      --without-v4l2 --without-usb --without-dbus --without-krb5 --without-gssapi \
      --without-netapi --without-pcap --without-gphoto --without-sdl --without-capi \
      --without-oss --without-udev --without-ffmpeg > configure.log)
  fi
  make -C "$SRC/build" -j"$(nproc)" \
    dlls/wininet/i386-windows/wininet.dll dlls/wininet/x86_64-windows/wininet.dll > "$SRC/build/make.log"
fi

# Copy out and clear the "Wine builtin DLL" marker (DOS stub, offset 0x40), otherwise the
# loader treats the file as builtin and substitutes the unpatched system copy.
for a in i386 x86_64; do
  mkdir -p "$DIST/$a"
  cp "$SRC/build/dlls/wininet/$a-windows/wininet.dll" "$DIST/$a/wininet.dll"
  python3 -I - "$DIST/$a/wininet.dll" <<'EOF'
import sys
p = sys.argv[1]; b = bytearray(open(p, 'rb').read())
sig = b'Wine builtin DLL'
assert b[0x40:0x40+len(sig)] == sig, "builtin marker not at 0x40"
b[0x40:0x60] = b'\0' * 32
open(p, 'wb').write(b)
EOF
done
sha256sum "$DIST"/*/wininet.dll

# Deploy to the Installation Manager (32-bit): app-dir copy + per-exe native override.
deploy_32() {  # $1 = unix dir containing the exes
  local d="$1"; [ -d "$d" ] || return 0
  cp "$DIST/i386/wininet.dll" "$d/wininet.dll"
  for exe in sldIM.exe sldBgDwld.exe startswinstall.exe startswinstallhelper.exe; do
    "$W" wine reg add "HKCU\\Software\\Wine\\AppDefaults\\$exe\\DllOverrides" /v wininet /t REG_SZ /d native,builtin /f >/dev/null
  done
  echo "deployed 32-bit wininet -> $d"
}
for d in "$PREFIX"/drive_c/swdist/*/sldim "$HOME/Downloads/SOLIDWORKS Downloads"/*/sldim; do deploy_32 "$d"; done
"$W" wineserver -k || true
