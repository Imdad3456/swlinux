# Known limitations and unresolved issues

Ordered by impact on everyday use. Each entry says what is known, what is not, and the workaround.

## Open bugs

1. **Intermittent freeze of the main window** (seen twice, only with many add-ins loaded and many document
   open/close cycles driven by the API). Main thread spins in `sldanimateu.dll` (MotionManager) walking an MFC list
   during `WM_MDIACTIVATE`; the list appears to contain a cycle. Not reproducible on demand.
   *Workaround:* load only the add-ins you use at startup (CAM, Visualize, Costing, TolAnalyst are off by default).
   If it freezes: `swlinux diagnose` (and `scripts/capture-freeze.sh` with ptrace allowed), then
   `~/.local/share/solidworks-wine/bin/sw-env.sh wineserver -k` (unsaved work is lost).
2. **Loading/unloading add-ins repeatedly in one session** (API LoadAddIn/UnloadAddIn toggling, as the old test suite
   did) has crashed or frozen SOLIDWORKS several times (Toolbox Library load → RPC server gone; MotionManager loop).
   Seen on both the legacy setup and the pinned runtime, most often in the first session after a prefix update.
   Loading each add-in once (Tools > Add-Ins, or the startup list) has been stable. *Advice:* choose add-ins once,
   restart SOLIDWORKS rather than toggling many add-ins on and off.
3. **Image export** (File > Save As .png/.jpg/.tif): screen capture produces a dithered, 3× tiled image; print capture
   produces an empty file. The on-screen view is correct. *Workaround:* screenshot the window (Spectacle, Print).
4. **Enhanced graphics performance** (Tools > Options > Performance) must stay off — viewport turns black
   (SOLIDWORKS issues GL calls without a current context under Wine; unsolved upstream).
5. **First document open in a session** takes ~8–10 s (was ~15 s before patch 0006); later opens ~2 s. Remaining cost:
   UI icon loading (GDI+/WIC, PNG decode), `ShouldAppsUseDarkMode` registry reads, add-in initialisation.
6. **Clipboard Linux → SOLIDWORKS** is expected to work once the SOLIDWORKS window has focus (KWin policy) but is not
   verified; Wine → Linux works.
7. **Weldment structural members via API** and **Simulation solve via API** are not verified (the automated tests
   are marked experimental). Use them interactively and report results.

## Not supported

- **Design tables** — require Microsoft Excel inside the prefix (not provided/tested).
- **SOLIDWORKS Electrical** — needs Microsoft SQL Server (Express) + Collaborative Server service; SQL Server does
  not run under Wine. A native Linux SQL Server in a container is a possible future route.
- **3DEXPERIENCE / Makers sign-in flows** — this project covers the serial (standalone/Student) edition only.
- **Visualize Maya/Alias importers** — need Autodesk libraries (absent on any system without Autodesk products).
- **RealView graphics** — not available on this GPU class through Wine (SOLIDWORKS certifies specific Windows
  drivers); not attempted.

## Portability limits

- Runtime binaries need **glibc ≥ 2.35**; distributions older than Ubuntu 22.04 / Debian 12 are not supported.
- Only one machine (AMD, KDE Wayland, CachyOS) has been tested. NVIDIA, Intel, hybrid GPUs, X11 sessions, GNOME,
  HiDPI scaling and multi-monitor setups are untested.
- No Windows baseline exists for the performance numbers; they compare legacy vs. pinned runtime on Linux only.

## Licensing notes

- Activation is bound to the prefix's FlexNet trusted storage. **Deactivate** (Help > Licenses > Deactivate) before
  deleting a prefix or moving to another computer. Backups restore the activation only on the same machine.
- The project never stores serial numbers: the installer passes it to msiexec from the environment and scrubs logs.
