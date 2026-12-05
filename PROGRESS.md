# >>> MORNING SUMMARY (2026-12-05, overnight run) <<<

**State of your install:** main SOLIDWORKS now runs on the pinned runtime `wine-11.23-sw1` (no DLL swaps/bind mounts).
Validated on it: core API suite 11/11, feature suite 7/7 (+3 by-design skips), add-ins 10/10 (load-once), `swlinux verify` clean.
Rollback if anything feels off: `./swlinux runtime system` + `./swlinux backup restore 20261205-025646-pre-pinned-runtime`
(original pre-overnight state: `20261205-014654-original-working`).

**New:** `swlinux` CLI (check/deps/install/verify/repair/runtime/settings/backup/diagnose/uninstall), `swlinux-gui` (zenity
installer + control panel, menu entry "SOLIDWORKS Linux Setup"), single-instance file opening, benchmark + test suites,
docs (INSTALL, TROUBLESHOOTING, COMPATIBILITY, LIMITATIONS, BENCHMARK), release packaging script, LICENSE.

**Found/fixed:** patch 0006 (Wine windowscodecs caching) → first part open 13.7 → 7.8 s, first assembly 10.0 → 6.0 s
(validated on the clone only; not yet in the installed runtime). Add-in load/unload toggling is the main instability
trigger (documented). ntsync / ngen / vsync-off: no gain.

**Unfinished (next steps):**
1. Runtime `sw2` build was started (patch 0006 + glibc-2.3x target via -std=gnu17 + bundled Gecko + stripped PE);
   check `~/.local/share/solidworks-wine/src/runtime/build-wine-11.23-sw2.log`, then validate on the clone
   (`SW_PREFIX=…/prefix-rt SW_RUNTIME=…/runtimes/wine-11.23-sw2 tests/swtest/run.sh`) before `swlinux runtime use wine-11.23-sw2`.
2. Isolated installer integration test (fresh SW_HOME: runtime install → prefix → verify → backup/restore → uninstall --purge).
3. `scripts/make-release.sh` to produce the release tarball (after sw2 is validated).
4. Desktop checks needing you: eDrawings/Visualize look, file-manager double-click into a running SOLIDWORKS, HiDPI.
5. Restore ptrace hardening: `sudo sysctl kernel.yama.ptrace_scope=1`.
6. The project lives in a session-scratch folder — move it somewhere permanent (ask me) before deleting this session.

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

## 2026-12-04 — Session 1b: prefix + installer staging

### Done
- Installed (by user): wine-staging 11.23, winetricks 20260125, wine-mono 11.3, wine-gecko, 7zip, mingw-w64-gcc.
  umu-launcher **failed** (python-pyzstd PGP "invalid signature" from a cachyos-extra-v3 mirror); not needed for the primary path.
- Wine 11.23 is the new WoW64 build (no i386-unix); PE DLLs keep COFF symbols (`nm ntdll.dll` works) → solidworks-wine's pe-inject approach should be portable.
- `scripts/sw-env.sh`: isolated prefix at `~/.local/share/solidworks-wine/prefix`, hides /dev/ntsync via bwrap. Verified.
- `scripts/setup-prefix.sh`: win11 (CurrentBuild 22000), VC++ native,builtin overrides, dotnet48 (4.5 min, **no hang with ntsync hidden**), Release=533320, corefonts, msxml6, UseEGL=N, font replacements, WebView2 policy/win7, Enhanced graphics off.
- `scripts/stage-installer.sh`: 7z-extracts the SFX to `C:\swdist\SOLIDWORKS_2026_sp05.2`, installs bundled WebView2 **119.0.2151.97**, disables edgeupdate/edgeupdatem services, clears PendingFileRenameOperations.
- `scripts/run-sldim.sh`: sldIM 2026 SP5.2 starts and **renders the welcome page** (WebView2 works; no wineserver child-surface patch needed so far).

### Failed / lessons
- Bug: skipping dotnet48 when `NDP\v4\Full\Release` exists — wine-mono writes that key too. Fixed: check `winetricks.log`.
- `wineserver -w` after the WebView2 installer hangs forever (EdgeUpdate service never exits). Removed; services set Start=4.
- `pkill -f <pattern>` killed my own shell (pattern in its argv). Use `sw-env.sh wineserver -k` only.

### Next
- User: serial entry in sldIM. Watch for: typed text not arriving (→ AttachThreadInput helper), "Could not connect to the SOLIDWORKS server" (→ wininet InternetSetFilePointer patch).

## 2026-12-04 — Session 1c: serial check / wininet patch

- User: typing into sldIM works on Wine 11.23 (no AttachThreadInput helper needed).
- User: after serial + Next → **"Could not connect to the SOLIDWORKS server"**.
- Root cause (from Wine 11.23 source, `dlls/wininet/http.c` `HTTPREQ_SetFilePointer`): every seek resets
  `read_pos = read_size = 0`, dropping bytes already read from the socket into `read_buf`. With no
  cache file `read_req_file` returns 0 bytes → empty response body.
- Fix: `patches/wine/0001-wininet-keep-read-buffer-on-InternetSetFilePointer.patch` keeps the
  buffer when the target position lies inside `[content_pos - read_pos, content_pos + read_size]`.
- `scripts/build-wine-patches.sh`: shallow-clones wine-<installed version>, applies patches/wine/*,
  minimal configure, builds i386+x86_64 wininet.dll (~16 s), clears the "Wine builtin DLL" marker
  (else the loader substitutes the system builtin), copies the 32-bit DLL next to sldIM.exe and sets
  `AppDefaults\{sldIM,sldBgDwld,startswinstall,startswinstallhelper}.exe\DllOverrides wininet=native,builtin`.
- Verified with +loaddll: `C:\swdist\...\sldim\wininet.dll ... native`. System Wine untouched.
- Pending: user retest of serial check.

## 2026-12-04 — Session 1d: wininet patch v2 (verified)

- User: **patch v1 did not fix it** — same "Could not connect" error.
- Captured `WINEDEBUG=+wininet,+winhttp` trace, redacted with `scripts/redact-log.py` (serials, cookies, auth, e-mails) before reading.
- Exact sequence in sldIM (thread 04c0): `GET http://im.solidworks.com/2026/Connect.aspx?Release=20260-40502-1100-100...`
  HTTP/1.0 → `200 OK`, `Content-Length: 212`, `Cache-Control: no-store` → `InternetSetFilePointer(req, 0, NULL, FILE_BEGIN)` →
  `InternetReadFile` returns **0 bytes**.
- Why v1 failed: read_buf holds headers + body; `read_pos` points past the headers while `content_pos == 0`,
  so `content_pos - read_pos` underflowed and v1 fell back to discarding the buffer.
- v2: window start = `content_pos - min(read_pos, content_pos)`; new `read_pos` = old read_pos + (res - content_pos).
- **Verified locally** with `tests/run-seek-test.sh` (mingw test client replaying sldIM's calls against a local
  server that mimics the reply): builtin `read=0`, patched `read=212`.
- **User confirmed: serial entitlement check passes with wininet patch v2.** (2026-12-04)

## 2026-12-04 — Session 1e: direct MSI install

- sldIM pass 2: prerequisites OK (VC++ 2022, .NET 4.8.1, VSTA, VBA, FlexNet service), SOLIDWORKS MSI stopped at
  "Unzip failed" and **rolled back cleanly** (also removed `Licenses\Serial Numbers`, written by the MSI from
  `SOLIDWORKSSERIALNUMBER`; sldIM passes it via `IMTOKEN`, not on the command line).
- swboengine.exe /RegServer popup "swScheduler\lang\english could not be found" during sldIM's MSI run: harmless, OK.
- sldIM's ADDLOCAL (14 features) saved to `config/features.txt`; closure with parents = 18.
- `tools/msisql.c` (msi.dll SQL tool). **Wine msi.dll bug**: MsiOpenDatabaseW stack-overflows on long
  forward-slash paths → always use short `C:\swtools\...` paths.
- `scripts/install-sw-msi.sh` attempt 1: **msiexec exit 103 in 1 s**. +msi trace: `msi_parse_command_line unbalanced quotes`.
  Wine's msiexec re-quotes argv entries that contain spaces (`"TRANSFORMS="C:\a b\x.mst""`).
  Fix: pass the raw command line via a .bat; the serial is `%SW_SERIAL%` (cmd expands from env, never on disk).
  Also removed trailing backslashes from INSTALLDIR/TOOLBOXFOLDER.
- Verified with a test MSI copy containing an abort custom action (type 19 at seq 1450): parses, runs to the abort.
- Attempt 2 (.bat): **msiexec-exit=0** in 2 min, product registered ("SOLIDWORKS 2026 SP05.2"), serial key written,
  6.9 GB on disk — but **no sldworks.exe**. It is in component `i386_SldworksExe` → feature `i386_SWFiles`
  (child of i386_ProgramFiles → ProgramFiles → SolidWorks), never selected.
- My closure bug: tested 0x4 as FollowParent (that is FavorAdvertise; FollowParent is 0x2). Windows also installs
  UIDisallowAbsent (0x10, "required") children with their parent. New rule: selected + ancestors + recursive
  0x10 children with Level>0 → 122 features (incl. i386_SWFiles; excludes optional PCB, i386_Treehouse).
- Next: rerun install-sw-msi.sh (maintenance install adds the missing features).

## 2026-12-04 — Session 1f: installed, activated, first-run crash fixed

- install-sw-msi.sh run 3 (122 features): **msiexec-exit=0, SLDWORKS.exe present**, 7.7 GB. Serial scrubbed from logs.
- User asked for visible serial input → `read -rp` (I no longer read that terminal tab; results checked from files).
- First launch: user **activated the Student license online (official wizard)**, then SOLIDWORKS crashed after 14 s.
- SOLIDWORKS' own crash report (`AppData\Local\SolidWorks\CXPA\*.zip`) has a minidump → `tools/minidump.py`:
  `c0000005 reading 0x8 at COMCTL32.dll+0x2c208` (winsxs comctl32 v6), caller MFC / sldimporttabu.dll.
  Arch strips Wine PE symbols; disassembly `mov 0x8(%rbp),%rax` with rbp=0 = `lpLayout->pwpos` in `HEADER_Layout`
  (HDM_LAYOUT with lParam NULL). Same bug SM4L/solidworks-wine hit.
- Fix: `patches/wine/0002-comctl32-header-null-HDM_LAYOUT.patch` (return FALSE on NULL layout). build-wine-patches.sh
  builds comctl32_v6, replaces the prefix winsxs amd64 comctl32 (orig → .wine-orig) and sets
  `AppDefaults\SLDWORKS.exe\DllOverrides comctl32=native,builtin`. Verified +loaddll: SLDWORKS gets native, others builtin.
- Relaunch: alive > 75 s, no access violation.
- Lesson: never run redact-log.py over binary files (it corrupted the .dmp).
- **User: SOLIDWORKS running, modeling a part.** 3D view is hardware-accelerated: SLDWORKS.exe maps
  libgallium-26.3.1 + libdrm_amdgpu (radeonsi), 163 /dev/dri fds; ~2 GB RSS.
- Launcher: `scripts/install-launcher.sh` → `~/.local/share/solidworks-wine/bin/{solidworks,sw-env.sh}`, menu + Desktop
  entry, MIME types + default app for .sldprt/.sldasm/.slddrw. winemenubuilder's plain-wine entries moved to
  `~/.local/share/solidworks-wine/winemenubuilder-backup/`; winemenubuilder disabled in sw-env.sh.
- `install.sh` stage runner + README. **Not yet tested end-to-end on a fresh prefix.**

### Test checklist (pending user)
- [ ] Sketch, extrude, fillet; PropertyManager OK (green check) works; numeric input boxes
- [ ] Save .SLDPRT, close, reopen (File > Open dialog and double-click from Dolphin)
- [ ] Assembly with 2 parts + mates
- [ ] Drawing from the part, dimensions, save .SLDDRW
- [ ] Rotate/zoom smoothness, no black viewport; check Tools > Options > Performance
- [ ] Simulation add-in loads
- [ ] Restart SOLIDWORKS (license persists, no reactivation)

## 2026-12-04 — Session 1g: PropertyManager OK button (extrude never finishes)

- User: rectangle sketched, Extrude → "stuck but responsive". SLDWORKS 0% CPU in all threads → waiting on UI, not computing.
- Known: Wine bug 27403 (dup 58668). SetCapture() on the window that already owns capture → Wine sends
  WM_CAPTURECHANGED(self); SOLIDWORKS' subclassed BUTTON releases capture, BN_CLICKED lost. Denis Bonnenfant's
  patch (attachment 81447): `if (previous && previous != hwnd)` in win32u set_capture_window(). Not upstreamable
  as-is (breaks Wine's own Windows-behaviour tests, per Denis), so it is a SOLIDWORKS-only workaround.
- win32u.so is a **unix** library → can't use DLL overrides. Built it from wine 11.23 + wine-staging v11.23
  (patchinstall --all) + `patches/wine-staging/0001-...` with freetype/fontconfig (matches Arch: same 507 exports,
  same NEEDED libs). Bind-mounted read-only over /usr/lib/wine/x86_64-unix/win32u.so in sw-env.sh's bwrap only,
  guarded by the system file's sha256 at build time.
- Pending: user restarts SOLIDWORKS and retests Extrude OK.
- **User: Extrude OK works** after the win32u capture patch.

## 2026-12-04 — Session 1h: automated API tests

- `tests/swtest/swtest.cs` (C#, compiled in-prefix with .NET 4.8 csc + embedded SOLIDWORKS interop), `tests/swtest/run.sh`.
  Drives the running SOLIDWORKS over COM; never touches the user's open documents (only C:\swtests).
- **12/12 PASS** (logs/swtest-20261204-224318.txt): connect (34.5.2); sketch+extrude (volume exactly 3.0000E-5 m³);
  fillet (volume ↓); rebuild (20 features); save .SLDPRT; STEP export; close+reopen (volume + feature count identical);
  2nd part; assembly with 2 components + coincident mate, save/reopen; drawing (3 views + model dims) save/reopen;
  Simulation add-in loads.
- Simulation add-in was **not registered**: the installer never wrote `HKLM\Software\SolidWorks\AddIns\{C8F79410-…}`
  (cwreg.dll registers the COM class `SldWorks.Simulation` → cosworks.dll, but not the add-in list entry).
  `scripts/register-addins.sh` writes it (documented add-in registration; licensing untouched). Now in install.sh msi stage.
- API quirk: `LoadAddIn` on an already-loaded add-in returns -1 **and unloads it** (toggle). Test checks state first.
- **Known issue (open)**: `SaveAs *.png` of the model view is garbled (tiled ×3 with stripes) — pixel format/stride
  mismatch in the image-export path; on-screen view is fine (user confirmed). Reported as INFO.
- Not covered by API tests: mouse/GUI interaction, license persistence across restart, other add-ins
  (Motion, Toolbox, Routing, FeatureWorks, ScanTo3D, TolAnalyst may have the same missing AddIns entries).

## 2026-12-04 — Session 1i: restart, license persistence, add-ins

- Graceful restart via API (`ExitApp`), relaunch from launcher: no activation wizard; **all licensed operations work
  after restart** (full suite passed). FlexNet trusted storage (tsf.data) changes on every run — normal.
- Add-in list entries missing for most add-ins. Replayed the MSI's own registration tables (`SWRegSvr` 51 DLLs,
  `SWRegAsm` 19 assemblies) with WINEPATH = SOLIDWORKS dirs: 48/51 regsvr32 OK (HOOPS Publish DLLs fail), 19/19
  regasm OK — but none of these write `HKLM\Software\SolidWorks\AddIns` entries.
- Identified add-in COM classes in the registry and registered them (`scripts/register-addins.sh`): Simulation,
  Motion ({AAA617DC}, cmotionsw.dll), Utilities ({F80FA0F1}, sldutils\SwLoaderSw.dll), TolAnalyst, Costing.
  **All load (status 0).**
- Open: Toolbox Library (`Toolbox\SwBrowser.dll`) and FeatureWorks (`fworks\fworks.dll`) — DllRegisterServer fails
  (regsvr32 exit 4). Routing: no add-in DLL found in this install. ScanTo3D: swngre.dll registers, add-in class unknown.
- API quirk: LoadAddIn toggles (-1 + unload) on an already-loaded add-in; an auto-started add-in may ignore
  UnloadAddIn → test retries once.
- **Suite: 16/16 PASS** (logs/swtest-*), SOLIDWORKS alive afterwards.
- **Intermittent, not reproduced**: (1) one SOLIDWORKS crash at the end of a suite run (CXPA report shows only
  handled `auModelDoc_c::iFireEventV` event exceptions, no minidump); (2) one 0x800703E6 COM failure opening
  assy.SLDASM as first doc of a session (opens fine in 4 later attempts, warn=32).

## 2026-12-05 — Session 1j: Toolbox, FeatureWorks, Routing, ScanTo3D

- "DllRegisterServer fails (exit 4)" for SwBrowser.dll/fworks.dll was a misreading: they have **no**
  DllRegisterServer export. Their COM registration is declarative in the MSI Registry table
  (`CLSID\{ED783340…}\InprocServer32 = .\toolbox\swbrowser.dll`, `{7CF8CA03…} = .\fworks\fworks.dll`).
- Root cause: those components belong to **FollowParent (0x2)** sub-features (TBData, FWProgramFiles, PNProgramFiles,
  STProgramFiles, MotionProgramFiles, SimulationData/License/ProgramFiles, …) — 45 never installed because
  install-sw-msi.sh only added 0x10 children. Closure now adds `attrs & 0x12` → 205 features.
- Maintenance install with `SW_NO_SERIAL=1` (new; omits SOLIDWORKSSERIALNUMBER when only adding features):
  msiexec-exit=0; serial registry entry **unchanged** (sha256 compared, value never read).
- Script hang: Wine services started by msiexec (FlexNet) inherit stdout → the pipeline never closes.
  install-sw-msi.sh now ends with `wineserver -k`.
- SOLIDWORKS discovers built-in add-ins via `Software\SolidWorks\Applications\<name>` = CLSID (MSI-written):
  Toolbox (Browser/Utilities), FeatureWorks, Routing, translators. Motion/Simulation use [CMCLSID]/[CWCLSID]
  placeholders → still need register-addins.sh. ScanTo3D (Reveng class {FA413F01…}, swngre.dll) self-registers.
- Pitfall: if the API client can't reach the GUI instance, COM starts a hidden `sldworks.exe -Embedding`;
  liveness checks must be case-insensitive.
- **Suite: 21/21 PASS** incl. 10 add-ins (Simulation, Motion, Utilities, TolAnalyst, Costing, Toolbox Library,
  Toolbox Utilities, FeatureWorks, Routing, ScanTo3D); SOLIDWORKS alive after.

## 2026-12-05 — Session 1k: image export investigation (open) + add-in hang (new)

- **New, important:** after the suite left 10 add-ins loaded, opening block.SLDPRT via API hung SOLIDWORKS at 100%
  of one core for >5 min. Clean restart (no add-ins) → same export runs in seconds. Culprit add-in not yet identified
  (FeatureWorks / ScanTo3D hook document open — prime suspects).
- Image export (SaveAs png/jpg/tif):
  - Screen capture: garbled in all formats (jpg too) → fault is in the captured pixels, not the encoders.
  - Print capture: 500–750-byte (blank) files in all formats. BMP refused (err 256) in both modes.
  - +opengl trace: export re-renders the scene in a hidden **window** (hwnd 0x60bfc, pixel format 25, X11 client
    window), not a memory DC. No glReadPixels; glGetTexImage only on 4×4 probe textures (GL_BGRA /
    UNSIGNED_INT_8_8_8_8_REV); glCopyPixels/glDrawPixels used for UI overlays.
  - Pixel analysis: output = 3 horizontally squeezed copies; background rows are an ordered-dither pattern of only
    0x99/0xff with 12-byte period; 193 distinct colours overall. Not yet mapped to a specific Wine function; likely
    the GDI read of the GL window (window surface vs. GL drawable) — needs +bitblt/+dib trace filtered by hwnd.
  - Logs: ~/.local/share/solidworks-wine/logs/solidworks-*.log (229 MB with GDI tracing).
- Add-in hang bisection (tests/addin-hang/run.sh): no single add-in hangs open/rebuild/close; all 10 together also
  fine right after loading (open part ~12–16 s, assembly ~9–10 s; same 12 s baseline without add-ins).
- A session with all 10 loaded **froze on its own** afterwards: main UI thread 100% CPU, pure user-space loop
  (0 context switches/s). ptrace_scope=1 blocked attach → user set `kernel.yama.ptrace_scope=0` (temporary).
- **winedbg backtrace of main thread (0x24), 3 samples, consistent:** user32 dispatch of msg **0x222
  WM_MDIACTIVATE** → mfc140u → slduiu+0x94483a → sldprtu+0xa40ab → slduiu+0x93e7e4/+0x93e21c →
  **sldanimateu+0xe1239 → +0xe5cc1** → mfc140u (+0x2b4a43/+0x2b499e collection GetNext) [→ user32 → win32u].
- Disassembly of sldanimateu at RVA 0xe5c60: MFC collection walk `pos = obj->vfunc[0xe0](); while (pos) {
  item = obj->vfunc[0xe8](&pos); process(item); }` — infinite only if the list has a **cycle** (corrupted /
  re-entered during document-window teardown). MotionManager (animation) code, core SOLIDWORKS DLL.
- Bisection redone measuring main-thread CPU 20 s after the last close: none / Motion alone / all 10 together →
  **0%, no spin**. The freeze is **intermittent** (2 occurrences, both with add-ins loaded and after many document
  open/close cycles + add-in load/unload toggles). Probably a re-entrancy/timing difference in Wine's delivery of
  WM_MDIACTIVATE during MDI child destruction.
- `scripts/capture-freeze.sh`: run while frozen to save thread usage + 3 main-thread backtraces.
- Workaround advice: load only needed add-ins at startup; if frozen, `sw-env.sh wineserver -k` (unsaved work lost).

## 2026-12-05 — Session 1l: SOLIDWORKS CAM

- CAM (and Flow Simulation, Plastics, Visualize, eDrawings, 3DX Exchange, marketplace) were **downloaded** by sldIM pass 2
  but never installed (sldIM stopped at SOLIDWORKS "Unzip failed"). MSIs in "SOLIDWORKS Downloads/…/<product>/".
- `scripts/install-extra-msi.sh <msi>`: generic add-on installer (deferred CAs +64, .bat command line, ADDLOCAL=ALL,
  logs redacted, wineserver -k at end).
- CAM attempt 1: 1603 at `SWNotFound` (type 19). SWFOUND comes from FindRelatedProducts via Upgrade table
  `{08C6EE6B-…} 34.0000.0000–34.9999.9999`. **Wine bug:** msi_version_str_to_dword packs with MAKEWORD →
  "34.9999.9999" = 34.15.9999 < installed 34.152.0604; also `INT r = check - comp_ver` overflow.
  `patches/wine/0003-msi-…`: saturate fields, unsigned compare. msi.dll deployed for msiexec.exe only.
- CAM attempt 2: **msiexec-exit=0**, "SOLIDWORKS CAM 2026 SP05.2" registered, 3.0 GB in SOLIDWORKS Corp\SOLIDWORKS CAM;
  add-in "SOLIDWORKS CAM 2026" {CCAC6208-…} cwaddinu.dll loads (swSuccess).
- At SOLIDWORKS start: "SOLIDWORKS CAM detected an issue with SQLite Database Engine". ODBC itself works
  (tests/odbc/odbctest.c, Unicode API: connect/create/insert/select OK; ANSI SQLDriversA/SQLExecDirectA unimplemented
  in Wine). Trace: ADO (msado15) → OLE DB → MSDASQL → SQLDriverConnectW("DSN=(null);") fails.
  **Wine bugs:** (a) msado15 connection_Open ignores the ConnectionString property when called with "" (CAM does
  put_ConnectionString + Open("")); (b) msdasql emits "DSN=(null);" for an empty data source.
  `patches/wine/0004-msado15-…`, `0005-msdasql-…`; 64-bit DLLs deployed for SLDWORKS.exe (+cscript.exe for tests).
  `tests/odbc/adotest.vbs` reproduces: stock Wine OPEN FAILED 0x80004005 → patched: Open OK (state=1);
  Execute then dies inside Wine's msdasql rowset/recordset (separate limitation).
- **User confirmed: no SQLite error, SOLIDWORKS CAM loads** (2026-12-05). Trace: connection_Open ret 0, CAM queries
  FeaDetail etc.; msdasql command_prop_GetProperties returns garbage property sets (vt invalid) — CAM tolerates it so far.
- install.sh: new `extras` stage (CAM). Not yet tested: CAM toolpath generation; Flow Simulation, Plastics, Visualize,
  eDrawings MSIs (downloaded, not installed).

## 2026-12-05 — Session 1m: eDrawings, Flow Simulation, Plastics, Visualize; Electrical assessment

- Installed with scripts/install-extra-msi.sh (all msiexec-exit=0, registered): eDrawings 2026 (Common Files\eDrawings2026),
  Flow Simulation (1.3 GB), Plastics (2.3 GB), Visualize (2.4 GB). Flow showed an InstallShield dialog
  "A SOLIDWORKS Simulation installation already exists in the selected folder" (WISetCorrectINSTALLDIR derives its own
  folder) — non-fatal; script now supports SW_INSTALLDIR to pass the folder and skip that action.
- Add-ins load (swSuccess): Flow Simulation (bin\CFW\FW03.dll), Plastics (SimpoeWorks.dll), Visualize connector
  (.NET), CAM. Pitfall: `wine reg query` output has CRLF — strip \r before using values as paths.
- eDrawings: FileNotFoundException PresentationFramework.Aero2 → scripts/wpf-fixes.sh installs it from the cached
  ndp48 installer (KB4486153 cab, MSIL build) into GAC_MSIL + WPF dirs. Then black WPF popups/shadows on mouse-over
  (user screenshot) → HKCU\Software\Microsoft\Avalon.Graphics DisableHWAcceleration=1. Awaiting user check.
- Visualize: main process runs; PluginHost crashes (FileLoadException) on optional Maya/Alias importers
  (OpenMaya.dll, libalias_api.dll absent on any system without Autodesk). Awaiting user check of window/viewport.
- Electrical: not downloaded. Needs Microsoft SQL Server (bundled Express) + Collaborative Server service; no evidence
  SQL Server Express runs under Wine. Candidate: native mssql-server for Linux (container) + Electrical under Wine.
- Pitfall again: `pkill -f <pattern>` kills the calling shell when the pattern is in its own argv. Use pgrep + /proc cmdline.

## 2026-12-05 — Phases 1–3 (overnight, autonomous)

- Phase 1: `scripts/audit.sh` → docs/AUDIT.md; reflink backups (`scripts/backup.sh`, 4 s, no extra space):
  `20261205-014654-original-working` (state before this phase) and `…-pre-pinned-runtime`.
- Baseline benchmark harness `tests/bench/` (API: cold/warm start, open, rebuild, fps, 100-part assembly, RSS).
- Startup add-ins: CAM/Visualize/Costing/TolAnalyst off by default (CAM prompts blocked the UI and API at every start).
- **Pinned runtime** `wine-11.23-sw1` (Wine 11.23 + staging + all 6 patches, `scripts/build-runtime.sh`, BUILDINFO).
  Validated on a reflink clone (`prefix-rt`): core 21/21, features 7/7 (+3 skips); then **adopted on the main install**
  (`swlinux runtime use`; overlays removed by `scripts/clean-overlays.sh`). No bind mounts / DLL swaps / per-app
  overrides needed any more. Legacy mode remains (`swlinux runtime system` + backup restore).
- Same-conditions benchmark: runtime = legacy on open/rebuild/fps/RSS; **cold start 29.6 → 23.3 s (−21 %)**.
- Prefix update (`wineboot -u`) pitfalls: Mono/Gecko install dialog (now skipped via mscoree,mshtml=); one attempt
  deadlocked against SOLIDWORKS services in the same session (now: 300 s limit + one retry).
- `swlinux` CLI + `swlinux-gui` (zenity) + `tools/swopen` (single instance) + `tools/winlist` (headless dialog check).
