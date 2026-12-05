#!/usr/bin/env bash
# Read-only system inspection for the SOLIDWORKS-on-Linux project.
# Usage: scripts/inspect-system.sh > logs/system-$(date +%F).txt
set -u
section() { printf '\n===== %s =====\n' "$1"; }

section "Kernel / OS"
uname -a
grep -E '^(NAME|BUILD_ID)=' /etc/os-release

section "CPU / RAM / disk"
lscpu | grep -E 'Model name|^CPU\(s\)'
free -h
df -h "$HOME"

section "GPU"
lspci -nnk | grep -A3 -Ei 'vga|display|3d'
glxinfo -B 2>/dev/null | grep -E 'renderer string|core profile version|compat profile|Video memory|Unified memory|Total available'
vulkaninfo --summary 2>/dev/null | grep -E 'deviceName|driverName|driverInfo|apiVersion'

section "Session"
echo "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-} XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-}"

section "Wine / Proton tooling"
for b in wine wine64 wineserver winetricks umu-run protontricks bwrap 7z x86_64-w64-mingw32-gcc; do
  printf '%-26s %s\n' "$b" "$(command -v "$b" || echo MISSING)"
done
command -v wine >/dev/null && wine --version
ls /usr/share/steam/compatibilitytools.d ~/.local/share/Steam/compatibilitytools.d 2>/dev/null

section "Packages"
pacman -Q 2>/dev/null | grep -Ei '^(lib32-)?(mesa|vulkan-radeon|wine|wine-staging|wine-mono|wine-gecko|winetricks|umu-launcher|gnutls|libldap|cabextract|bubblewrap|7zip|p7zip|mingw-w64-gcc|proton)' || true

section "Sync primitives / limits"
ls -la /dev/ntsync 2>&1
sysctl vm.max_map_count
ulimit -n

section "Hostname / hosts"
echo "hostname=$(hostname) (len $(hostname | tr -d '\n' | wc -c))"
grep -v '^#' /etc/hosts
