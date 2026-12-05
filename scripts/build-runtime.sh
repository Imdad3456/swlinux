#!/usr/bin/env bash
# Build the pinned SOLIDWORKS Wine runtime: wine + wine-staging (all) + patches/wine-staging/* + patches/wine/*,
# installed to $SW_STATE/runtimes/wine-<ver>-sw<rev> (relocatable) and packed as a tarball for release.
#   scripts/build-runtime.sh            build + install + tarball
#   SW_JOBS=8 scripts/build-runtime.sh
# Build deps (Arch): base-devel git mingw-w64-gcc + Wine's usual -devel libs (X11, freetype, gnutls, vulkan, ...).
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
. "$HERE/config/runtime.conf"
STATE="${SW_STATE:-$HOME/.local/share/solidworks-wine}"
SRC="$STATE/src/runtime"; NAME="wine-$WINE_VERSION-sw$RUNTIME_REV"; OUT="$STATE/runtimes/$NAME"
JOBS="${SW_JOBS:-$(nproc)}"
mkdir -p "$SRC" "$STATE/runtimes"; LOG="$SRC/build-$NAME.log"
exec > >(tee "$LOG") 2>&1
echo "== $NAME  ($(date -Is), jobs $JOBS)"

[ -d "$SRC/wine/.git" ] || git clone -q --depth 1 --branch "$WINE_TAG" "$WINE_GIT" "$SRC/wine"
[ -d "$SRC/wine-staging/.git" ] || git clone -q --depth 1 --branch "$STAGING_TAG" "$STAGING_GIT" "$SRC/wine-staging"
cd "$SRC/wine"
git checkout -q -- . && git clean -qfdx
python3 ../wine-staging/staging/patchinstall.py --destdir=. --all >/dev/null
for p in "$HERE"/patches/wine-staging/*.patch "$HERE"/patches/wine/*.patch; do echo "apply $(basename "$p")"; git apply "$p"; done

rm -rf "$SRC/build" && mkdir -p "$SRC/build" && cd "$SRC/build"
# glibc compatibility shim: see tools/glibc-compat/isoc23.c (lets the runtime run on glibc 2.35+)
gcc -O2 -fPIC -std=c11 -c -o isoc23.o "$HERE/tools/glibc-compat/isoc23.c" && ar rcs libisoc23.a isoc23.o
CFLAGS="${CFLAGS:--O2 -g0}" LDFLAGS="${LDFLAGS:-} -Wl,--whole-archive $SRC/build/libisoc23.a -Wl,--no-whole-archive" \
  "$SRC/wine/configure" --prefix="$OUT" --enable-archs=i386,x86_64 --disable-tests > configure.log
grep -E '^configure: (WARNING|error)' configure.log || true
make -j"$JOBS" > make.log 2>&1 || { tail -30 make.log; exit 1; }
rm -rf "$OUT"; make install > install.log 2>&1
strip --strip-unneeded "$OUT"/lib/wine/x86_64-unix/*.so "$OUT"/bin/wineserver 2>/dev/null || true

{ echo "name=$NAME"; echo "built=$(date -Is)"; echo "host=$(. /etc/os-release; echo "$PRETTY_NAME") glibc $(ldd --version | head -1 | awk '{print $NF}')"
  echo "requires_glibc=$(for f in "$OUT"/bin/* "$OUT"/lib/wine/x86_64-unix/*.so; do objdump -T "$f" 2>/dev/null | grep -oE 'GLIBC_[0-9.]+'; done | sort -t. -k2,2n -k3,3n -u | tail -1)"
  echo "wine=$(git -C "$SRC/wine" rev-parse HEAD) ($WINE_TAG)"; echo "staging=$(git -C "$SRC/wine-staging" rev-parse HEAD) ($STAGING_TAG)"
  for p in "$HERE"/patches/wine-staging/*.patch "$HERE"/patches/wine/*.patch; do echo "patch=$(basename "$p") $(sha256sum "$p" | cut -c1-16)"; done
} > "$OUT/BUILDINFO"
cp -r "$HERE/patches" "$OUT/share/sw-patches"     # LGPL: ship the modifications with the binaries
# Wine Gecko (MPL, redistributable) so new prefixes get mshtml without an install dialog. Mono is not bundled:
# the SOLIDWORKS prefix uses Microsoft .NET 4.8 instead.
GECKO="${GECKO_VERSION:-2.47.4}"; mkdir -p "$OUT/share/wine/gecko"
for a in x86 x86_64; do
  f="wine-gecko-$GECKO-$a.msi"
  [ -f "$STATE/src/$f" ] || curl -fsSL -o "$STATE/src/$f" "https://dl.winehq.org/wine/wine-gecko/$GECKO/$f" || echo "warning: could not fetch $f"
  [ -f "$STATE/src/$f" ] && cp "$STATE/src/$f" "$OUT/share/wine/gecko/"
done
# Strip debug info from the PE modules (≈1.7 GB → much smaller release); unix .so were stripped above.
find "$OUT/lib/wine" \( -name '*.dll' -o -name '*.exe' -o -name '*.drv' -o -name '*.sys' -o -name '*.ocx' -o -name '*.cpl' -o -name '*.acm' -o -name '*.ax' -o -name '*.tlb' \) -type f \
  -exec x86_64-w64-mingw32-strip --strip-debug {} + 2>/dev/null || true
"$OUT/bin/wine" --version
mkdir -p "$STATE/dist"; tar -C "$STATE/runtimes" -cJf "$STATE/dist/$NAME-x86_64.tar.xz" "$NAME"
ls -la "$STATE/dist/$NAME-x86_64.tar.xz"
echo "runtime: $OUT"
