/* Connect to the CAMWorks SQLite3 ODBC driver through Wine's odbc32 (Unicode API, as .NET/ADO use) and query.
 * Build: x86_64-w64-mingw32-gcc -municode -O1 -o odbctest.exe odbctest.c -lodbc32 */
#include <windows.h>
#include <sql.h>
#include <sqlext.h>
#include <stdio.h>
static void diag(const char *what, SQLSMALLINT t, SQLHANDLE h) {
    SQLWCHAR st[6], msg[512]; SQLINTEGER ne; SQLSMALLINT len;
    for (SQLSMALLINT i = 1; SQLGetDiagRecW(t, h, i, st, &ne, msg, 512, &len) == SQL_SUCCESS; i++)
        wprintf(L"  %hs diag %d: [%ls] %ld %ls\n", what, i, st, (long)ne, msg);
}
int wmain(void) {
    SQLHENV env; SQLHDBC dbc; SQLHSTMT st; SQLRETURN r; SQLWCHAR out[1024]; SQLSMALLINT outlen;
    SQLAllocHandle(SQL_HANDLE_ENV, SQL_NULL_HANDLE, &env);
    SQLSetEnvAttr(env, SQL_ATTR_ODBC_VERSION, (SQLPOINTER)SQL_OV_ODBC3, 0);
    SQLAllocHandle(SQL_HANDLE_DBC, env, &dbc);
    r = SQLDriverConnectW(dbc, NULL, (SQLWCHAR *)L"Driver={CAMWorks SQLite3 ODBC Driver};Database=C:\\swtests\\odbctest.db;",
                          SQL_NTS, out, 1024, &outlen, SQL_DRIVER_NOPROMPT);
    wprintf(L"SQLDriverConnectW -> %d\n", r); diag("connect", SQL_HANDLE_DBC, dbc);
    if (!SQL_SUCCEEDED(r)) return 1;
    SQLAllocHandle(SQL_HANDLE_STMT, dbc, &st);
    SQLExecDirectW(st, (SQLWCHAR *)L"CREATE TABLE IF NOT EXISTS t(x INTEGER)", SQL_NTS);
    SQLExecDirectW(st, (SQLWCHAR *)L"INSERT INTO t VALUES(42)", SQL_NTS);
    r = SQLExecDirectW(st, (SQLWCHAR *)L"SELECT sqlite_version(), count(*) FROM t", SQL_NTS);
    wprintf(L"SELECT -> %d\n", r); diag("select", SQL_HANDLE_STMT, st);
    if (SQL_SUCCEEDED(r) && SQL_SUCCEEDED(SQLFetch(st))) {
        SQLWCHAR v[64]; SQLLEN n; SQLINTEGER c;
        SQLGetData(st, 1, SQL_C_WCHAR, v, sizeof v, &n); SQLGetData(st, 2, SQL_C_SLONG, &c, 0, &n);
        wprintf(L"sqlite %ls, rows %ld\n", v, (long)c);
    }
    return 0;
}
