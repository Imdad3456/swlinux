# Progress log

Rules: never write serials, e-mails or tokens here or in committed logs. Each entry: date, what was tried, result, next.

## 2026-12-04 — Session 1: inspection + research

### System (from `scripts/inspect-system.sh`)
- CachyOS, kernel 7.3.6-3.453-cachyos-bc250, KDE Plasma on **Wayland** (XWayland 24.1.15)
- AMD BC-250, 12 threads, 14 GiB RAM + 15 GiB swap, 451 GB free in /home
- GPU: Cyan Skillfish [1002:13fe], amdgpu; OpenGL 4.6 core+compat, radeonsi Mesa 26.3.1, accelerated; RADV Vulkan 1.4; 512 MB VRAM carveout, 12 GB unified
- Wine/winetricks/umu/protontricks: **not installed**. Steam installed with proton-cachyos-native-bc250 (11.0-20261015), Proton 11.0, Proton Experimental
- Installed: lib32-mesa, lib32-vulkan-radeon, lib32-gnutls, lib32-libldap, cabextract, bubblewrap, gcc, binutils, clang, lld
- Missing: 7zip, mingw-w64-gcc, wine-*, winetricks
- /dev/ntsync present (module loaded); vm.max_map_count 1048576
- Hostname `cachyos-x8664` (13 chars) resolves via 127.0.1.1 in /etc/hosts
- No existing Wine prefixes in ~/.wine etc.

### Installer
- `~/Downloads/SolidWorksSetup.exe` = SOLIDWORKS 2026 SP05.2 Installation Manager (see docs/research.md)

### Research
- See docs/research.md. Chosen path: wine-staging 11.23 + adapted solidworks-wine serial path. Fallback: UMU + proton-cachyos.
- Rejected xe5700 installer (license crack).

### Next
- [ ] Approval: install wine-staging, winetricks, wine-mono, wine-gecko, 7zip, mingw-w64-gcc (sudo pacman)
- [ ] Approval: vendor ezeren76neptune/solidworks-wine at a pinned commit, review before running
- [ ] Create isolated prefix `prefix/` (WINEPREFIX inside project, never ~/.wine or Steam compatdata)
