# Installing SOLIDWORKS 2026 on Linux

You need: the official **SolidWorksSetup.exe** (SOLIDWORKS customer portal / your school), your **serial number**,
~60 GB free disk, 16 GB RAM recommended, a GPU with a working OpenGL driver (not llvmpipe), internet access.
Supported edition: SOLIDWORKS 2026 SP5.2 with a serial number (Student / standalone). Nothing in this project
bypasses licensing: you activate online through SOLIDWORKS as on Windows.

## 1. Get the package

Unpack the release (`solidworks-linux-<version>.tar.gz`) anywhere, e.g. `~/solidworks-linux`, then:

```bash
cd ~/solidworks-linux && ./swlinux self-install
```

This installs the `swlinux` command to `~/.local/bin` and a **SOLIDWORKS Linux Setup** menu entry.

## 2. Check the system and install packages

```bash
swlinux check
swlinux deps          # shows and (after you confirm) runs the package install for your distribution
```

On Bazzite/Fedora Atomic `swlinux deps` uses `rpm-ostree install` — reboot afterwards.

## 3. Install

Graphical: start **SOLIDWORKS Linux Setup** from the menu (or `swlinux-gui`).
Command line:

```bash
swlinux install --setup ~/Downloads/SolidWorksSetup.exe
```

Optional: `SW_HOME=/mnt/data/solidworks swlinux install ...` keeps everything (≈40 GB) on another drive.

What happens (each stage is recorded; rerunning `swlinux install` resumes after the last completed stage):

| Stage | What | Your part |
|---|---|---|
| runtime | unpack the pinned Wine runtime (or build it, 20–40 min) | — |
| prefix | Windows 11 prefix, .NET 4.8, fonts, settings | — |
| stage-media | unpack SolidWorksSetup.exe, install WebView2 | — |
| sldim | SOLIDWORKS Installation Manager | **Install on this computer → serial → products → Download and Install.** It may crash after the download or end with "Unzip failed" — both expected. |
| solidworks | direct MSI install with Wine fixes | **enter your serial again** (only passed to msiexec) |
| addins, extras | add-in registration; CAM, eDrawings, Flow Simulation, Plastics, Visualize if downloaded | — |
| launcher | menu entry, icons, file associations | — |

## 4. First start

Start **SOLIDWORKS 2026** from the menu. Choose *Activate automatically over the Internet*, enter your e-mail.
Then `swlinux verify` and, with SOLIDWORKS open, `swlinux test` (automated API test, ~4 min).

## Everyday commands

| Task | Command |
|---|---|
| Start / open files | menu, file manager double-click, or `swlinux launch file.SLDPRT` |
| Check installation | `swlinux verify` |
| Fix configuration | `swlinux repair` (takes a backup first) |
| Settings (GPU, OpenGL backend, DPI) | `swlinux settings` / `swlinux settings SW_GPU=discrete` |
| Backup / rollback | `swlinux backup create`, `swlinux backup list`, `swlinux backup restore NAME` |
| Switch runtime | `swlinux runtime list`, `swlinux runtime use NAME` (application stays installed) |
| Diagnostics for a bug report | `swlinux diagnose` (redacted archive) |
| Remove | deactivate license in SOLIDWORKS, then `swlinux uninstall` (`--purge` deletes the prefix) |
