/* msisql: run SQL against an MSI database through Wine's msi.dll.
 *   msisql.exe <db.msi> "SELECT ..."            prints rows, tab-separated
 *   msisql.exe <db.msi> "UPDATE ..." ["..."]     executes and commits
 * Build: x86_64-w64-mingw32-gcc -municode -O1 -o msisql.exe msisql.c -lmsi
 */
#include <windows.h>
#include <msi.h>
#include <msiquery.h>
#include <stdio.h>
#include <wchar.h>

static int run(MSIHANDLE db, const wchar_t *sql)
{
    MSIHANDLE view = 0, rec = 0, cols = 0;
    UINT r = MsiDatabaseOpenViewW(db, sql, &view);
    if (r) { fwprintf(stderr, L"open view failed %u: %ls\n", r, sql); return 1; }
    if ((r = MsiViewExecute(view, 0))) { fwprintf(stderr, L"execute failed %u: %ls\n", r, sql); MsiCloseHandle(view); return 1; }
    if (!_wcsnicmp(sql, L"SELECT", 6)) {
        int rows = 0;
        while (MsiViewFetch(view, &rec) == ERROR_SUCCESS) {
            UINT n = MsiRecordGetFieldCount(rec);
            for (UINT i = 1; i <= n; i++) {
                wchar_t buf[4096]; DWORD sz = 4096;
                if (MsiRecordIsNull(rec, i)) wcscpy(buf, L"");
                else if (MsiRecordGetStringW(rec, i, buf, &sz)) wcscpy(buf, L"<?>");
                wprintf(L"%ls%ls", buf, i < n ? L"\t" : L"\n");
            }
            MsiCloseHandle(rec); rows++;
        }
        fwprintf(stderr, L"%d rows\n", rows);
    }
    (void)cols;
    MsiViewClose(view); MsiCloseHandle(view);
    return 0;
}

int wmain(int argc, wchar_t **argv)
{
    MSIHANDLE db; int rc = 0, write = 0;
    if (argc < 3) { fwprintf(stderr, L"usage: msisql <db.msi> <sql> [sql...]\n"); return 2; }
    for (int i = 2; i < argc; i++) if (_wcsnicmp(argv[i], L"SELECT", 6)) write = 1;
    UINT r = MsiOpenDatabaseW(argv[1], write ? MSIDBOPEN_TRANSACT : MSIDBOPEN_READONLY, &db);
    if (r) { fwprintf(stderr, L"open %ls failed %u\n", argv[1], r); return 1; }
    for (int i = 2; i < argc; i++) rc |= run(db, argv[i]);
    if (write && !rc) {
        r = MsiDatabaseCommit(db);
        if (r) { fwprintf(stderr, L"commit failed %u\n", r); rc = 1; }
    }
    MsiCloseHandle(db);
    return rc;
}
