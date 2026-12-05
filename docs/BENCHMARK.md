# Performance report

Reference machine only (CachyOS, AMD BC-250 RDNA2 Mesa 26.3.1, 14 GiB, KDE Wayland). **No Windows baseline was
available**, so numbers compare configurations of this Linux environment against each other. Single runs unless
noted; cold-start times vary by ±3 s between runs, other metrics by a few percent.

## Method

`tests/bench/run.sh <label>` (API-driven, `tests/bench/bench.cs`):
cold start = launch after `wineserver -k` until the SOLIDWORKS API answers; warm start = same, second launch;
part = open `block.SLDPRT` (first document of the session), 20 forced rebuilds, 180 rotated redraws (fps);
assembly = 100-component assembly open, rebuild, 90 rotated redraws; RSS after the run; idle CPU over 10 s.
`tests/bench/report.py logs/bench-*.txt` regenerates the table.

## Runtime and tuning experiments

| Metric | Legacy: system wine-staging + overlays | Pinned runtime sw1 | + ntsync | + .NET ngen | vsync off |
|---|---|---|---|---|---|
| Cold start → API | 28.8 / 29.6 s | 23.3 / 24.1 / 27.2 s | 27.6 s | 24.1 s | 27.2 s |
| Warm start → API | 27.1 / 24.5 s | 24.4 s | 26.8 s | 22.9 s | 27.1 s |
| First part open | 14.6 s | 15.0 s | 14.6 s | 14.7 s | 14.9 s |
| Part rebuild (avg) | 134 ms | 136 ms | 134 ms | 137 ms | 134 ms |
| Part viewport | 25.5–28.4 fps | 25.5 fps | 22.5 fps | 25.4 fps | 25.4 fps |
| 100-part assembly open* | 10.2 s | 10.2 s | 10.2 s | 10.0 s | 10.3 s |
| Assembly rebuild | 287–301 ms | 284 ms | 307 ms | 288 ms | 284 ms |
| Assembly viewport | 19.5–20.4 fps | 19.6 fps | 20.0 fps | 19.1 fps | 19.3 fps |
| SOLIDWORKS RSS | 1.9–2.0 GB | 1.9 GB | 1.9 GB | 1.9 GB | 1.9 GB |
| Idle CPU | 1 % | 1 % | 1 % | 1 % | 1 % |

\* the first baseline run measured 2.5 s because the parts were already loaded in that session; excluded.

Conclusions:
- **Pinned runtime**: same document performance as the legacy setup, somewhat faster start (≈23–27 s vs 29–30 s),
  far fewer moving parts → adopted.
- **ntsync**: stable in this test (core suite 11/11) but no speed-up → stays **off** (it asserted under .NET load before).
- **ngen**: nothing queued; no effect. **vsync off** (`vblank_mode=0`): no effect — viewport rate is not refresh-capped.
- Viewport fps here is the API `RotateAboutCenter + GraphicsRedraw` round-trip rate, not interactive frame rate.

## Compatibility-layer optimisation: WIC component caching (patch 0006)

Stack sampling of the first document open showed SOLIDWORKS loading hundreds of PNG toolbar icons via GDI+, with
Wine's `windowscodecs` re-enumerating the registry for every image (`CreateComponentEnumerator`,
`ComponentInfo_GetGUIDValue`). Caching the category CLSID lists and decoder container formats:

| Same session, prefix clone, 2 runs each | Before | After (0006) |
|---|---|---|
| First part open | 13.7 s | **7.8 / 7.9 s** (−43 %) |
| First assembly open | 10.0 s | **6.0 / 6.0 s** (−40 %) |
| Subsequent part open | 2.2 s | 2.0 s |

Remaining first-open hotspots (smaller): `ShouldAppsUseDarkMode` registry reads, icon conversions
(`GetIconInfo`/`ImageList_ReplaceIcon`), PNG decoding itself, add-in initialisation (Simulation adds ~7 s when it
auto-loads).

## Not measured

Windows baseline; GPU utilisation (no tool for the BC-250 APU in use); large real-world assemblies (> 100 parts);
long-session memory growth; other GPUs/drivers.

## Final: main install on runtime sw3 (2026-12-05)

| Metric | Original setup (system Wine + overlays) | Main install, sw3 |
|---|---|---|
| Cold start → API | 28.8 / 29.6 s | **21.0 s** |
| Warm start → API | 27.1 / 24.5 s | **20.3 s** |
| First part open | 14.6 s | **8.6 s** |
| First 100-part assembly open | 10.2 s | **6.1 s** |
| Part / assembly viewport (API redraw rate) | 25.5–28.4 / 19.5–20.4 fps | 23.6 / 18.6 fps (within run-to-run noise) |
| SOLIDWORKS RSS | 1.9–2.0 GB | 1.9 GB |
