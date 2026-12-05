/* glibc >= 2.38 headers redirect strtol/scanf & co. to __isoc23_* (GLIBC_2.38) whenever _GNU_SOURCE is set, which
 * Wine always sets. Linking this shim (hidden symbols, whole-archive) into the runtime's unix libraries satisfies
 * those references locally with the classic functions, so the runtime only needs the glibc it really uses (2.35).
 * Compiled WITHOUT _GNU_SOURCE / C23 so the calls below are not redirected themselves. The only behavioural
 * difference is C23's "0b" binary prefix in strto*, which Wine does not rely on. */
#undef _GNU_SOURCE
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <inttypes.h>
#define HIDDEN __attribute__((visibility("hidden")))
HIDDEN long __isoc23_strtol(const char *s, char **e, int b) { return strtol(s, e, b); }
HIDDEN unsigned long __isoc23_strtoul(const char *s, char **e, int b) { return strtoul(s, e, b); }
HIDDEN long long __isoc23_strtoll(const char *s, char **e, int b) { return strtoll(s, e, b); }
HIDDEN unsigned long long __isoc23_strtoull(const char *s, char **e, int b) { return strtoull(s, e, b); }
HIDDEN intmax_t __isoc23_strtoimax(const char *s, char **e, int b) { return strtoimax(s, e, b); }
HIDDEN uintmax_t __isoc23_strtoumax(const char *s, char **e, int b) { return strtoumax(s, e, b); }
HIDDEN int __isoc23_vsscanf(const char *s, const char *f, va_list a) { return vsscanf(s, f, a); }
HIDDEN int __isoc23_vfscanf(FILE *fp, const char *f, va_list a) { return vfscanf(fp, f, a); }
HIDDEN int __isoc23_vscanf(const char *f, va_list a) { return vscanf(f, a); }
HIDDEN int __isoc23_sscanf(const char *s, const char *f, ...) { va_list a; int r; va_start(a, f); r = vsscanf(s, f, a); va_end(a); return r; }
HIDDEN int __isoc23_fscanf(FILE *fp, const char *f, ...) { va_list a; int r; va_start(a, f); r = vfscanf(fp, f, a); va_end(a); return r; }
HIDDEN int __isoc23_scanf(const char *f, ...) { va_list a; int r; va_start(a, f); r = vscanf(f, a); va_end(a); return r; }
