# Research: SOLIDWORKS 2025/2026 on Linux (as of 2026-12-04)

## Target
- Installer: `~/Downloads/SolidWorksSetup.exe` (217 MB WinZip SFX, SOLIDWORKS Installation Manager / web downloader)
- Manifest `sldim.xml`: **SOLIDWORKS 2026 SP05.2**, Version `20260-40502-1100`, Build `34.5.2.604`, x64
- sha256 `5230b4e1dce3f23b9f6c41ccda7aad8f7096e0f832220cfbb68282cd5f8078c8`
- Bundles `MicrosoftEdgeWebView2RuntimeInstallerX64.exe` (sldIM UI is WebView2)
- License: Student Edition serial, online activation (no circumvention)

## Projects reviewed

| Project | Version | Layer | Status | Notes |
|---|---|---|---|---|
| [ezeren76neptune/solidworks-wine](https://github.com/ezeren76neptune/solidworks-wine) | 2026 SP4 (Makers) **and 2026 SP5.2 serial/standalone** | System Wine 11.20/11.21 staging (Fedora) + runtime binary patches in bwrap | Last commit 2026-11-25. LGPL-2.1. Tested once, Fedora only, Intel iGPU / NVIDIA | Closest match to our build. Serial path: sldIM for serial + download, then patched MSI via msiexec, online activation works |
| [nomadsgalaxy/SM4L](https://github.com/nomadsgalaxy/SM4L) | Makers 2026 SP3 / HF5.9 | UMU 1.4.4 + UMU-Proton 10.0-4 | Last commit 2026-10-14. CachyOS. Intel + NVIDIA only, **AMD untested** | 3DEXPERIENCE-platform flow, not serial. Useful fixes: comctl32 HDM_LAYOUT, ThemeActive=0, native msxml6 |
| [xe5700/Linux.DS.Solidworks.Installer](https://github.com/xe5700/Linux.DS.Solidworks.Installer) | 2019-2025 | GE-Proton 10-10 / Wine 11.13 | Last commit 2026-07-28 | **Rejected**: relies on a SolidSQUAD crack + emulated FlexNet server (license circumvention). Only useful datum: RX 6900 XT worked with HW acceleration |
| cryinkfly/SOLIDWORKS-for-Linux | old | Wine 6.x | Archived Feb 2026 | Obsolete |
| WineHQ AppDB | — | — | "Garbage" for most versions | Outdated |

## Known blockers and fixes (2026, from ezeren + SM4L)
- sldIM is WebView2: needs WebView2 runtime; `msedgewebview2.exe` AppDefaults `Version=win7`; policy `HKLM\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments` `*` = `--no-sandbox --disable-gpu --disable-gpu-compositing`
- Typing into sldIM WebView2 pages doesn't arrive → `autoattach.exe` (AttachThreadInput helper)
- "Could not connect to the SOLIDWORKS server" (entitlement check) → wininet `InternetSetFilePointer` buffered-seek patch (32-bit + 64-bit)
- Pending-reboot after WebView2 → delete `PendingFileRenameOperations`; never `wineboot -r`
- sldIM's own install fails "Unzip failed" at `InstallSpatialIOP` (shell zip API) → copy MSI, condition 0, unpack `spatialiop.zip` with 7z, install via msiexec with full `ADDLOCAL`
- `SWRegistration`, Toolbox CAs fail → type +64 (continue on error)
- Installer wants Win11 + .NET 4.8.1 → `winetricks win11`, `dotnet48`, spoof `Release=533320`
- VC++ prereqs → `native,builtin` overrides for msvcp/vcruntime 110/140 family
- ntsync assertion under .NET load → hide `/dev/ntsync` (server-side sync); Proton equivalents: `PROTON_NO_NTSYNC/FSYNC/ESYNC`
- `RtlIsNameInExpression`, `LdrpHandleTlsData` missing from ntdll → injected
- comctl32 HDM_LAYOUT NULL crash (task panes) → patch
- PropertyManager OK button dead → Wine bug 27403 capture patch
- Black 3D viewport → Tools > Options > Performance: untick "Enhanced graphics performance" (`HKCU\Software\SolidWorks\SOLIDWORKS 2026\Performance` `Use Performance Pipeline 2020`=0); X11 driver `UseEGL=N`
- Hostname must resolve (hosts entry) or "Loading registry…" hang
- Deactivate license (Help > Licenses > Deactivate) before wiping a prefix

## Compatibility-layer assessment

| Option | Evidence for 2026 SP5.2 serial | Pros | Cons |
|---|---|---|---|
| **System wine-staging 11.23 + adapted solidworks-wine toolkit** | Direct (11.21, same SP) | Only end-to-end serial evidence; patches have source; isolated per-process via bwrap | Byte-pattern patchers built for Fedora binaries — likely need porting to Arch 11.23 |
| UMU + proton-cachyos 11 / GE-Proton 10 | Makers only (SM4L), not serial | Proton fonts/mono/gecko bundled; ntsync toggles via env | Patching Proton's wine dlls is less clean; no serial-path evidence |
| wine-cachyos 10.0 | none | — | Older than the 11.x line both 2026 projects need |
| Custom Wine build from source | — | Proper place for patches long-term | Slow; only after binary-patch route proves which fixes matter |

**Decision:** primary = Arch `wine-staging` 11.23 with the solidworks-wine serial path, porting patchers as needed; fallback = UMU + proton-cachyos 11.

## Hardware-specific risks (not covered by any project)
- AMD BC-250 (Cyan Skillfish, gfx1013, radeonsi) — **no report** on AMD for 2026. RX 6900 XT worked for 2025.
- 512 MB VRAM carveout (unified 12 GB available); SOLIDWORKS may warn on VRAM / unsupported card.
- 14 GiB RAM vs. 16 GB recommended (15 GiB swap present).
