/* treewalk: time a full GetWindow(GW_CHILD/GW_HWNDNEXT) walk of the SOLIDWORKS main window's descendants,
 * the pattern of MFC's idle-time WM_IDLEUPDATECMDUI broadcast. Build:
 * x86_64-w64-mingw32-gcc -municode -O2 -s -o ../bin/treewalk.exe treewalk.c -luser32 */
#include <windows.h>
#include <stdio.h>
static HWND main_wnd; static int best;
static int count(HWND h){ int n = 0; for (HWND c = GetWindow(h, GW_CHILD); c; c = GetWindow(c, GW_HWNDNEXT)) n += 1 + count(c); return n; }
static BOOL CALLBACK find(HWND h, LPARAM l){ WCHAR cl[64]; GetClassNameW(h, cl, 64);
    if (!wcsncmp(cl, L"Afx:", 4)) { int n = count(h); if (n > best) { best = n; main_wnd = h; } } return TRUE; }
/* --verify N: compare the GetWindow() walk (cached in win32u) with EnumChildWindows (server list) N times */
static HWND list[8192]; static int nl;
static BOOL CALLBACK add(HWND h, LPARAM l){ if (nl < 8192) list[nl++] = h; return TRUE; }
static int walk(HWND h, HWND *out, int n){ for (HWND c = GetWindow(h, GW_CHILD); c; c = GetWindow(c, GW_HWNDNEXT)) { if (n < 8192) out[n++] = c; n = walk(c, out, n); } return n; }
static int cmp(const void *a, const void *b){ ULONG_PTR x = (ULONG_PTR)*(HWND*)a, y = (ULONG_PTR)*(HWND*)b; return x < y ? -1 : x > y; }
static HWND wl[8192];
static int verify(int reps)
{
    int bad = 0;
    for (int i = 0; i < reps; i++)
    {
        int nw; nl = 0;
        main_wnd = 0; best = 0; EnumWindows(find, 0);
        if (!main_wnd) { Sleep(500); continue; }
        nw = walk(main_wnd, wl, 0);
        EnumChildWindows(main_wnd, add, 0);
        qsort(wl, nw, sizeof(HWND), cmp); qsort(list, nl, sizeof(HWND), cmp);
        if (nw != nl || memcmp(wl, list, nw * sizeof(HWND)))
        {   /* re-read both: a real change between the two reads is not a cache error */
            Sleep(50); nl = 0;
            nw = walk(main_wnd, wl, 0); EnumChildWindows(main_wnd, add, 0);
            qsort(wl, nw, sizeof(HWND), cmp); qsort(list, nl, sizeof(HWND), cmp);
        }
        if (nw != nl || memcmp(wl, list, nw * sizeof(HWND)))
        {
            bad++;
            wprintf(L"MISMATCH %d: GetWindow walk %d windows, EnumChildWindows %d\n", i, nw, nl);
        }
        Sleep(200);
    }
    wprintf(L"verify: %d of %d snapshots differed\n", bad, reps);
    return bad != 0;
}

int wmain(int argc, WCHAR **argv)
{
    if (argc > 2 && !wcscmp(argv[1], L"--verify")) return verify(_wtoi(argv[2]));
    int reps = argc > 1 ? _wtoi(argv[1]) : 50, n = 0; LARGE_INTEGER f, a, b;
    EnumWindows(find, 0);
    if (!main_wnd) { wprintf(L"no SOLIDWORKS main window\n"); return 1; }
    QueryPerformanceFrequency(&f); QueryPerformanceCounter(&a);
    for (int i = 0; i < reps; i++) n = count(main_wnd);
    QueryPerformanceCounter(&b);
    wprintf(L"%d windows, %.2f ms per full walk (%d walks)\n", n, (b.QuadPart - a.QuadPart) * 1000.0 / f.QuadPart / reps, reps);
    return 0;
}
