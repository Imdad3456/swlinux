/* clip: get/set the Windows clipboard (Unicode text) — clipboard interop test. clip.exe get | clip.exe set TEXT */
#include <windows.h>
#include <stdio.h>
#include <string.h>
int wmain(int argc, wchar_t **argv) {
    if (argc >= 3 && !wcscmp(argv[1], L"set")) {
        size_t n = (wcslen(argv[2]) + 1) * sizeof(WCHAR); HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, n);
        memcpy(GlobalLock(h), argv[2], n); GlobalUnlock(h);
        if (!OpenClipboard(NULL)) return 2; EmptyClipboard(); SetClipboardData(CF_UNICODETEXT, h); CloseClipboard();
        Sleep(1500); return 0;   /* keep the owner alive briefly so the host can fetch it */
    }
    if (!OpenClipboard(NULL)) return 2;
    HANDLE h = GetClipboardData(CF_UNICODETEXT);
    if (h) { wprintf(L"%ls\n", (WCHAR *)GlobalLock(h)); GlobalUnlock(h); }
    CloseClipboard(); return h ? 0 : 1;
}
