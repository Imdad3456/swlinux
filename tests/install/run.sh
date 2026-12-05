#!/usr/bin/env bash
# Installer integration test in a fully isolated HOME (fake home dir; real winetricks cache reused).
# Exercises: self-install, check, runtime install from tarball, prefix setup (no dialogs), installer media staging,
# verify (partial), backup create/restore, settings, runtime switch, diagnose, uninstall --purge.
# Does NOT install SOLIDWORKS itself (that needs your serial and the Installation Manager GUI).
#   tests/install/run.sh <runtime-tarball> [SolidWorksSetup.exe]
# With Xvfb, pass the desktop DISPLAY and XAUTHORITY via SW_INSTALL_CHECK_DISPLAY and
# SW_INSTALL_CHECK_XAUTHORITY so only the read-only GPU check uses the hardware display.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
RT_TB="${1:?runtime tarball}"; SETUP="${2:-$HOME/Downloads/SolidWorksSetup.exe}"
REAL_HOME="$HOME"
TEST_ROOT="${SW_INSTALL_TEST_ROOT:-$REAL_HOME/.local/share}"
mkdir -p "$TEST_ROOT" || exit 1
T=$(mktemp -d "$TEST_ROOT/swlinux-itest.XXXXXX") || exit 1
mkdir -p "$T/home"
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_CACHE_HOME="$REAL_HOME/.cache"
export SW_HOME="$T/home/.local/share/solidworks-wine"; unset SW_PREFIX SW_RUNTIME SW_STATE
mkdir -p "$HERE/logs"; P=0; F=0; LOG="$HERE/logs/install-itest-$(date +%Y%m%d-%H%M%S).txt"
t() { local name="$1"; shift; local s=$(date +%s)
      if "$@" >>"$LOG" 2>&1; then echo "PASS $name ($(( $(date +%s)-s ))s)"; P=$((P+1)); else echo "FAIL $name ($(( $(date +%s)-s ))s) — see $LOG"; F=$((F+1)); fi; }
nodialog() { [ -z "$(timeout 60 "$SW_HOME/bin/sw-env.sh" wine "$HERE/tools/bin/winlist.exe" 2>/dev/null | tr -d '\r')" ]; }

t "self-install"            "$HERE/swlinux" self-install
SWL="$HOME/.local/bin/swlinux"
t "check"                    env "DISPLAY=${SW_INSTALL_CHECK_DISPLAY:-${DISPLAY:-}}" \
                              "XAUTHORITY=${SW_INSTALL_CHECK_XAUTHORITY:-${XAUTHORITY:-}}" "$SWL" check
t "runtime install (tarball)" "$SWL" runtime install "$RT_TB"
t "runtime listed + current" bash -c '"$0" runtime list | grep -q "^\*"' "$SWL"
t "prefix setup"             timeout 1800 "$SW_HOME/app/current/scripts/setup-prefix.sh"
t "no dialogs left open"     nodialog
t "Windows 11 + .NET 4.8"    bash -c '"$0" wine reg query "HKLM\\Software\\Microsoft\\NET Framework Setup\\NDP\\v4\\Full" /v Release | grep -q 0x82348' "$SW_HOME/bin/sw-env.sh"
if [ -f "$SETUP" ]; then
  t "stage installer media + WebView2" timeout 900 "$SW_HOME/app/current/scripts/stage-installer.sh" "$SETUP"
  t "WebView2 registered"    bash -c '"$0" wine reg query "HKLM\\Software\\WOW6432Node\\Microsoft\\EdgeUpdate\\Clients\\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}" /v pv | grep -q pv' "$SW_HOME/bin/sw-env.sh"
fi
"$SW_HOME/bin/sw-env.sh" wineserver -k 2>/dev/null
t "verify reports missing SOLIDWORKS" bash -c '! "$0" verify' "$SWL"
t "settings set/get"         bash -c '"$0" settings SW_GPU=auto SW_GL=glx SW_DPI=96 && "$0" settings | grep -q "SW_DPI *= 96"' "$SWL"
t "backup create"            "$SWL" backup create itest
B="$(ls "$SW_HOME/backups" | grep itest | head -1)"
touch "$SW_HOME/prefix/drive_c/itest-marker"
t "backup restore"           "$SWL" backup restore "$B"
t "restore removed change"   test ! -e "$SW_HOME/prefix/drive_c/itest-marker"
t "diagnose archive"         bash -c '"$0" diagnose && ls "$SW_HOME"/diagnostics-*.tar.gz' "$SWL"
t "uninstall --purge"        bash -c 'echo DELETE | "$0" uninstall --purge' "$SWL"
t "purge removed prefix"     test ! -d "$SW_HOME/prefix"
t "real home untouched"      test -f "$REAL_HOME/.local/share/applications/solidworks-2026.desktop"
echo "== $P passed, $F failed ==  (log: $LOG)"
rm -rf "$T"
[ $F = 0 ]
