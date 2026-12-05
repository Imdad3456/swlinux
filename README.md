# SOLIDWORKS 2026 on Linux (Wine)

Working setup for **SOLIDWORKS 2026 SP5.2 Student Edition** on CachyOS (KDE Wayland, AMD BC-250, Mesa radeonsi)
using **Arch `wine-staging` 11.23**, an isolated prefix, and two small Wine source patches. No licensing is
bypassed: the serial is entered in the official Installation Manager and activated online by SOLIDWORKS itself.

- Install: `./install.sh` (see the stage list at the top of the file; some stages need you at the screen)
- Launch: app menu **SOLIDWORKS 2026**, or `~/.local/share/solidworks-wine/bin/solidworks [file]`
- Debug launch: `SW_LOG=1 ~/.local/share/solidworks-wine/bin/solidworks` → `~/.local/share/solidworks-wine/logs/`
- Before deleting the prefix: SOLIDWORKS **Help > Licenses > Deactivate**, or the activation stays bound to it.

## Layout
| Path | What |
|---|---|
| `install.sh` | Stage runner (prefix → stage → patches → sldim → msi → launcher → run) |
| `scripts/sw-env.sh` | Wrapper for every Wine command: prefix, hides `/dev/ntsync` via bubblewrap, no winemenubuilder |
| `scripts/setup-prefix.sh` | win11, dotnet48 (+4.8.1 Release spoof), VC++ native overrides, fonts, WebView2 policy, UseEGL=N |
| `scripts/stage-installer.sh` | Unpacks the SFX into `C:\swdist`, installs the bundled WebView2 |
| `scripts/build-wine-patches.sh` | Builds `patches/wine/*` against the installed Wine version; per-app native overrides |
| `scripts/install-sw-msi.sh` | Direct `msiexec` install of the SOLIDWORKS MSI with Wine workarounds |
| `scripts/install-launcher.sh` | Launcher, menu/desktop entries, `.sldprt/.sldasm/.slddrw` associations |
| `scripts/redact-log.py` | Scrubs serials/cookies/auth/e-mails from text logs (not for binaries) |
| `tools/msisql.c` | SQL against MSI databases via Wine's msi.dll |
| `tools/minidump.py` | Reads SOLIDWORKS crash minidumps (fault module+offset, stack scan) |
| `patches/wine/` | Wine source patches (see below) |
| `tests/` | Regression test for the wininet patch |
| `docs/research.md` | Survey of existing projects and known issues |
| `PROGRESS.md` | Chronological log of experiments, failures and fixes |

## Wine patches
1. `0001-wininet-…` — `InternetSetFilePointer` discarded already-received body bytes; sldIM's serial check
   (`Connect.aspx`, no-store) read 0 bytes → "Could not connect to the SOLIDWORKS server".
   Deployed as native `wininet.dll` next to `sldIM.exe` only.
2. `0002-comctl32-header-…` — `HEADER_Layout` dereferenced a NULL `HDLAYOUT`; SOLIDWORKS crashed 14 s after
   start. Deployed as the prefix's winsxs comctl32 v6 with a native override for `SLDWORKS.exe` only.

## MSI workarounds (install-sw-msi.sh)
- `InstallSpatialIOP` disabled (needs the Windows shell zip API); `spatialiop.zip` unpacked with 7z.
- `SWRegistration` and Toolbox custom actions: continue on error.
- `ADDLOCAL` = selected features + ancestors + required (`0x10`) sub-features (Wine's msi doesn't add them).
- Command line passed via a `.bat`: Wine's msiexec re-quotes argv with spaces ("unbalanced quotes", exit 103).
- Serial passed as `SOLIDWORKSSERIALNUMBER=%SW_SERIAL%` (env, never on disk), then scrubbed from logs.
