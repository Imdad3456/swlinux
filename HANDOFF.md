# Handoff — SOLIDWORKS 2026 Student on Linux (Wine) — 2026-12-05

Read this first, then `PROGRESS.md` (long development log) and `README.md`. Everything below was tested
unless marked otherwise.

## Rules from the owner (keep them)

- Legitimate Student license only. Never bypass licensing/activation. Never print, log or commit the serial,
  e-mail or tokens. **SOLIDWORKS crash reports contain the serial** (`AppData/Local/SolidWorks/CXRS/*.xml`,
  `SolidWorksPerformance.log` inside `CXPA/*.zip`). Never copy crash reports, including in backups or diagnostics.
- Ask before sudo / system-wide changes. The owner installs packages himself.
- Experiments on the clone prefix, not the main install. Back up before changing the main install.
- Don't call something working until tested. Revert regressions. Benchmark performance changes.
- The owner uses SOLIDWORKS while you work: **never touch the main prefix's Wine session while SOLIDWORKS is
  open** (no `wineserver -k`, no runtime switch). Check first (see "Is SOLIDWORKS running").

## Where things are

| What | Path |
|---|---|
| Repository (this file) | durable copy: `~/.local/share/solidworks-wine/src/swlinux` (git clone; the original lives in a session scratch folder that will be deleted) |
| State root (`SW_HOME`) | `~/.local/share/solidworks-wine` |
| Main prefix (owner's install) | `$SW_HOME/prefix` |
| Experiment prefix (reflink clone of main, 12:25 today) | `$SW_HOME/prefix-rt` |
| Runtimes | `$SW_HOME/runtimes/wine-11.23-sw{1,2,3,4test,4pre,4pre2,4pre3}`; and final `wine-11.23-sw4`; active = symlink `$SW_HOME/runtime-current` |
| Wine source + build tree | `$SW_HOME/src/runtime/wine` (patched in place), `$SW_HOME/src/runtime/build` |
| Backups (btrfs reflink, `swlinux backup list`) | `$SW_HOME/backups/` — latest `*-pre-sw4`, `*-pre-sw3`, `*-original-working` |
| Installed CLI | `~/.local/bin/swlinux` -> `$SW_HOME/app/current/swlinux` (app copy is release 0.9.0, older than the repo) |
| Logs / profiles | `$SW_HOME/logs/` (launcher with `SW_LOG=1`, `profile-*`), repo `logs/` (test runs, git-ignored) |

## Current state of the owner's install

- Runtime **`wine-11.23-sw4`** (main prefix). After the switch Wine reported 11.23 Staging and SOLIDWORKS and
  all five installed add-ons were registered. The owner launched SOLIDWORKS and the running process loaded sw4 libraries.
  Rollback: `swlinux runtime use wine-11.23-sw4pre3`; full rollback: `swlinux backup restore 20261205-162803-pre-sw4-final`.
- `sw4pre3` = the released `sw3` build + DLLs rebuilt from the same tree with patches **0007, 0008, 0009**
  (msdasql.dll, msado15.dll, win32u.so). It is an *interim* runtime, see task 1.
- Confirmed by the owner today: CAM loads and works; Simplified Interface setting persists; window can be
  restored/resized (fullscreen lock fixed).
- Hidden validation of the DLL set (before 0009): core 11/11, features 7/7 (+3 skips by design), add-ins 11/11,
  CAM with a document open, ADO/ODBC 47 checks. Full clone rerun with 0009 (sw4pre3):
  core 11/11, features 7/7 (+3 skips), add-ins 11/11, CAM loaded with a part open and stayed up for 60 s, ADO/ODBC 47/47.

## Today's fixes (patches/wine/)

| Patch | Problem | Fix |
|---|---|---|
| 0007 msdasql | CAM crashed SOLIDWORKS on load with a document open. Its TechDB uses ADO -> MSDASQL -> SQLite ODBC; Wine's provider had `OpenRowset`, accessors, `GetNextRows`/`GetData` as stubs | Implemented (rows cached as VARIANTs, converted with oledb32 IDataConvert). Also fixed upstream bugs: `ICommandProperties::GetProperties(ids)` wrong indices + uninitialized DBPROPs (crash in ADO `close_recordset` -> `VariantClear`), statements of failed / non-row executes never freed (driver crashed on disconnect); SQL text is not treated as a table name |
| 0008 msado15 | Stubs returning E_NOTIMPL (CAM's #import smart pointers throw): `Command.Execute`, `NamedParameters`, `Parameters.Item/Delete`, transactions, misc properties; Command not accepted as Recordset source | Implemented (parameters substituted as SQL literals for `?`). By-ref VARIANTs (VBScript/VBA) are dereferenced into **locals only** — on x64 a by-value VARIANT parameter is the caller's copy, writing into it caused a double release |
| 0009 win32u | SOLIDWORKS (custom title bar: no WS_CAPTION, has WS_THICKFRAME + min/max boxes) was flagged fullscreen when maximized -> KWin locked it to the whole monitor, no resize; probably also the "clicks stop until I click out and back in" issue | Such windows are not flagged fullscreen |

Earlier patches 0001–0006 and staging 0001 are described in README.md.

## Open tasks (priority order)

1. **sw4 deployed.** Clean build from the pinned Wine and staging tags with all ten project patches and a
   glibc 2.35 requirement. On the clone: core 11/11, features 7/7 (+3 intentional skips), add-ins 11/11, CAM
   loaded with a part open and stayed up for 60 s, and ADO/ODBC 47/47. The unpacked release passed 18/18
   installer checks. Verified archives and checksums are in `$SW_HOME/dist/sw4/`. The main install was backed
   up with crash reports excluded, switched to sw4, and the installed CLI now targets revision 4. If
   `clean-overlays.sh` stalls on the first Wine command after a fresh switch, finish the bounded
   `wineboot -u` with `WINEDLLOVERRIDES=mscoree,mshtml=` before retrying the cleanup.
2. **Dropped clicks resolved.** The owner confirmed on 2026-12-05 that clicks work normally after patch 0009.
   If it recurs, investigate XWayland focus via `_NET_WM_STATE` (`xprop`), `UseTakeFocus`
   (HKCU\Software\Wine\X11 Driver), and winex11 focus handling. `tools/bin/winlist.exe -v` prints
   active/focus/capture/menu state per thread.
3. **Menus / UI feel laggy.** `tools/profile-hotspots.sh 40` (perf; the owner uses the menus while it samples).
   Finding so far: SOLIDWORKS' main thread is busy only ~16 % — it *waits*, mostly on wineserver round trips
   (`__wine_syscall_dispatcher`, `server_select`). Next: profile the main prefix's **wineserver process**
   at the same time (`perf record -p <wineserver pid>`), and X11 round trips. Known small hotspots: `halftone_888`
   (HALFTONE StretchBlt), icon conversions, `ShouldAppsUseDarkMode` registry reads. Note: the profiler's winedbg
   module map failed on the last run (`.modules` empty) — SOLIDWORKS DLLs then show as "anon"; fix that first
   (probably the winedbg pid lookup; SOLIDWORKS' Windows pid was 0x804).
4. Garbled image export (PNG/JPG) and garbled Recent Documents thumbnails on the Welcome screen — likely the
   same cause (GL readback / WIC encode). Print-to-image gives blank files.
5. Intermittent freeze in sldanimateu (Motion) on WM_MDIACTIVATE (see PROGRESS.md).
6. Not verified via API: weldment structural member, Simulation solve. Electrical not installed (needs SQL Server).
7. Housekeeping: restore `sudo sysctl kernel.yama.ptrace_scope=1` (owner runs it); update PROGRESS.md summary;
   the "learn how to turn off simplified interface" link in SOLIDWORKS did nothing (not investigated; links go
   through winebrowser -> xdg-open -> Firefox, which is configured).

## How to test without disturbing the owner

- `tests/headless.sh` (sourced by the test scripts) runs test SOLIDWORKS instances on an invisible Xvfb display
  `:77` and **refuses to attach to a Wine session that runs on another display** (the owner's). It shuts its own
  session down on exit. Callers must set `HERE` to the repo root.
- `tests/validate-runtime.sh` — core + features + add-ins + CAM with a document open + ADO/ODBC, one run.
- `tests/camcrash/run.sh [--new|--nodoc]` — CAM load repro; answers the "problems last time you loaded" prompt;
  profiles automatically if loading takes > 90 s.
- `tests/odbc/adotest2.vbs` — 47 ADO -> MSDASQL -> SQLite checks (run with `wine cscript //nologo`).
- Rebuild a single DLL: `make -C $SW_HOME/src/runtime/build dlls/<name>/all`, copy the result (strip with
  `x86_64-w64-mingw32-strip --strip-debug`) into a *copy* of a runtime (`cp -a --reflink=always`), test, then
  regenerate the patch with `diff -u` against the pre-change copy and commit it.
- Crash analysis: SOLIDWORKS writes `CXPA/<session>.zip` with a minidump and a `<RAWSTACK>` line; `tools/minidump.py`
  decodes the dump; resolve Wine frames with `x86_64-w64-mingw32-addr2line -f -e $SW_HOME/src/runtime/build/dlls/<dll>/x86_64-windows/<dll>.dll 0x<ImageBase+offset>`.

## Pitfalls that cost time today

- `pgrep -f`/`pkill -f` match their own shell command line (self-kill, false "alive"). Select processes by
  `/proc/<pid>/cmdline` starting with `C:` and by `WINEPREFIX` in `/proc/<pid>/environ`.
- bubblewrap `--die-with-parent`: SOLIDWORKS dies when the script that started it exits — keep the starting
  script alive for the whole test.
- A command that *starts* a Wine session keeps its stdout pipe open (wineserver/services inherit it) -> `| tail`
  never returns. Start the session first with output to /dev/null.
- The shell is zsh: `set -- $var` does not word-split; use `bash -c` for such loops.
- SOLIDWORKS only saves UI settings on a clean exit (File > Exit); killing the session loses them.
- `wine cscript`: `WScript.StdOut` is not implemented — use `WScript.Echo`.
- Never edit a script while a background job is executing it.

## Update 2026-12-05 evening (Claude): UI lag

- Measured: SOLIDWORKS UI thread 72 % of a core while using menus (`tools/cpu-split.sh`); wineserver 27 %,
  KWin 23 %, Xwayland 11 %. Stack samples (`tools/stack-sample.sh`) showed MFC's idle-time
  `SendMessageToDescendants` (WM_IDLEUPDATECMDUI) walking ~600 windows, one wineserver `get_window_tree` request
  per `GetWindow()` step.
- **Patch 0010** (server + win32u, protocol 989 -> 990): server bumps `desktop_shm_t.tree_serial` on any window-tree
  link change; win32u caches `get_window_tree` replies (not owner) while the serial is unchanged.
  `tools/bin/treewalk.exe` on the clone: sw4 10.0-11.9 ms per full walk, with 0010 0.15-0.22 ms.
  Full `tests/validate-runtime.sh` passed (core 11/11, features 7/7+3, add-ins 11/11, CAM, ADO 47/47).
- Main install now runs interim **`wine-11.23-sw5pre`** (= sw4 + rebuilt wineserver, ntdll.so, win32u.so).
  Backup `*-pre-sw5`. Rollback: `swlinux runtime use wine-11.23-sw4`.
- TODO: proper from-source sw5 (`RUNTIME_REV=5`, patches 0001-0010), owner's subjective check; next lag candidates:
  wineserver hit-testing per mouse move (`is_point_in_window`), `get_window_list` (EnumChildWindows), registry reads.

## Update 2026-12-05 evening (Claude): invisible checkboxes / fillet preview

- Missing PropertyManager options (e.g. Fillet: Show selection toolbar, Tangent propagation, Full/Partial/No
  preview, Multi Radius Fillet) were **invisible checkbox/radio buttons**: the controls exist, are visible and on
  top (`tools/bin/drag.exe --find/--at`), but Wine's built-in `aero.msstyles` draws them blank. With
  `ThemeActive=0` (classic controls) everything renders. The fillet "preview never shows" was the invisible
  radio group defaulting to *No preview*. Same on sw4 and sw5 (not caused by patch 0010).
- Applied to the main prefix and to `scripts/setup-prefix.sh`. Root cause in Wine's uxtheme button drawing not
  investigated (follow-up: why aero.msstyles parts BP_CHECKBOX/BP_RADIOBUTTON paint nothing for these buttons).
- Panel/popup resizing: Wine's SC_SIZE loop works (verified with an instrumented win32u, runtime
  `wine-11.23-sizedbg`, logs `SIZEDBG`); failures are intermittent ("stuck at default size until a big drag").
  Not root-caused yet.
- Panel "sticks at default size": owner can reproduce by approaching the default width slowly - it snaps.
  The instrumented size loop logged 862 WM_MOUSEMOVEs in one session, none filtered, positions tracking 1 px
  steps: Wine delivers the drag correctly; the snap is SOLIDWORKS' own WM_SIZING logic. Treat as app behaviour.
- Smeared shadow in the viewport: only with View > Display > *Shadows In Shaded Mode*; gone when off,
  *Ambient Occlusion* renders fine. No GL errors in the log. Workaround: shadows off, AO on. Root cause (shadow
  map precision / blur pass on Mesa radeonsi) needs an apitrace capture - not done.

## Update 2026-12-05 night (Claude)
- **Patch 0011** (win32u): memory-DC OpenGL readback assumed 32 bpp and inherited the app's pixel-store state;
  SOLIDWORKS image export (PNG/JPG) and file preview thumbnails use 24 bpp memory DCs -> sheared/repeated images.
  Fixed and verified on the clone (`tests/camcrash/export.cs`, `docs/export-after-0011.png`). Test runtime
  `wine-11.23-sw6test` = sw5test + win32u with 0011. Not yet on the main install.
- **Session reaper** (`scripts/session-reaper.sh`, installed as `bin/session-reaper`, started by the launcher after
  SOLIDWORKS exits): ends the Wine session with `wineboot --shutdown` once no application ran for 90 s
  (`SW_SESSION_GRACE`). Installed on the main install. Tested on the clone.
- **Network**: Flow Remote Solver (`RemoteSolverDispatcher`) and Visualize Queue Server set to manual start on main +
  clone (`register-addins.sh` for new installs). A fresh session now has no listening TCP ports.
- **Theme (invisible checkboxes) root cause — ruled out so far** (instrumented comctl32_v6, runtime
  `wine-11.23-cbdbg`): CB_ThemedPaint runs for every PropertyManager checkbox/radio with NM_CUSTOMDRAW cdrf 0 (no
  skip/erase), into a normal window DC (OBJ_DC, WindowFromDC = the button, 32 bpp surface, correct screen origin,
  full clip box); no uxtheme errors; not dark mode (AppsUseLightTheme absent = light; SOLIDWORKS calls the
  SetPreferredAppMode(1) stub). Yet nothing shows. Next step would be checking the pixels DrawThemeBackground /
  DrawThemeText write (alpha/blend) or whether something repaints the area afterwards. Workaround in place:
  ThemeActive=0.
- "Show how to turn off the Simplified Interface" link: an in-app guidance action (string in sldresu.dll), not a
  URL; moot once the simplified interface is off (the notice only shows while it is on). Not pursued.
- **Main install now on `wine-11.23-sw6pre`** (= sw5pre + win32u with 0011; wineserver/ntdll/win32u identical to
  the validated `sw6test`). Backup `*-pre-sw6`. Rollback: `swlinux runtime use wine-11.23-sw5pre`.
  sw6test validation: core 11/11, features 7/7+3, add-ins 11/11, CAM, ADO 47/47; export check passes.
- `tests/swtest/check-export.py` replaces the inline export check, which ignored PNG row filters and reported a
  correct image as 95 % black (the old garbled image passed it).
- From-source build still owed: `RUNTIME_REV=6`, patches 0001-0011 (+ staging 0001).
- Motion freeze: `tests/addin-hang/hang.cs` with cmotionsw.dll (load Motion, open/rebuild/close part + assembly)
  3 rounds on sw6test, hidden: no freeze, UI thread 0 % after closing the documents. Earlier the same scenario hung
  in sldanimateu's window-list walk; plausibly helped by patch 0010, but not proven - keep watching.

## Handoff 2026-12-05 late (Claude -> next agent): owner's priorities now
The owner wants it to look and behave like original SOLIDWORKS (modern theme back), shadows fixed, and
**SOLIDWORKS Electrical** running. Main install: runtime `wine-11.23-sw6pre`, ThemeActive=0 (classic workaround).

### 1. Modern theme / invisible checkboxes - almost solved
- **Proven cause:** comctl32_v6 `CB_ThemedPaint` calls `DrawThemeParentBackground(hwnd, hdc, NULL)`; with that call
  skipped (debug runtime `wine-11.23-thdbg`, env `CB_NO_PARENT_BG=1`, test prefix `prefix-rt2` = copy of backup
  `*-pre-sw5` with ThemeActive=1) the Fillet PropertyManager shows all checkboxes/radios **with the modern theme**
  (screens: `$SW_HOME/logs/theme-ab.png`, left = fixed). Normal path = blank.
- Ruled out: parent over-painting (parent 0x20e26 style 0x52000044 has WS_CLIPCHILDREN), custom-draw skips (cdrf 0),
  wrong DC (OBJ_DC, correct origin), dark mode.
- **Next step (not yet built):** Wine's `DrawThemeParentBackground` (dlls/uxtheme/draw.c) sends WM_ERASEBKGND +
  WM_PRINTCLIENT to the parent with the child's DC and restores only the viewport origin (clip only when prc != NULL;
  checkboxes pass NULL). SOLIDWORKS' parent very likely leaves DC state changed (clip region / map mode / etc.), so
  the button's own drawing is lost. Fix candidate: wrap the body in `int saved = SaveDC(hdc); ... RestoreDC(hdc, saved);`
  (Windows behaves as if the DC state is preserved). Build `make -C $SW_HOME/src/runtime/build dlls/uxtheme/all`,
  copy `dlls/uxtheme/x86_64-windows/uxtheme.dll` (+ i386) into a reflink copy of `wine-11.23-sw6test`, run
  `$SW_HOME/logs/theme-test.sh` (TAG=..., uses prefix-rt2, display :78; script is in /tmp - recreate from
  `$SW_HOME/logs/cbdbg.sh` if gone) and look at the screenshot crop around the Fillet PropertyManager.
  If it works: patch 0012 (uxtheme), validate (`tests/validate-runtime.sh` on the clone), then set ThemeActive=1 on the
  main prefix and remove the ThemeActive=0 line from `scripts/setup-prefix.sh`. Message spy log of one run:
  `/tmp/claude-1000/cbdbg.log` (+message, 116 MB) if you want to see exactly what the parent does on WM_PRINTCLIENT.
- **Prior art:** ezeren76neptune/solidworks-wine patches exactly this ("blank check boxes (uxtheme
  DrawThemeParentBackground)", see docs/research.md) - read their uxtheme change before writing 0012. The same
  project also fixes symptoms we have not checked here: number boxes keeping one digit (winex11 focus),
  PropertyManager group headers vanishing (win32u HWND_TOPMOST child), stuck tooltips, S-key bar black block.
- Debug artifacts to delete afterwards: runtimes `wine-11.23-{cbdbg,thdbg,sizedbg}`, `prefix-rt2`.

### 2. Shadows In Shaded Mode (smeared) - not started
Only on the real GPU (radeonsi); the hidden display uses llvmpipe. Needs an apitrace capture on the owner's desktop
(SW_LOG-style launch with apitrace wrapper or `WINEDEBUG=+opengl` around the shadow pass). Workaround: shadows off,
Ambient Occlusion on.

### 3. SOLIDWORKS Electrical - plan, not started
Electrical needs Microsoft SQL Server (Express) for its collaborative database; SQL Server inside Wine is not viable.
Plan: run Microsoft's official **SQL Server for Linux** natively in a container (podman/docker; owner must install
with sudo: e.g. `sudo pacman -S podman`), `mcr.microsoft.com/mssql/server:2022-latest` with a local-only port
(`-p 127.0.0.1:1433:1433`) and a strong SA password chosen by the owner (never log it). Then select Electrical in the
Installation Manager (sldIM via `scripts/run-sldim.sh`) and choose "use an existing SQL Server instance"
(127.0.0.1,1433). Expect further Wine gaps (Electrical uses ADO/ODBC to SQL Server - patches 0007/0008 cover MSDASQL
only; it may use SQLOLEDB/MSOLEDBSQL native providers which Wine does not have - check early).

### 4. Still owed
- From-source runtime build: `RUNTIME_REV=6`, patches 0001-0011 (+0012 theme if done), then release package.
- Panel snapping: treated as SOLIDWORKS behaviour (Wine delivers every drag event).
- Framework laptop: model/CPU/GPU/distro unknown; owner must deactivate the Student license on this PC first
  (Help > Licenses > Deactivate) before activating there.
- BMP export fails (err 256) - PNG/JPG work. Not investigated.
- Pitfalls: see top of this file; never `wineserver -k` the main prefix while SOLIDWORKS runs (use
  `wineboot --shutdown`); don't edit scripts that a running job executes; `grep` into files buffers - avoid pipes
  when waiting for "READY" lines.

## Codex follow-up — modern theme and Radeon shadow repro

- On prefix-rt2 with ThemeActive=1, SaveDC/RestoreDC alone and an explicit client clip still left
  the Fillet controls blank. Suppressing only the parent's WM_PRINTCLIENT made them visible.
  Suppressing only WM_ERASEBKGND did not. Instrumentation also showed RestoreDC failing after
  parent's drawing in six cases, so restoring the original button DC was insufficient.
- Patch 0012 buffers the parent's painting in comctl32_v6's themed checkbox/radio paint path.
  This preserves both background paint messages and keeps the button's own drawing on its
  original DC. Both architectures built. On the hidden clone, Fillet showed the selection toolbar
  and tangent propagation checkboxes, all three preview radio buttons, and Multi Radius Fillet.
- Clean `wine-11.23-sw6` built and deployed on the main prefix with ThemeActive=1. The clone passed core
  11/11, features 7/7 (+3 intentional skips), add-ins 11/11, CAM with a part open, and ADO/ODBC 47/47.
  The clean build also displayed the modern Fillet controls, and clicking Partial preview drew the
  preview in the viewport. Unpacked release installer checks passed 18/18. Archives and checksums:
  `$SW_HOME/dist/sw6/`. Main backup: `20261205-193237-pre-sw6-final`. Rolled-out runtime and registrations
  verified. Rolling back to sw6pre also requires reapplying the classic ThemeActive=0 workaround.
  The regular clone exercised actual add-in loads. On prefix-rt2, CAM, Toolbox Library and FeatureWorks
  report AlreadyLoaded with both the old and new runtime.
- Gamescope's headless backend exposes the real Radeon renderer to a separate Wine clone.
  The SOLIDWORKS API toggled Shadows In Shaded Mode successfully on that clone. Capture the
  compositor output via its PipeWire stream, because X11 root capture on this backend is blank.
  Shadows on/off showed a soft shadow under the test part and assembly. The owner's smear was not
  reproduced. RealView stayed off when requested by the API on the test setup.
- Electrical: owner installed Podman. A separate VFS store avoided the Btrfs/overlay error; the SQL Server
  2022 image downloaded, but pasta failed because the running kernel's tun module is absent from disk.
  The provided SQL setup script now uses host networking with an explicit 127.0.0.1 bind and verifies
  the listener. No SQL Server readiness or Electrical install has been verified yet.

## 2026-12-06 — Installation Manager "Detecting client installations" took hours (patch 0013)

- Cause: Wine's `MsiEnumComponentsEx` re-walked the UserData registry from index 0 for every index (O(n^2)).
  sldIM enumerates all components (prefix-rt2: 32196 = 11106 machine + 21090 user); the previous run spent
  20:17 -> 22:47 in that step. `tests/msienum/msienum.exe`: first 3000 entries 54 s on sw6 (~1.7 h for all).
- Fix: patch 0013 collects the list once at index 0. Patched runtime: 0.33 s for all 32196, first 3000 GUIDs
  identical in order to sw6, per-context counts match system.reg, `msienum.exe check` OK (ERROR_MORE_DATA sid
  size, skipped index -> ERROR_INVALID_PARAMETER, machine+sid invalid).
- Interim runtime `wine-11.23-sw7pre` = sw6 + msi.dll from 0013. Used only on prefix-rt (Electrical test);
  main prefix still sw6. Next from-source build: `RUNTIME_REV=7` with 0001-0013.
- Electrical on prefix-rt: first attempt let sldIM install SQL Server Express inside Wine -> "Specified cast is
  not valid" (SQL setup summary exit -2068774911). MSOLEDBSQL 19 installed fine. Retry choosing "existing SQL
  Server instance" = the podman SQL Server for Linux on 127.0.0.1,1433 (container
  `swlinux-electrical-sql-loopback`, podman `--root $SW_HOME/electrical-containers`).
- Note: the IM's `Installation Logs` folder contains a file whose name embeds the serial. Never copy it.
