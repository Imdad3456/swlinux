# Troubleshooting

Always start with `swlinux verify`; for a bug report attach `swlinux diagnose` output (serials/e-mails redacted).

| Symptom | Cause | Fix |
|---|---|---|
| SOLIDWORKS window frozen, one CPU core at 100% | intermittent MotionManager (sldanimateu) list loop on window activation | `~/.local/share/solidworks-wine/bin/sw-env.sh wineserver -k`; load fewer add-ins at startup. To help debugging first: `sudo sysctl kernel.yama.ptrace_scope=0; scripts/capture-freeze.sh` |
| "SOLIDWORKS is busy running a command" that never ends | a stuck API/automation call (or the freeze above) | as above |
| Prompts from SOLIDWORKS CAM at every start | CAM set to load at startup | Tools > Add-Ins: untick the right-hand (startup) box for CAM; `swlinux repair` resets defaults |
| Black 3D viewport | Enhanced graphics performance on, or EGL backend | Tools > Options > Performance: untick *Enhanced graphics performance*; `swlinux settings SW_GL=glx` |
| Extrude/feature never finishes, green ✓ does nothing | Wine bug 27403 (capture) | fixed in the pinned runtime; in legacy mode `scripts/build-wine-patches.sh` |
| Crash ~14 s after start (comctl32) | NULL HDM_LAYOUT | fixed in the pinned runtime (patch 0002) |
| Installation Manager: "Could not connect to the SOLIDWORKS server" | wininet discarded buffered data | fixed in the pinned runtime (patch 0001) |
| Installation Manager: "Unzip failed" | InstallSpatialIOP needs the Windows shell zip API | expected; `swlinux install` continues with the direct MSI install |
| CAM: "issue with SQLite Database Engine" | ADO Open("") / MSDASQL DSN | fixed in the pinned runtime (patches 0004/0005) |
| CAM installer: "not a valid version of SOLIDWORKS installed" | msi version-range overflow | fixed (patch 0003) |
| eDrawings: black popups / shadows | WPF Direct3D 9 path | `scripts/wpf-fixes.sh --no-hw-accel` (done by install/repair) |
| eDrawings: FileNotFoundException PresentationFramework.Aero2 | assembly missing from winetricks .NET | `scripts/wpf-fixes.sh` |
| "This application could not be started" (rundll32) during a runtime switch | Wine tries to install Mono/Gecko | click *No*; `swlinux runtime use` now skips them automatically |
| Save As image is garbled/blank | open bug | take a screenshot of the window instead |
| Text in some dialogs uses a different font | Segoe UI replaced by Noto Sans | install Noto fonts (`swlinux deps`) |
| `swlinux check`: OpenGL software-rendered | no GPU driver in use | install/enable your GPU driver; on hybrid laptops try `swlinux settings SW_GPU=discrete` |
| Activation lost after deleting/restoring | activation lives in the prefix | restore the backup on the same machine, or deactivate before removing and reactivate |
| Something broke after an update | | `swlinux backup list` → `swlinux backup restore <name>`; or `swlinux runtime use <previous>` |

## Logs

- `~/.local/share/solidworks-wine/logs/` — install, MSI (redacted), benchmark, test logs
- Debug launch: `SW_LOG=1 ~/.local/share/solidworks-wine/bin/solidworks` (Wine errors to logs/)
- SOLIDWORKS crash reports: `prefix/drive_c/users/<you>/AppData/Local/SolidWorks/CXPA/*.zip`; read the minidump with
  `python3 -I tools/minidump.py <file.dmp>`
