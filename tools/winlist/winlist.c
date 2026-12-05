/* winlist: print visible top-level windows of the Wine session (title, class, pid) — for headless diagnosis of
 * dialogs that block automation. Build: x86_64-w64-mingw32-gcc -O2 -s -o winlist.exe winlist.c */
#include <windows.h>
#include <stdio.h>
static BOOL CALLBACK cb(HWND h, LPARAM l) {
    WCHAR t[512], c[256]; DWORD pid = 0;
    if (!IsWindowVisible(h)) return TRUE;
    GetWindowTextW(h, t, 512); GetClassNameW(h, c, 256); GetWindowThreadProcessId(h, &pid);
    if (!t[0] && !wcscmp(c, L"Shell_TrayWnd")) return TRUE;
    wprintf(L"%p pid=%04lx class=%ls title=%ls\n", h, pid, c, t);
    return TRUE;
}
int main(void) { EnumWindows(cb, 0); return 0; }
