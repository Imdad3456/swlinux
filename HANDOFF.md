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
| Runtimes | `$SW_HOME/runtimes/wine-11.23-sw{1,2,3,4test,4pre,4pre2,4pre3}`; active = symlink `$SW_HOME/runtime-current` |
| Wine source + build tree | `$SW_HOME/src/runtime/wine` (patched in place), `$SW_HOME/src/runtime/build` |
| Backups (btrfs reflink, `swlinux backup list`) | `$SW_HOME/backups/` — latest `*-pre-sw4`, `*-pre-sw3`, `*-original-working` |
| Installed CLI | `~/.local/bin/swlinux` -> `$SW_HOME/app/current/swlinux` (app copy is release 0.9.0, older than the repo) |
| Logs / profiles | `$SW_HOME/logs/` (launcher with `SW_LOG=1`, `profile-*`), repo `logs/` (test runs, git-ignored) |

## Current state of the owner's install

- Runtime **`wine-11.23-sw4pre3`** (main prefix), `swlinux verify` clean. Rollback: `swlinux runtime use wine-11.23-sw4pre2`
  (or `sw3`), full rollback: `swlinux backup restore <name>-pre-sw4`.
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

1. **Deploy the validated sw4 build when SOLIDWORKS is closed.** Clean `wine-11.23-sw4` built from the pinned Wine
   and staging tags with all ten project patches and a glibc 2.35 requirement. On the clone: core 11/11, features
   7/7 (+3 intentional skips), add-ins 11/11, CAM loaded with a part open and stayed up for 60 s, and ADO/ODBC
   47/47. Before testing, the fresh runtime needed an explicit `wineboot -u` on the clone with
   `WINEDLLOVERRIDES=mscoree,mshtml=`. The installer integration suite passed 18/18 from the unpacked release.
   Both verified archives and their checksums are in `$SW_HOME/dist/sw4/`. The main prefix still runs sw4pre3.
   With SOLIDWORKS closed, use this checkout's `./swlinux backup create pre-sw4-final`, then
   `./swlinux runtime install "$SW_HOME/dist/sw4/wine-11.23-sw4-x86_64.tar.xz"`. Verify before running
   `./swlinux self-install`. The checkout's backup command excludes SOLIDWORKS crash reports.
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
