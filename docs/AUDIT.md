# Environment audit — 2026-12-05T01:47:19-05:00

## Host
```
PRETTY_NAME="CachyOS"
7.3.6-3.453-cachyos-bc250
session: wayland / KDE
gpu: 01:00.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Cyan Skillfish [BC-250] [1002:13fe]
gl: Max core profile version: 4.6
gl: OpenGL renderer string: AMD BC-250 (radeonsi, gfx1013, ACO, DRM 3.64, 7.3.6-3.453-cachyos-bc250)
gl: OpenGL core profile version string: 4.6 (Core Profile) Mesa 26.3.1-arch3.5.439
ntsync device: present
```

## Wine runtime
```
wine binary: /usr/bin/wine
wine-11.23 (Staging)
prefix: /home/deck/.local/share/solidworks-wine/prefix (26G)
```

Wrapper behaviour (`scripts/sw-env.sh`):
- `export WINEPREFIX="$SW_PREFIX"`
- `export WINEARCH=win64`
- `export WINEDEBUG="${WINEDEBUG:--all}"`
- `export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}winemenubuilder.exe=d"`
- `    BINDS+=(--ro-bind "$so" "$sys")`
- `exec bwrap --dev-bind / / --bind "$NOSYNC" /dev/ntsync "${BINDS[@]}" --die-with-parent -- "$@"`

## Wine source patches
- `patches/wine/0001-wininet-keep-read-buffer-on-InternetSetFilePointer.patch` — wininet: Keep buffered content on InternetSetFilePointer inside the read window.
- `patches/wine/0002-comctl32-header-null-HDM_LAYOUT.patch` — comctl32/header: Fail HDM_LAYOUT with a NULL HDLAYOUT instead of crashing.
- `patches/wine/0003-msi-saturate-version-fields-unsigned-upgrade-compare.patch` — msi: Saturate out-of-range version fields and compare Upgrade versions unsigned.
- `patches/wine/0004-msado15-open-uses-connectionstring-property.patch` — msado15: Use the ConnectionString property when Open() gets an empty string.
- `patches/wine/0005-msdasql-skip-empty-dsn.patch` — msdasql: Don't emit "DSN=(null);" when no data source is set.
- `patches/wine-staging/0001-win32u-no-WM_CAPTURECHANGED-to-same-window.patch` — win32u: Don't send WM_CAPTURECHANGED when the capture window doesn't change.

## Patched files deployed into the prefix / runtime
```
2f82e0dbb43d0591  dlls/i386/msi.dll
713036d1d51b2f8d  dlls/i386/wininet.dll
adc05491c9194b31  dlls/x86_64/comctl32_v6.dll
1abf8a2e102d29f0  dlls/x86_64/msado15.dll
5f7b1795b04953f6  dlls/x86_64/msdasql.dll
98406d3f2c9fc044  dlls/x86_64/msi.dll
6b447a23a16e1fc5  dlls/x86_64/wininet.dll
e57106e9cb005a53  so/win32u.so
replaced: C:/windows/system32/msi.dll.wine-orig
replaced: C:/windows/syswow64/msi.dll.wine-orig
replaced: C:/windows/winsxs/amd64_microsoft.windows.common-controls_6595b64144ccf1df_6.0.2600.2982_none_deadbeef/comctl32.dll.wine-orig
replaced: C:/Program Files/Common Files/System/OLE DB/msdasql.dll.wine-orig
replaced: C:/Program Files/Common Files/System/ADO/msado15.dll.wine-orig
```

## DLL overrides
```
global  *mscoree    REG_SZ    native
global  *msxml6    REG_SZ    native,builtin
global  atl110    REG_SZ    native,builtin
global  concrt140    REG_SZ    native,builtin
global  msvcp110    REG_SZ    native,builtin
global  msvcp140    REG_SZ    native,builtin
global  msvcp140_1    REG_SZ    native,builtin
global  msvcp140_2    REG_SZ    native,builtin
global  msvcp140_atomic_wait    REG_SZ    native,builtin
global  msvcp140_codecvt_ids    REG_SZ    native,builtin
global  msvcr110    REG_SZ    native,builtin
global  vcamp140    REG_SZ    native,builtin
global  vccorlib140    REG_SZ    native,builtin
global  vcomp110    REG_SZ    native,builtin
global  vcomp140    REG_SZ    native,builtin
global  vcruntime140    REG_SZ    native,builtin
global  vcruntime140_1    REG_SZ    native,builtin
cscript.exe\DllOverrides msado15 REG_SZ native,builtin
cscript.exe\DllOverrides msdasql REG_SZ native,builtin
msedgewebview2.exe Version REG_SZ win7
msiexec.exe\DllOverrides msi REG_SZ native,builtin
seek_test.exe\DllOverrides wininet REG_SZ native,builtin
sldBgDwld.exe\DllOverrides wininet REG_SZ native,builtin
sldIM.exe\DllOverrides wininet REG_SZ native,builtin
SLDWORKS.exe\DllOverrides comctl32 REG_SZ native,builtin
SLDWORKS.exe\DllOverrides msado15 REG_SZ native,builtin
SLDWORKS.exe\DllOverrides msdasql REG_SZ native,builtin
startswinstall.exe\DllOverrides wininet REG_SZ native,builtin
startswinstallhelper.exe\DllOverrides wininet REG_SZ native,builtin
```

## Registry modifications made by this project
```
[HKCU\Software\Wine\X11 Driver]
  UseEGL    REG_SZ    N
[HKCU\Software\Wine\WineDbg]
  AlsoDebugProcChild    REG_DWORD    0x0
  AlwaysShowThunks    REG_DWORD    0x0
  BreakAllThreadsStartup    REG_DWORD    0x0
  BreakOnAttach    REG_DWORD    0x0
  BreakOnCritSectTimeOut    REG_DWORD    0x0
  BreakOnDllLoad    REG_DWORD    0x0
  BreakOnFirstChance    REG_DWORD    0x0
  CanDeferOnBPByAddr    REG_DWORD    0x0
  ShowCrashDialog    REG_DWORD    0x0
[HKCU\Software\Wine\Fonts\Replacements]
  Segoe UI    REG_SZ    Noto Sans
  Segoe UI Bold    REG_SZ    Noto Sans
  Segoe UI Historic    REG_SZ    Noto Sans
  Segoe UI Light    REG_SZ    Noto Sans
  Segoe UI Semibold    REG_SZ    Noto Sans
  Segoe UI Semilight    REG_SZ    Noto Sans
  Segoe UI Symbol    REG_SZ    DejaVu Sans
[HKLM\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments]
  *    REG_SZ    --no-sandbox --disable-gpu --disable-gpu-compositing
[HKCU\Software\SolidWorks\SOLIDWORKS 2026\Performance]
  3D PMI Compare Modified Data Color    REG_DWORD    0xffff
  3D PMI Compare Unique Data Color    REG_DWORD    0xff
  Allow Mixed Mode Model    REG_DWORD    0x0
  Angular Tessellation Number    REG_DWORD    0x6
  Assembly Overwrites Part Tessellation    REG_DWORD    0x0
  Auto Curvature Generation    REG_DWORD    0x0
  Auto-resolve lightweight components upon expansion in FeatureManager tree    REG_DWORD    0x1
  Autoload Components    REG_DWORD    0x0
  Autoload Sub Assembly    REG_DWORD    0x1
  Automatically convert drawing views to Draft Quality    REG_DWORD    0x0
  Cap Dynamic Section    REG_DWORD    0x1
  Chamfer Preview Type    REG_DWORD    0x1
[HKCU\Software\Microsoft\Avalon.Graphics]
  DisableHWAcceleration    REG_DWORD    0x1
[HKLM\Software\Microsoft\Windows NT\CurrentVersion]
  CSDVersion    REG_SZ    
  CurrentBuild    REG_SZ    22000
  CurrentBuildNumber    REG_SZ    22000
  CurrentMajorVersionNumber    REG_DWORD    0xa
  CurrentMinorVersionNumber    REG_DWORD    0x0
  CurrentType    REG_SZ    Multiprocessor Free
  CurrentVersion    REG_SZ    6.3
  EditionId    REG_SZ    Professional
  InstallationType    REG_SZ    Client
  ProductName    REG_SZ    Microsoft Windows 11
  SystemRoot    REG_SZ    C:\windows
  UBR    REG_DWORD    0x24c
[HKLM\Software\SolidWorks\AddIns] (entries)
  Title    REG_SZ    Presentation Manager
  Title    REG_SZ    SOLIDWORKS XPS Driver
  Title    REG_SZ    SOLIDWORKS Motion
  Title    REG_SZ    SOLIDWORKS Costing
  Title    REG_SZ    SOLIDWORKS Simulation
  Title    REG_SZ    TolAnalyst
  Title    REG_SZ    SOLIDWORKS Analysis Tools
  Title    REG_SZ    SOLIDWORKS Utilities
[edgeupdate services] 0x4
[serial] 1 value(s) present (not read)
```

## winetricks verbs
```
win11 andale arial comicsans courier georgia impact times trebuchet verdana webdings corefonts msxml6 win11 win11 remove_mono internal remove_mono internal winxp dotnet40 dotnet48 win11 
```

## Installed products
```
- CEF for SOLIDWORKS Applications
- Microsoft .NET Framework 4.8
- Microsoft Visual Basic for Applications 7.1 (x64)
- Microsoft Visual Basic for Applications 7.1 (x64) English
- Microsoft Visual C++ 2022 X64 Additional Runtime - 14.42.34438
- Microsoft Visual C++ 2022 X64 Minimum Runtime - 14.42.34438
- Microsoft Visual Studio Tools for Applications 2022 x64 Hosting Support
- SOLIDWORKS 2026 SP05.2
- SOLIDWORKS CAM 2026 SP05.2
- SOLIDWORKS eDrawings 2026 SP05.2
- SOLIDWORKS Flow Simulation 2026 SP05.2 
- SOLIDWORKS Login Manager
- SOLIDWORKS Plastics 2026 SP05.2
- SOLIDWORKS Visualize 2026 SP05.2
```
