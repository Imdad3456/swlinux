# Compatibility matrix

Legend: **Tested** = verified on real hardware in this project · **Expected** = should work by design but not run
· **Untested** = no evidence either way · **No** = known not to work.
Only one machine has been tested so far (below). Everything else is a prediction, not a claim.

## Reference system (the only tested one)

| Item | Value |
|---|---|
| Distribution | CachyOS (Arch-based), kernel 7.3.6-cachyos-bc250 |
| Desktop | KDE Plasma, Wayland session, Wine via XWayland |
| CPU / RAM | AMD BC-250 (6c/12t), 14 GiB |
| GPU | AMD BC-250 (RDNA2, gfx1013), Mesa 26.3.1 radeonsi, OpenGL 4.6 |
| Runtime | pinned `wine-11.23-sw4` (Wine 11.23 + staging + 10 patches + glibc shim); legacy: Arch wine-staging 11.23 + overlays |
| SOLIDWORKS | 2026 SP5.2 Student Edition (serial, online activation) |

## Distributions

The pinned runtime (sw4) needs **glibc ≥ 2.35** (built on glibc 2.44; `tools/glibc-compat/isoc23.c` replaces the
`__isoc23_*` symbols that glibc 2.38+ headers introduce, so older distributions can run it). Host libraries it loads:
X11 (libX11, Xext, Xrandr, Xcomposite, Xcursor, Xi), FreeType, Fontconfig, GnuTLS, libGL/libEGL, Vulkan loader.

| Distribution | glibc | Package manager mapping in `swlinux deps` | Status |
|---|---|---|---|
| CachyOS | 2.44 | pacman | **Tested** |
| Arch Linux | ≥2.40 | pacman | Expected |
| EndeavourOS | ≥2.40 | pacman | Expected |
| Fedora 41/42/43 | 2.40+ | dnf | Expected |
| openSUSE Tumbleweed | 2.40+ | zypper | Expected |
| Bazzite (Fedora Atomic) | 2.40+ | rpm-ostree (layering, reboot) | Untested; immutable root means deps via layering or a toolbox |
| Ubuntu 24.04 / 24.10 / 25.04 | 2.39–2.41 | apt | Expected |
| Linux Mint 22.x | 2.39 | apt | Expected |
| Debian 13 (trixie) | 2.41 | apt | Expected |
| Ubuntu 22.04 / Mint 21 | 2.35 | apt | Expected (glibc requirement met since runtime sw3; untested) |
| Debian 12 | 2.36 | apt | Expected (untested) |

No container/VM distribution tests were possible here (no container runtime installed; a VM would also not prove GPU behaviour).

## GPUs

| GPU | Status | Notes |
|---|---|---|
| AMD RDNA2 (Mesa radeonsi) | **Tested** | Hardware OpenGL 4.6 confirmed in-process (libgallium + libdrm_amdgpu loaded, /dev/dri in use) |
| Other AMD (Mesa) | Expected | Same driver stack |
| Intel (Mesa iris) | Untested | solidworks-wine reports Intel Iris Xe working on Fedora |
| NVIDIA proprietary | Untested | solidworks-wine needed several extra win32u patches for NVIDIA PRIME; not carried here |
| Hybrid laptops | Untested | `swlinux settings SW_GPU=discrete` (DRI_PRIME) / `SW_GPU=nvidia` (PRIME render offload env) are wired but unverified |
| Software rendering (llvmpipe) | No | `swlinux check` fails it on purpose |

## Display servers

| Session | Status |
|---|---|
| KDE Plasma Wayland (XWayland) | **Tested** |
| X11 sessions | Expected (Wine's native target) |
| GNOME Wayland | Untested (zenity installer needs a running display) |
| Wine's native Wayland driver | Not used (SOLIDWORKS needs GLX; see TROUBLESHOOTING) |

## SOLIDWORKS functionality (reference system)

| Area | Status | How verified |
|---|---|---|
| Install via Installation Manager + direct MSI | **Tested** | full install, 205 features |
| Installer tooling (self-install, runtime from tarball, prefix, media staging, backup/restore, settings, diagnose, purge) | **Tested** | `tests/install/run.sh`, isolated HOME, 18/18 |
| Runtime switch without reinstalling SOLIDWORKS | **Tested** | legacy → sw1 → sw2 → sw3 on the main install, suites green after each |
| Online activation (Student serial) | **Tested** | user activated; licensed ops work after restart |
| Sketch, extrude, fillet, rebuild | **Tested** | API suite (volume exact) + user GUI |
| PropertyManager OK / green check | **Tested** | user (after win32u capture patch) |
| Save / reopen .SLDPRT .SLDASM .SLDDRW | **Tested** | API suite |
| Assemblies + mates | **Tested** | API suite; 100-component assembly benchmark |
| Drawings (views, dimensions) | **Tested** | API suite |
| Sheet metal base flange | **Tested** | feature suite |
| Cut-extrude, mirror | **Tested** | feature suite |
| Surfaces (extruded surface) | **Tested** | feature suite |
| Weldments (weldment feature) | Partial | structural member via API not working yet (test is experimental) |
| Export STEP, IGES, Parasolid, STL | **Tested** | feature suite |
| Import STEP, IGES, Parasolid | **Tested** | volume preserved |
| Drawing export PDF, DXF | **Tested** | feature suite |
| VBA macro execution | **Tested** | .swb macro run via RunMacro2 |
| Design tables | **No** | need Microsoft Excel |
| Image export (Save As PNG/JPG/TIF) | **No** | screen capture garbled, print capture blank (open bug) |
| Enhanced graphics performance | **No** | black viewport (known upstream); kept off |
| Add-ins load: Simulation, Motion, Utilities, TolAnalyst, Costing, Toolbox Library/Utilities, FeatureWorks, Routing, ScanTo3D, CAM, Flow Simulation, Plastics, Visualize connector | **Tested** (load) | API LoadAddIn; actual add-in workflows mostly untested |
| SOLIDWORKS CAM | **Tested** (loads, database connects) | user confirmed; toolpaths untested |
| Simulation study solve | Untested | experimental test (API marshalling issue in the test, not a confirmed Wine issue) |
| Motion studies | Untested | |
| Toolbox part insertion | Untested | |
| eDrawings | Partial | starts with file; WPF software rendering applied; user check pending |
| Visualize | Partial | starts; Maya/Alias import plugins fail (need Autodesk libraries) |
| SOLIDWORKS Electrical | **No / not attempted** | needs Microsoft SQL Server |
| File dialogs | **Tested** (Wine dialog) | user used Open/Save |
| Linux file manager → open file | Expected | MIME + launcher + single-instance `swopen` built; not yet user-confirmed |
| HiDPI / fractional scaling | Partial | `SW_DPI=auto` follows Xft.dpi (KDE sets 96×scale for XWayland apps); write-through to Wine LogPixels tested at 96 DPI; no >1× display available |
| Clipboard Wine → Linux | **Tested** | Wine CF_UNICODETEXT → KDE Klipper (tools/clip) |
| Clipboard Linux → Wine | Expected | KWin passes the Wayland clipboard to X11 apps only when an X11 window has focus; headless test cannot focus — needs a user check |
| Multiple monitors | Untested | |
