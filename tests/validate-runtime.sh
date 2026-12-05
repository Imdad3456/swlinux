#!/usr/bin/env bash
# Full regression run of a runtime on a prefix, on the invisible test display:
# core API suite, feature suite, add-ins (load once), SOLIDWORKS CAM load with a document open, ADO/ODBC paths.
#   SW_PREFIX=... SW_RUNTIME=... tests/validate-runtime.sh
# SOLIDWORKS is started from this script and lives only as long as it (bubblewrap --die-with-parent).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"; W="$HERE/scripts/sw-env.sh"
. "$HERE/tests/headless.sh" || exit 1
P="$("$W" bash -c 'echo $WINEPREFIX')"; mkdir -p "$P/drive_c/swtests"
SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
echo "prefix $P, runtime ${SW_RUNTIME:-current}"
swpid() {
  local pid
  for pid in $(pgrep -if 'SLDWORKS.exe'); do
    case "$(tr '\0' ' ' 2>/dev/null < "/proc/$pid/cmdline")" in
      C:*)
        if tr '\0' '\n' 2>/dev/null < "/proc/$pid/environ" | grep -Fx "WINEPREFIX=$P" >/dev/null; then
          echo "$pid"
          return 0
        fi ;;
    esac
  done
}
WL() { timeout 30 "$W" wine "$HERE/tools/bin/winlist.exe" "$@" 2>/dev/null | tr -d '\r'; }
run_suite() {
  local output
  if ! output=$("$@"); then
    printf '%s\n' "$output" | grep -E '^(FAIL|==|compile failed|WATCHDOG)'
    return 1
  fi
  printf '%s\n' "$output" | grep -E '^(FAIL|==)'
  [[ $output != FAIL* && $output != *$'\nFAIL'* ]] &&
    grep -E '^== [1-9][0-9]* passed, 0 failed' <<< "$output" >/dev/null
}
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
export SW_TEST_NO_LAUNCH=1
rc=0
start_sw || exit 1
echo "## core"; run_suite "$HERE/tests/swtest/run.sh" || rc=1
echo "## features"; run_suite "$HERE/tests/swtest/features.sh" || rc=1
start_sw || exit 1
echo "## add-ins"; run_suite "$HERE/tests/swtest/run.sh" --addins || rc=1
echo "## CAM with a document open"
cp "$HERE/tests/camcrash/cam.cs" "$P/drive_c/swtests/" || exit 1
"$W" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 '/out:C:\swtests\cam.exe' \
  "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" 'C:\swtests\cam.cs' >/dev/null 2>&1 || { echo 'FAIL compiling CAM test'; exit 1; }
cam_output="$(mktemp)" || exit 1
( WINEDEBUG=-all timeout 400 "$W" wine 'C:\swtests\cam.exe' 2>&1 | tr -d '\r' > "$cam_output" ) & CAMJOB=$!
while kill -0 "$CAMJOB" 2>/dev/null; do sleep 5; [ -n "$(swpid)" ] || break; answer_prompts; done
if wait "$CAMJOB" && grep -Fx 'open True' "$cam_output" >/dev/null &&
   grep -Fx 'load 0' "$cam_output" >/dev/null; then
  sleep 60
  if [ -n "$(swpid)" ]; then echo "PASS CAM loaded, SOLIDWORKS alive 60 s later"
  else echo "FAIL SOLIDWORKS died after loading CAM"; rc=1; fi
else
  echo "FAIL CAM did not load with a document open"; rc=1
fi
grep -E '^(open (True|False)|loading CAM\.\.\.|load -?[0-9]+)$' "$cam_output" | sed 's/^/  /'
rm -f "$cam_output"
echo "## ADO / ODBC"
cp "$HERE/tests/odbc/adotest2.vbs" "$P/drive_c/swtests/" || exit 1
if odbc_output=$(WINEDEBUG=-all timeout 120 "$W" wine cscript //nologo 'C:\swtests\adotest2.vbs' 2>&1 | tr -d '\r') &&
   grep -Fx '== 0 failed' <<< "$odbc_output" >/dev/null; then
  printf 'ADO / ODBC: %s checks passed\n' "$(grep -c '^PASS ' <<< "$odbc_output")"
else
  printf '%s\n' "$odbc_output" | grep -E '^(FAIL|==)'
  echo "FAIL ADO / ODBC suite did not complete successfully"; rc=1
fi
"$W" wineserver -k 2>/dev/null
echo "== validate-runtime: $([ $rc = 0 ] && echo PASSED || echo FAILED)"
exit $rc
