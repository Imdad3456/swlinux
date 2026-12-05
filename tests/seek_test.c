/* Reproduces sldIM's request: GET, query headers, InternetSetFilePointer(0, FILE_BEGIN),
 * InternetReadFile. Usage: seek_test.exe <port>. Prints "read=<n>" and exits 0 if n>0. */
#include <windows.h>
#include <wininet.h>
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv)
{
    int port = argc > 1 ? atoi(argv[1]) : 8765;
    HINTERNET inet = InternetOpenA("sldIM", INTERNET_OPEN_TYPE_PRECONFIG, NULL, NULL, 0);
    HINTERNET con = InternetConnectA(inet, "127.0.0.1", port, NULL, NULL, INTERNET_SERVICE_HTTP, 0, 1);
    HINTERNET req = HttpOpenRequestA(con, "GET", "/2026/Connect.aspx?Release=test", "HTTP/1.0", NULL, NULL, 0xa0600001, 1);
    char buf[512]; DWORD n = 0, sz = sizeof(buf), status = 0, ssz = sizeof(status), pos;
    if (!HttpSendRequestA(req, NULL, 0, NULL, 0)) { printf("send failed %lu\n", GetLastError()); return 2; }
    HttpQueryInfoA(req, HTTP_QUERY_STATUS_CODE | HTTP_QUERY_FLAG_NUMBER, &status, &ssz, NULL);
    HttpQueryInfoA(req, HTTP_QUERY_RAW_HEADERS_CRLF, buf, &sz, NULL);
    pos = InternetSetFilePointer(req, 0, NULL, FILE_BEGIN, 0);
    InternetReadFile(req, buf, sizeof(buf), &n);
    printf("status=%lu setfp=%ld read=%lu\n", status, (long)pos, n);
    return n > 0 ? 0 : 1;
}
