# SOLIDWORKS on Linux

Run **SOLIDWORKS 2026 (SP5.2, serial / Student edition)** on Linux with a pinned, patched Wine runtime, a guided
installer and normal desktop integration. You supply the official installer and your own license; activation
happens online through SOLIDWORKS exactly as on Windows. Nothing here bypasses licensing.

> Status: works on the reference machine (CachyOS, AMD GPU, KDE Wayland) — modeling, assemblies, drawings, sheet
> metal, imports/exports, VBA macros, CAM and 10+ add-ins verified by automated tests. Other distributions and GPUs
> are expected but **untested**; see [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) and
> [docs/LIMITATIONS.md](docs/LIMITATIONS.md) before relying on it.

## Quick start

```bash
./swlinux self-install                 # puts `swlinux` in ~/.local/bin and a "SOLIDWORKS Linux Setup" menu entry
swlinux check                          # GPU/OpenGL, RAM, disk, tools
swlinux deps                           # install missing distro packages (asks for sudo)
swlinux install --setup ~/Downloads/SolidWorksSetup.exe
```

Or start **SOLIDWORKS Linux Setup** from the application menu for the graphical installer. Full guide:
[docs/INSTALL.md](docs/INSTALL.md). Problems: [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## What makes it work

| Layer | What |
|---|---|
| Runtime | `wine-11.23-sw6`: Wine 11.23 + wine-staging + the patches below + glibc-2.35 compatibility shim, built by `scripts/build-runtime.sh`, kept per version under `runtimes/`, switchable without reinstalling SOLIDWORKS |
| Wrapper | `scripts/sw-env.sh`: isolated prefix, settings, GPU selection, bubblewrap namespace hiding `/dev/ntsync` |
| Prefix | Windows 11, .NET 4.8, VC++ native, fonts, WebView2 (Installation Manager UI), registry fixes (`scripts/setup-prefix.sh`) |
| Install | Installation Manager for serial/products/prerequisites, then direct MSI install with Wine workarounds (`scripts/install-sw-msi.sh`, `install-extra-msi.sh`) |
| Desktop | launcher, icon, `.sldprt/.sldasm/.slddrw` associations, single-instance file opening (`tools/swopen`) |

### Wine patches (in `patches/`)

1. **wininet** — keep buffered data on `InternetSetFilePointer` (Installation Manager serial check).
2. **comctl32** — `HDM_LAYOUT` with NULL layout (crash 14 s after start).
3. **msi** — version-field saturation + unsigned compare in FindRelatedProducts (CAM installer).
4. **msado15** — `Open("")` uses the ConnectionString property (CAM database).
5. **msdasql** — no `DSN=(null)` for DSN-less connections (CAM database).
6. **windowscodecs** — cache WIC component enumeration (first document open 13.7 s → ~8 s).
7. **msdasql** — implement rowsets, accessors and row retrieval for CAM; initialize command properties and free statement handles.
8. **msado15** — implement CAM's ADO command, parameter and transaction paths and preserve ownership of by-reference values.
9. **win32u** — keep maximized resizable custom-frame windows out of fullscreen mode.
10. **server/win32u** — cache window-tree queries until the window tree changes.
11. **win32u** — read back OpenGL memory DCs with the destination bit depth and preserve pixel-store settings.
12. **comctl32 v6** — buffer the parent background paint for themed checkboxes and radio buttons.
13. **msi** — enumerate installed components in one pass (Installation Manager "Detecting client installations": hours → seconds; in the next runtime build).
14. **win32u** (staging) — no `WM_CAPTURECHANGED` to the window keeping capture (PropertyManager OK button; bug 27403).

## Commands

`swlinux check | deps | install | verify | repair | runtime | settings | backup | launch | test | bench | diagnose |
uninstall` — run `swlinux help`.

## Measured performance (reference machine)

Pinned runtime vs. previous system-Wine setup: first document open **13.7 s → ~8 s**, first assembly **10 s → 6 s**,
somewhat faster start (≈23–27 s vs 29–30 s), same rebuild/viewport performance. Details: [docs/BENCHMARK.md](docs/BENCHMARK.md).

## Repository

`swlinux`, `swlinux-gui` · `scripts/` · `patches/` · `tools/` (msisql, minidump reader, swopen, winlist) ·
`tests/` (API test suites, benchmark) · `docs/` · `config/runtime.conf` · `PROGRESS.md` (development log).

License: LGPL-2.1-or-later (see LICENSE, NOTICE). Not affiliated with Dassault Systèmes.
