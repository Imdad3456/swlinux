#!/usr/bin/env bash
# Reproducible SOLIDWORKS 2026 (SP5.2, serial/Student) install on Arch/CachyOS with wine-staging.
# Each stage is idempotent; rerun from any stage with: ./install.sh <stage>
#
# Prerequisites (run yourself; needs sudo):
#   sudo pacman -S --needed wine-staging winetricks wine-mono wine-gecko 7zip mingw-w64-gcc bubblewrap
#
# Stages (manual steps marked [YOU]):
#   prefix     isolated prefix: win11, .NET 4.8, fonts, registry tweaks      (~5 min)
#   stage      unpack SolidWorksSetup.exe into the prefix, install WebView2
#   patches    build patched Wine DLLs from source (wininet, comctl32 v6)    (~2 min first time)
#   sldim      [YOU] Installation Manager: serial, products, download+install. Ends with
#              "Unzip failed" on SOLIDWORKS itself — expected. Prerequisites get installed.
#   msi        [YOU: serial prompt] direct msiexec install of SOLIDWORKS with Wine workarounds
#   extras     add-ons downloaded by sldIM: CAM, eDrawings, Flow Simulation, Plastics, Visualize (+WPF fixes)
#   launcher   desktop/menu entries + file associations
#   run        [YOU] first start: activate the license (Help > Licenses later to deactivate)
#   test       automated API tests (tests/swtest): part, fillet, save/reopen, STEP, assembly, drawing, Simulation
#
# Env: SW_PREFIX (default ~/.local/share/solidworks-wine/prefix), SW_SETUP (installer path)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SW_SETUP="${SW_SETUP:-$HOME/Downloads/SolidWorksSetup.exe}"
DL="$HOME/Downloads/SOLIDWORKS Downloads/SOLIDWORKS 2026 SP05.2"

need() { for b in "$@"; do command -v "$b" >/dev/null || { echo "missing: $b (see prerequisites in $0)" >&2; exit 1; }; done; }
need wine winetricks 7z bwrap x86_64-w64-mingw32-gcc i686-w64-mingw32-gcc python3 git make

stage_prefix()   { "$HERE/scripts/setup-prefix.sh"; }
stage_stage()    { "$HERE/scripts/stage-installer.sh" "$SW_SETUP"; }
stage_patches()  { "$HERE/scripts/build-wine-patches.sh"; "$HERE/tests/run-seek-test.sh"; }
stage_sldim() {
  echo ">>> Installation Manager. In it: Install on this computer > serial > Products (SOLIDWORKS,"
  echo ">>> eDrawings, File Utilities) > Download and install. If it crashes after the download, this"
  echo ">>> stage restarts it from the download folder. Expect 'Unzip failed' at the end: click OK, Finish."
  "$HERE/scripts/run-sldim.sh"
  read -rp "Did the Installation Manager crash after downloading, before installing? [y/N] " a
  if [[ "$a" =~ ^[Yy] ]]; then
    SW_DEPLOY_ONLY=1 "$HERE/scripts/build-wine-patches.sh"   # patched wininet next to the downloaded sldIM
    "$HERE/scripts/run-sldim.sh" 'C:\users\'"$USER"'\Downloads\SOLIDWORKS Downloads\SOLIDWORKS 2026 SP05.2\sldim\sldIM.exe'
    read -rp "Press Enter after this pass ends ('Unzip failed' is expected) and is closed... "
  fi
  "$HERE/scripts/sw-env.sh" wineserver -k || true
}
stage_msi()      { "$HERE/scripts/install-sw-msi.sh" "$DL"; SW_DEPLOY_ONLY=1 "$HERE/scripts/build-wine-patches.sh"; "$HERE/scripts/register-addins.sh"; }
stage_extras()   {
  "$HERE/scripts/install-extra-msi.sh" "$DL/cam/SOLIDWORKS CAM.msi"
  "$HERE/scripts/install-extra-msi.sh" "$(find "$DL/eDrawings" -maxdepth 2 -iname '*.msi' ! -iname '*-wine.msi' | head -1)"
  SW_INSTALLDIR='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS Flow Simulation' "$HERE/scripts/install-extra-msi.sh" "$DL/Flow Simulation/SOLIDWORKS Flow Simulation.msi"
  "$HERE/scripts/install-extra-msi.sh" "$DL/plastics/SOLIDWORKS Plastics.msi"
  "$HERE/scripts/install-extra-msi.sh" "$DL/visualize/SOLIDWORKS Visualize.msi"
  "$HERE/scripts/wpf-fixes.sh" --no-hw-accel
  SW_DEPLOY_ONLY=1 "$HERE/scripts/build-wine-patches.sh"
}
stage_launcher() { "$HERE/scripts/install-launcher.sh"; }
stage_test()     { read -rp "Press Enter once SOLIDWORKS is activated and running... "; "$HERE/tests/swtest/run.sh"; }
stage_run()      { echo ">>> Starting SOLIDWORKS; activate 'Automatically over the Internet'."; "$HOME/.local/share/solidworks-wine/bin/solidworks" & }

STAGES=(prefix stage patches sldim msi extras launcher run test)
start="${1:-prefix}"; go=0
for s in "${STAGES[@]}"; do
  [ "$s" = "$start" ] && go=1
  [ $go = 1 ] || continue
  printf '\n######## stage: %s ########\n' "$s"
  "stage_$s"
done
