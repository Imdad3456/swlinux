/* treewalk: time a full GetWindow(GW_CHILD/GW_HWNDNEXT) walk of the SOLIDWORKS main window's descendants,
 * the pattern of MFC's idle-time WM_IDLEUPDATECMDUI broadcast. Build:
 * x86_64-w64-mingw32-gcc -municode -O2 -s -o ../bin/treewalk.exe treewalk.c -luser32 */
#include <windows.h>
#include <stdio.h>
static HWND main_wnd; static int best;
static int count(HWND h){ int n = 0; for (HWND c = GetWindow(h, GW_CHILD); c; c = GetWindow(c, GW_HWNDNEXT)) n += 1 + count(c); return n; }
static BOOL CALLBACK find(HWND h, LPARAM l){ WCHAR cl[64]; GetClassNameW(h, cl, 64);
    if (!wcsncmp(cl, L"Afx:", 4)) { int n = count(h); if (n > best) { best = n; main_wnd = h; } } return TRUE; }
int wmain(int argc, WCHAR **argv)
{
    int reps = argc > 1 ? _wtoi(argv[1]) : 50, n = 0; LARGE_INTEGER f, a, b;
    EnumWindows(find, 0);
    if (!main_wnd) { wprintf(L"no SOLIDWORKS main window\n"); return 1; }
    QueryPerformanceFrequency(&f); QueryPerformanceCounter(&a);
    for (int i = 0; i < reps; i++) n = count(main_wnd);
    QueryPerformanceCounter(&b);
    wprintf(L"%d windows, %.2f ms per full walk (%d walks)\n", n, (b.QuadPart - a.QuadPart) * 1000.0 / f.QuadPart / reps, reps);
    return 0;
}
