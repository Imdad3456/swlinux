#!/usr/bin/env bash
# Inspect the live SOLIDWORKS environment and print a Markdown report (no secrets: serial values are never read).
#   scripts/audit.sh > docs/AUDIT.md
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
STATE="${SW_STATE:-$HOME/.local/share/solidworks-wine}"
W="$HERE/scripts/sw-env.sh"; PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
q() { "$W" wine reg query "$@" 2>/dev/null | tr -d '\r'; }

echo "# Environment audit — $(date -Is)"
echo; echo "## Host"
echo '```'
grep -E '^PRETTY_NAME=' /etc/os-release; uname -r
echo "session: ${XDG_SESSION_TYPE:-?} / ${XDG_CURRENT_DESKTOP:-?}"
lspci -nn | grep -Ei 'vga|3d|display' | sed 's/^/gpu: /'
glxinfo -B 2>/dev/null | grep -E 'OpenGL renderer|core profile version' | sed 's/^ */gl: /'
echo "ntsync device: $([ -e /dev/ntsync ] && echo present || echo absent)"
echo '```'

echo; echo "## Wine runtime"
echo '```'
"$W" bash -c 'echo "wine binary: $(command -v wine)"; wine --version'
[ -L "$STATE/runtime-current" ] && echo "pinned runtime: $(readlink "$STATE/runtime-current")"
echo "prefix: $PREFIX ($(du -sh "$PREFIX" 2>/dev/null | cut -f1))"
echo '```'
echo; echo "Wrapper behaviour (\`scripts/sw-env.sh\`):"
grep -E '^(export|exec bwrap)|--bind|--ro-bind' "$W" | sed 's/^/- `/; s/$/`/'

echo; echo "## Wine source patches"
for p in "$HERE"/patches/wine/*.patch "$HERE"/patches/wine-staging/*.patch; do
  [ -f "$p" ] && echo "- \`${p#$HERE/}\` — $(sed -n 's/^Subject: \[PATCH\] //p' "$p" | head -1)"
done

echo; echo "## Patched files deployed into the prefix / runtime"
echo '```'
for f in "$STATE"/dlls/*/*.dll "$STATE"/so/*.so; do [ -f "$f" ] && echo "$(sha256sum "$f" | cut -c1-16)  ${f#$STATE/}"; done
find "$PREFIX/drive_c" -name '*.wine-orig' 2>/dev/null | sed "s|$PREFIX/drive_c/|C:/|; s|^|replaced: |"
echo '```'

echo; echo "## DLL overrides"
echo '```'
q 'HKCU\Software\Wine\DllOverrides' | grep REG_SZ | sed 's/^ */global  /'
q 'HKCU\Software\Wine\AppDefaults' /s | awk '/AppDefaults\\/{k=$0; sub(/.*AppDefaults\\/,"",k)} /REG_SZ|REG_DWORD/{print k"  "$0}' | sed 's/  */ /g'
echo '```'

echo; echo "## Registry modifications made by this project"
echo '```'
for k in 'HKCU\Software\Wine\X11 Driver' 'HKCU\Software\Wine\WineDbg' 'HKCU\Software\Wine\Fonts\Replacements' \
         'HKLM\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments' \
         'HKCU\Software\SolidWorks\SOLIDWORKS 2026\Performance' 'HKCU\Software\Microsoft\Avalon.Graphics' \
         'HKLM\Software\Microsoft\Windows NT\CurrentVersion' ; do
  echo "[$k]"; q "$k" | grep -E 'REG_' | grep -viE 'ProductId|DigitalProductId|RegisteredOwner|RegisteredOrganization|InstallDate' | sed 's/^ */  /' | head -12
done
echo "[HKLM\\Software\\SolidWorks\\AddIns] (entries)"; q 'HKLM\Software\SolidWorks\AddIns' /s /v Title | grep Title | sed 's/^ */  /'
echo "[edgeupdate services] $(q 'HKLM\System\CurrentControlSet\Services\edgeupdate' /v Start | grep -o '0x[0-9]*')"
echo "[serial] $(q 'HKLM\Software\SolidWorks\Licenses\Serial Numbers' | grep -c REG_SZ) value(s) present (not read)"
echo '```'

echo; echo "## winetricks verbs"
echo '```'; tr '\n' ' ' < "$PREFIX/winetricks.log" 2>/dev/null; echo; echo '```'

echo; echo "## Installed products"
echo '```'
q 'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall' /s /v DisplayName | grep DisplayName | sed 's/ *DisplayName *REG_SZ */- /' | sort -u
echo '```'
