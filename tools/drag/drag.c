/* drag: synthesize a left-button drag with real input events (SendInput).
 *   drag.exe x1 y1 x2 y2 [steps=20]
 *   drag.exe --tree           list SOLIDWORKS main window descendants: hwnd class rect (screen coords), depth <= 4
 *   drag.exe --at x y         window under a screen point (WindowFromPoint) and its WM_NCHITTEST result
 * Build: x86_64-w64-mingw32-gcc -municode -O2 -s -o ../bin/drag.exe drag.c -luser32 */
#include <windows.h>
#include <stdio.h>
static HWND main_wnd; static int best;
static int count(HWND h){ int n = 0; for (HWND c = GetWindow(h, GW_CHILD); c; c = GetWindow(c, GW_HWNDNEXT)) n += 1 + count(c); return n; }
static BOOL CALLBACK find(HWND h, LPARAM l){ WCHAR cl[64]; GetClassNameW(h, cl, 64);
    if (!wcsncmp(cl, L"Afx:", 4)) { int n = count(h); if (n > best) { best = n; main_wnd = h; } } return TRUE; }
static void tree(HWND h, int depth)
{
    for (HWND c = GetWindow(h, GW_CHILD); c; c = GetWindow(c, GW_HWNDNEXT))
    {
        WCHAR cl[96], t[64]; RECT r;
        if (!IsWindowVisible(c)) continue;
        GetClassNameW(c, cl, 96); GetWindowTextW(c, t, 64); GetWindowRect(c, &r);
        if (r.right - r.left < 3 || r.bottom - r.top < 3) continue;
        wprintf(L"%*ls%p %ls \"%ls\" %ld,%ld-%ld,%ld (%ldx%ld)\n", depth * 2, L"", c, cl, t, r.left, r.top, r.right, r.bottom,
                r.right - r.left, r.bottom - r.top);
        if (depth < 4) tree(c, depth + 1);
    }
}
static void input(DWORD flags, int x, int y)
{
    INPUT in = {0};
    in.type = INPUT_MOUSE;
    in.mi.dx = x * 65535 / (GetSystemMetrics(SM_CXSCREEN) - 1);
    in.mi.dy = y * 65535 / (GetSystemMetrics(SM_CYSCREEN) - 1);
    in.mi.dwFlags = flags | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_MOVE;
    SendInput(1, &in, sizeof(in));
}
/* --find text: all descendants (any depth, visible or not) whose text contains <text> (case-insensitive) */
static const WCHAR *needle;
static BOOL CALLBACK findtext(HWND h, LPARAM l)
{
    WCHAR t[256], cl[96], lt[256], ln[128]; RECT r, pr; HWND p = GetParent(h);
    GetWindowTextW(h, t, 256); GetClassNameW(h, cl, 96);
    lstrcpynW(lt, t, 256); CharLowerW(lt); lstrcpynW(ln, needle, 128); CharLowerW(ln);
    if (!t[0] || !wcsstr(lt, ln)) return TRUE;
    GetWindowRect(h, &r); GetWindowRect(p, &pr);
    wprintf(L"%p %ls \"%ls\" visible=%d style=%08lx rect=%ld,%ld-%ld,%ld parent=%p parentrect=%ld,%ld-%ld,%ld parentvisible=%d parentstyle=%08lx\n",
            h, cl, t, IsWindowVisible(h), (long)GetWindowLongW(h, GWL_STYLE), r.left, r.top, r.right, r.bottom,
            p, pr.left, pr.top, pr.right, pr.bottom, IsWindowVisible(p), (long)GetWindowLongW(p, GWL_STYLE));
    return TRUE;
}

int wmain(int argc, WCHAR **argv)
{
    if (argc > 2 && !wcscmp(argv[1], L"--redraw"))   /* --redraw <hex hwnd> [parent]: repaint that window (or its parent) now */
    {
        HWND h = (HWND)(ULONG_PTR)_wcstoui64(argv[2], NULL, 16);
        if (argc > 3) h = GetParent(h);
        BOOL ok = RedrawWindow(h, NULL, NULL, RDW_INVALIDATE | RDW_ERASE | RDW_UPDATENOW | RDW_ALLCHILDREN);
        wprintf(L"redraw %p -> %d\n", h, ok); return 0;
    }
    if (argc > 2 && !wcscmp(argv[1], L"--find")) { needle = argv[2]; EnumWindows(find, 0); if (main_wnd) EnumChildWindows(main_wnd, findtext, 0); return 0; }
    if (argc > 1 && !wcscmp(argv[1], L"--tree")) { EnumWindows(find, 0); if (main_wnd) tree(main_wnd, 0); return 0; }
    if (argc > 3 && !wcscmp(argv[1], L"--at"))
    {
        POINT p = { _wtoi(argv[2]), _wtoi(argv[3]) }; HWND h = WindowFromPoint(p); WCHAR cl[96] = L"";
        if (h) GetClassNameW(h, cl, 96);
        WCHAR t[96] = L""; if (h) GetWindowTextW(h, t, 96);
        wprintf(L"%p %ls \"%ls\" hittest=%ld exstyle=%lx\n", h, cl, t, h ? (long)SendMessageW(h, WM_NCHITTEST, 0, MAKELPARAM(p.x, p.y)) : 0L,
                h ? (long)GetWindowLongW(h, GWL_EXSTYLE) : 0L);
        for (HWND c = h ? GetWindow(GetParent(h), GW_CHILD) : 0; c; c = GetWindow(c, GW_HWNDNEXT))
        { RECT r; WCHAR ct[64], cc[64]; GetWindowRect(c, &r); if (!PtInRect(&r, p) || !IsWindowVisible(c)) continue;
          GetWindowTextW(c, ct, 64); GetClassNameW(c, cc, 64);
          wprintf(L"   sibling at point (z-order top first): %p %ls \"%ls\" %ld,%ld-%ld,%ld\n", c, cc, ct, r.left, r.top, r.right, r.bottom); }
        return 0;
    }
    if (argc < 5) { wprintf(L"usage: drag x1 y1 x2 y2 [steps]\n"); return 1; }
    int x1 = _wtoi(argv[1]), y1 = _wtoi(argv[2]), x2 = _wtoi(argv[3]), y2 = _wtoi(argv[4]), n = argc > 5 ? _wtoi(argv[5]) : 20;
    input(0, x1, y1); Sleep(300);
    input(MOUSEEVENTF_LEFTDOWN, x1, y1); Sleep(150);
    for (int i = 1; i <= n; i++) { input(0, x1 + (x2 - x1) * i / n, y1 + (y2 - y1) * i / n); Sleep(30); }
    Sleep(150); input(MOUSEEVENTF_LEFTUP, x2, y2); Sleep(300);
    wprintf(L"dragged %d,%d -> %d,%d\n", x1, y1, x2, y2);
    return 0;
}
