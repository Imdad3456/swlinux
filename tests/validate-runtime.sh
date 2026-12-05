#!/usr/bin/env bash
# Full regression run of a runtime on a prefix, on the invisible test display:
# core API suite, feature suite, add-ins (load once), SOLIDWORKS CAM load with a document open, ADO/ODBC paths.
#   SW_PREFIX=... SW_RUNTIME=... tests/validate-runtime.sh
# SOLIDWORKS is started from this script and lives only as long as it (bubblewrap --die-with-parent).
set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"; W="$HERE/scripts/sw-env.sh"
. "$HERE/tests/headless.sh" || exit 1
P="$("$W" bash -c 'echo $WINEPREFIX')"; mkdir -p "$P/drive_c/swtests"
SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
echo "prefix $P, runtime ${SW_RUNTIME:-current}"
swpid() { for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*) echo $p;; esac; done | head -1; }
WL() { timeout 30 "$W" wine "$HERE/tools/bin/winlist.exe" "$@" 2>/dev/null | tr -d '\r'; }
answer_prompts() {  # the "problems last time you loaded <add-in>" prompt blocks LoadAddIn
  local out h name
  out="$(WL -v)"
  h=$(echo "$out" | awk '/class=#32770/{h=$1} /problems the last time you loaded/{print h; exit}')
  [ -n "$h" ] || return 0
  name=$(echo "$out" | grep -o '&Yes, continue to load [^]]*' | head -1)
  echo "  (answering add-in prompt: $name)"; WL -press "$h" "$name" >/dev/null
}
start_sw() {
  "$W" wineserver -k 2>/dev/null; sleep 2
  ( cd "$P/drive_c" && exec "$W" wine "$SWD\\SLDWORKS.exe" >/dev/null 2>&1 ) &
  cp "$HERE/tests/bench/bench.cs" "$P/drive_c/swtests/" 2>/dev/null
  [ -f "$P/drive_c/swtests/bench.exe" ] || "$W" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 \
      '/out:C:\swtests\bench.exe' "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" \
      "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" 'C:\swtests\bench.cs' >/dev/null 2>&1
  for i in $(seq 1 60); do
    sleep 3
    WINEDEBUG=-all timeout 30 "$W" wine 'C:\swtests\bench.exe' --ping >/dev/null 2>&1 && [ -n "$(swpid)" ] && { echo "ready after $((i*3))s"; return 0; }
  done
  echo "SOLIDWORKS did not start"; return 1
}
rc=0
start_sw || exit 1
echo "## core";     "$HERE/tests/swtest/run.sh" | grep -E '^(FAIL|==)' || rc=1
echo "## features"; "$HERE/tests/swtest/features.sh" | grep -E '^(FAIL|==)' || rc=1
start_sw || exit 1
echo "## add-ins";  "$HERE/tests/swtest/run.sh" --addins | grep -E '^(FAIL|==)' || rc=1
echo "## CAM with a document open"
cp "$HERE/tests/camcrash/cam.cs" "$P/drive_c/swtests/"
"$W" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 '/out:C:\swtests\cam.exe' \
  "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" 'C:\swtests\cam.cs' >/dev/null 2>&1
( WINEDEBUG=-all timeout 400 "$W" wine 'C:\swtests\cam.exe' 2>&1 | tr -d '\r' | sed 's/^/  /' ) & CAMJOB=$!
while kill -0 $CAMJOB 2>/dev/null; do sleep 5; [ -n "$(swpid)" ] || break; answer_prompts; done
wait $CAMJOB 2>/dev/null; sleep 60
if [ -n "$(swpid)" ]; then echo "PASS CAM loaded, SOLIDWORKS alive 60 s later"; else echo "FAIL SOLIDWORKS died after loading CAM"; rc=1; fi
WL -v | grep -A6 'class=#32770' | sed 's/^/  dialog: /'
echo "## ADO / ODBC"
cp "$HERE/tests/odbc/adotest2.vbs" "$P/drive_c/swtests/"
WINEDEBUG=-all timeout 120 "$W" wine cscript //nologo 'C:\swtests\adotest2.vbs' 2>&1 | tr -d '\r' | grep -E '^(FAIL|==)' ; [ "${PIPESTATUS[0]}" = 0 ] || rc=1
"$W" wineserver -k 2>/dev/null
echo "== validate-runtime: $([ $rc = 0 ] && echo PASSED || echo FAILED)"
exit $rc
