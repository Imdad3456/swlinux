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
    dlls/wininet/i386-windows/wininet.dll dlls/wininet/x86_64-windows/wininet.dll \
    dlls/comctl32_v6/x86_64-windows/comctl32_v6.dll \
    dlls/msi/i386-windows/msi.dll dlls/msi/x86_64-windows/msi.dll \
    dlls/msado15/x86_64-windows/msado15.dll dlls/msdasql/x86_64-windows/msdasql.dll > "$SRC/build/make.log"
fi

# Unix-side libraries (win32u.so) must match the installed wine-staging build exactly, so they are
# built from wine + the wine-staging patch set + patches/wine-staging/*, and bind-mounted by sw-env.sh.
if [ "${SW_DEPLOY_ONLY:-0}" != 1 ] && ls "$HERE"/patches/wine-staging/*.patch >/dev/null 2>&1; then
  wine --version | grep -q Staging || { echo "system Wine is not wine-staging; skipping unix patches" >&2; }
  [ -d "$SRC/wine-staging/.git" ] || git clone -q --depth 1 --branch "v$VER" https://gitlab.winehq.org/wine/wine-staging.git "$SRC/wine-staging"
  if [ ! -d "$SRC/wine-stg" ]; then
    git -C "$SRC/wine" worktree add -q --detach ../wine-stg HEAD
    (cd "$SRC/wine-stg" && git checkout -q -- . && python3 ../wine-staging/staging/patchinstall.py --destdir=. --all >/dev/null \
      && git add -A >/dev/null && git -c user.name=build -c user.email=build@localhost commit -q -m "wine-staging v$VER")
  fi
  (cd "$SRC/wine-stg" && git checkout -q -- . && for p in "$HERE"/patches/wine-staging/*.patch; do echo "apply (staging) $(basename "$p")"; git apply "$p"; done)
  mkdir -p "$SRC/build-stg"
  [ -f "$SRC/build-stg/Makefile" ] || (cd "$SRC/build-stg" && ../wine-stg/configure --enable-archs=i386,x86_64 --disable-tests > configure.log)
  make -C "$SRC/build-stg" -j"$(nproc)" dlls/win32u/win32u.so > "$SRC/build-stg/make.log"
  mkdir -p "$(dirname "$PREFIX")/so"
  SO="$(dirname "$PREFIX")/so/win32u.so"
  strip -o "$SO" "$SRC/build-stg/dlls/win32u/win32u.so"
  diff <(nm -D --defined-only /usr/lib/wine/x86_64-unix/win32u.so | awk '{print $3}' | sort) \
       <(nm -D --defined-only "$SO" | awk '{print $3}' | sort) >/dev/null || { echo "win32u.so exports differ from system; not using it" >&2; rm -f "$SO"; }
  [ -f "$SO" ] && sha256sum /usr/lib/wine/x86_64-unix/win32u.so | cut -d' ' -f1 > "$SO.base-sha256" && echo "built patched win32u.so (bind-mounted by sw-env.sh)"
fi

# Copy out and clear the "Wine builtin DLL" marker (DOS stub, offset 0x40), otherwise the
# loader treats the file as builtin and substitutes the unpatched system copy.
unbuiltin() {
  python3 -I - "$1" <<'EOF'
import sys
p = sys.argv[1]; b = bytearray(open(p, 'rb').read())
sig = b'Wine builtin DLL'
assert b[0x40:0x40+len(sig)] == sig, "builtin marker not at 0x40"
b[0x40:0x60] = b'\0' * 32
open(p, 'wb').write(b)
EOF
}
for a in i386 x86_64; do
  mkdir -p "$DIST/$a"
  cp "$SRC/build/dlls/wininet/$a-windows/wininet.dll" "$DIST/$a/wininet.dll"; unbuiltin "$DIST/$a/wininet.dll"
done
cp "$SRC/build/dlls/comctl32_v6/x86_64-windows/comctl32_v6.dll" "$DIST/x86_64/comctl32_v6.dll"; unbuiltin "$DIST/x86_64/comctl32_v6.dll"
for a in i386 x86_64; do cp "$SRC/build/dlls/msi/$a-windows/msi.dll" "$DIST/$a/msi.dll"; unbuiltin "$DIST/$a/msi.dll"; done
for m in msado15 msdasql; do cp "$SRC/build/dlls/$m/x86_64-windows/$m.dll" "$DIST/x86_64/$m.dll"; unbuiltin "$DIST/x86_64/$m.dll"; done
sha256sum "$DIST"/*/*.dll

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

# comctl32 v6 (HDM_LAYOUT NULL fix) for SOLIDWORKS: v6 is loaded through the activation context
# from winsxs, so replace the prefix's winsxs copy (original kept as .wine-orig) and prefer native
# for SLDWORKS.exe only. Other programs still get Wine's builtin (the loader ignores a non-builtin
# winsxs file when builtin is preferred).
SXS="$(ls -d "$PREFIX"/drive_c/windows/winsxs/amd64_microsoft.windows.common-controls_6595b64144ccf1df_6.0.*_none_deadbeef | head -1)"
if [ -n "$SXS" ]; then
  [ -f "$SXS/comctl32.dll.wine-orig" ] || cp "$SXS/comctl32.dll" "$SXS/comctl32.dll.wine-orig"
  cp "$DIST/x86_64/comctl32_v6.dll" "$SXS/comctl32.dll"
  "$W" wine reg add 'HKCU\Software\Wine\AppDefaults\SLDWORKS.exe\DllOverrides' /v comctl32 /t REG_SZ /d native,builtin /f >/dev/null
  echo "deployed 64-bit comctl32 v6 -> $SXS (SLDWORKS.exe only)"
fi
# msi.dll (0003: version-field saturation, unsigned Upgrade compare) for msiexec.exe only: replace the prefix's
# placeholder copies (originals kept as .wine-orig); other programs still load Wine's builtin msi.dll.
for pair in "x86_64:system32" "i386:syswow64"; do
  a="${pair%%:*}"; d="$PREFIX/drive_c/windows/${pair##*:}"
  [ -f "$d/msi.dll.wine-orig" ] || cp "$d/msi.dll" "$d/msi.dll.wine-orig"
  cp "$DIST/$a/msi.dll" "$d/msi.dll"
done
"$W" wine reg add 'HKCU\Software\Wine\AppDefaults\msiexec.exe\DllOverrides' /v msi /t REG_SZ /d native,builtin /f >/dev/null
echo "deployed msi.dll (32+64-bit) for msiexec.exe only"
# ADO/MSDASQL (0004, 0005: Open("") uses ConnectionString; no "DSN=(null)") for SOLIDWORKS CAM's database.
# 64-bit only (CAM's ADO runs in SLDWORKS.exe). cscript.exe gets it for tests/odbc/adotest.vbs.
for pair in "msado15:Common Files/System/ADO" "msdasql:Common Files/System/OLE DB"; do
  m="${pair%%:*}"; d="$PREFIX/drive_c/Program Files/${pair#*:}"
  [ -f "$d/$m.dll.wine-orig" ] || cp "$d/$m.dll" "$d/$m.dll.wine-orig"
  cp "$DIST/x86_64/$m.dll" "$d/$m.dll"
  for exe in SLDWORKS.exe cscript.exe; do
    "$W" wine reg add "HKCU\\Software\\Wine\\AppDefaults\\$exe\\DllOverrides" /v "$m" /t REG_SZ /d native,builtin /f >/dev/null
  done
done
echo "deployed msado15 + msdasql (64-bit) for SLDWORKS.exe, cscript.exe"
"$W" wineserver -k || true
