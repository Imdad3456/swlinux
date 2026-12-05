/* winlist: print visible top-level windows of the Wine session (title, class, pid) — for headless diagnosis of
 * dialogs that block automation. "winlist -v" also prints the text of each dialog's child controls
 * (message-box text, button labels). "winlist -press <hwnd> <button text>" clicks a button in that window.
 * Build: x86_64-w64-mingw32-gcc -O2 -s -o winlist.exe winlist.c -luser32 */
#include <windows.h>
#include <stdio.h>
static int verbose;
static BOOL CALLBACK child(HWND h, LPARAM l) {
    WCHAR t[1024], c[128];
    if (!IsWindowVisible(h)) return TRUE;
    GetWindowTextW(h, t, 1024); GetClassNameW(h, c, 128);
    if (t[0]) wprintf(L"    [%ls] %ls\n", c, t);
    return TRUE;
}
static BOOL CALLBACK cb(HWND h, LPARAM l) {
    WCHAR t[512], c[256]; DWORD pid = 0;
    if (!IsWindowVisible(h)) return TRUE;
    GetWindowTextW(h, t, 512); GetClassNameW(h, c, 256); GetWindowThreadProcessId(h, &pid);
    if (!t[0] && !wcscmp(c, L"Shell_TrayWnd")) return TRUE;
    { RECT r; GetWindowRect(h, &r);
      wprintf(L"%p pid=%04lx class=%ls title=%ls rect=%ld,%ld-%ld,%ld style=%lx exstyle=%lx\n", h, pid, c, t, r.left, r.top, r.right, r.bottom, (long)GetWindowLongW(h, GWL_STYLE),
              (long)GetWindowLongW(h, GWL_EXSTYLE)); }
    if (verbose && !wcscmp(c, L"#32770")) EnumChildWindows(h, child, 0);
    if (verbose) {
        GUITHREADINFO gi = { sizeof(gi) };
        DWORD tid = GetWindowThreadProcessId(h, NULL);
        if (GetGUIThreadInfo(tid, &gi))
            wprintf(L"    thread %04lx: active=%p focus=%p capture=%p menuowner=%p movesize=%p flags=%lx%ls%ls%ls%ls\n", tid,
                    gi.hwndActive, gi.hwndFocus, gi.hwndCapture, gi.hwndMenuOwner, gi.hwndMoveSize, gi.flags,
                    gi.flags & GUI_INMENUMODE ? L" INMENUMODE" : L"", gi.flags & GUI_POPUPMENUMODE ? L" POPUPMENUMODE" : L"",
                    gi.flags & GUI_INMOVESIZE ? L" INMOVESIZE" : L"", gi.flags & GUI_SYSTEMMENUMODE ? L" SYSMENUMODE" : L"");
        if (IsWindowEnabled(h) == FALSE) wprintf(L"    DISABLED (a modal dialog owns input)\n");
    }
    return TRUE;
}
static const WCHAR *want; static HWND found;
static BOOL CALLBACK findbtn(HWND h, LPARAM l) {
    WCHAR t[256]; GetWindowTextW(h, t, 256);
    if (!lstrcmpiW(t, want)) { found = h; return FALSE; }
    return TRUE;
}
int wmain(int argc, WCHAR **argv) {
    if (argc > 1 && !wcscmp(argv[1], L"-v")) verbose = 1;
    if (argc > 3 && !wcscmp(argv[1], L"-press")) {
        HWND w = (HWND)(ULONG_PTR)_wcstoui64(argv[2], NULL, 16);
        want = argv[3]; EnumChildWindows(w, findbtn, 0);
        if (!found) { wprintf(L"button not found\n"); return 1; }
        PostMessageW(w, WM_COMMAND, MAKEWPARAM(GetDlgCtrlID(found), BN_CLICKED), (LPARAM)found);
        wprintf(L"pressed\n"); return 0;
    }
    EnumWindows(cb, 0); return 0;
}
