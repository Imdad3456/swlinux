/* Enumerate installed MSI components the way the SOLIDWORKS Installation Manager does
 * (MsiEnumComponentsW, index 0..n), print every GUID and the elapsed time.
 * Usage: msienum.exe [max]   (progress to stderr every 1000 entries)
 *        msienum.exe check   (MsiEnumComponentsEx contexts, sid buffer sizes, index rules) */
#include <windows.h>
#include <msi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
/* not declared by mingw-w64 msi.h */
UINT WINAPI MsiEnumComponentsExW(LPCWSTR, DWORD, DWORD, WCHAR[39], MSIINSTALLCONTEXT *, LPWSTR, LPDWORD);
static DWORD count_ex(const WCHAR *user, DWORD ctx)
{
    WCHAR guid[39], sid[128];
    DWORD i, len;
    MSIINSTALLCONTEXT c;
    for (i = 0;; i++)
    {
        len = 128;
        if (MsiEnumComponentsExW(user, ctx, i, guid, &c, sid, &len) != ERROR_SUCCESS) return i;
        if (c != MSIINSTALLCONTEXT_MACHINE && c != MSIINSTALLCONTEXT_USERUNMANAGED) { printf("FAIL bad ctx %d\n", c); return i; }
        if ((c == MSIINSTALLCONTEXT_MACHINE) != !sid[0]) { printf("FAIL sid/ctx mismatch\n"); return i; }
    }
}

static int check(void)
{
    WCHAR guid[39], sid[128];
    DWORD len, all, machine, user, simple = 0;
    UINT r;
    int fail = 0;
    all = count_ex(L"S-1-1-0", MSIINSTALLCONTEXT_ALL);
    machine = count_ex(NULL, MSIINSTALLCONTEXT_MACHINE);
    user = count_ex(L"S-1-1-0", MSIINSTALLCONTEXT_USERUNMANAGED);
    while (MsiEnumComponentsW(simple, guid) == ERROR_SUCCESS) simple++;
    printf("all %lu machine %lu user %lu simple %lu\n", all, machine, user, simple);
    if (all != machine + user || simple != all) { printf("FAIL counts\n"); fail++; }
    /* current-user enumeration (NULL sid) */
    printf("current user %lu\n", count_ex(NULL, MSIINSTALLCONTEXT_USERUNMANAGED));
    /* sid buffer too small on a user entry -> ERROR_MORE_DATA with required size */
    len = 1;
    r = MsiEnumComponentsExW(L"S-1-1-0", MSIINSTALLCONTEXT_USERUNMANAGED, 0, guid, NULL, sid, &len);
    printf("small sid buffer: r=%u len=%lu\n", r, len);
    if (user && (r != ERROR_MORE_DATA || len < 2)) { printf("FAIL more_data\n"); fail++; }
    /* skipping an index is invalid */
    MsiEnumComponentsW(0, guid);
    r = MsiEnumComponentsW(2, guid);
    printf("skip index: r=%u\n", r);
    if (r != ERROR_INVALID_PARAMETER) { printf("FAIL skip\n"); fail++; }
    /* user sid with machine context is invalid */
    r = MsiEnumComponentsExW(L"S-1-1-0", MSIINSTALLCONTEXT_MACHINE, 0, guid, NULL, NULL, NULL);
    if (r != ERROR_INVALID_PARAMETER) { printf("FAIL machine+sid r=%u\n", r); fail++; }
    /* past the end */
    for (len = 0; MsiEnumComponentsW(len, guid) == ERROR_SUCCESS; len++);
    r = MsiEnumComponentsW(len, guid);
    printf("past end: r=%u\n", r);
    printf(fail ? "CHECK FAILED\n" : "CHECK OK\n");
    return fail;
}

int main(int argc, char **argv)
{
    if (argc > 1 && !strcmp(argv[1], "check")) return check();
    DWORD max = argc > 1 ? strtoul(argv[1], NULL, 10) : 0xffffffff, i;
    WCHAR guid[39];
    LARGE_INTEGER f, t0, t;
    QueryPerformanceFrequency(&f); QueryPerformanceCounter(&t0);
    for (i = 0; i < max; i++)
    {
        UINT r = MsiEnumComponentsW(i, guid);
        if (r != ERROR_SUCCESS) { if (r != ERROR_NO_MORE_ITEMS) fprintf(stderr, "error %u at %lu\n", r, i); break; }
        printf("%ls\n", guid);
        if (i % 1000 == 999)
        {
            QueryPerformanceCounter(&t);
            fprintf(stderr, "%lu entries, %.1f s\n", i + 1, (double)(t.QuadPart - t0.QuadPart) / f.QuadPart);
        }
    }
    QueryPerformanceCounter(&t);
    fprintf(stderr, "TOTAL %lu entries, %.2f s\n", i, (double)(t.QuadPart - t0.QuadPart) / f.QuadPart);
    return 0;
}
