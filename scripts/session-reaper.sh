#!/usr/bin/env bash
# Shut the prefix's Wine session down cleanly once no application has run in it for SW_SESSION_GRACE seconds
# (default 90). SOLIDWORKS' services (FlexNet licensing, Visualize queue, Flow Simulation dispatchers with network
# listeners on all interfaces) otherwise stay up until logout, and the next SOLIDWORKS joins that old session.
# Started detached by the launcher after SOLIDWORKS exits. SW_SESSION_GRACE=0 disables it.
GRACE="${SW_SESSION_GRACE:-90}"; [ "$GRACE" = 0 ] && exit 0
W="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/sw-env.sh"
P="$("$W" bash -c 'echo $WINEPREFIX' 2>/dev/null)"; [ -d "$P" ] || exit 0
apps() {  # Windows processes of this prefix that are not background services
  local p c
  for p in /proc/[0-9]*; do
    c="$( { tr '\0' ' ' < "$p/cmdline"; } 2>/dev/null )"
    case "$c" in [A-Za-z]:\\*) ;; *) continue;; esac
    { tr '\0' '\n' < "$p/environ"; } 2>/dev/null | grep -qx "WINEPREFIX=$P" || continue
    case "$c" in
      *\\services.exe*|*\\winedevice.exe*|*\\svchost.exe*|*\\plugplay.exe*|*\\rpcss.exe*|*\\lsass.exe*|*\\explorer.exe*|\
      *\\conhost.exe*|*\\FNPLicensingService*|*\\SWVisualize.Queue.Server.exe*|*\\remotesolverdispatcherservice.exe*|\
      *\\dispatcher.exe*|*\\sldProcMon.exe*|*\\winedbg.exe*|*\\wineboot.exe*) ;;
      *) echo "$c" ;;
    esac
  done
}
exec 9>"$P/.session-reaper.lock"; flock -n 9 || exit 0      # one reaper per prefix
idle=0
while [ "$idle" -lt "$GRACE" ]; do
  sleep 10
  if [ -n "$(apps)" ]; then idle=0; else idle=$((idle + 10)); fi
  # wineserver already gone (session ended some other way): nothing to do
  [ -n "$(for s in $(pgrep -x wineserver; pgrep -f 'bin/wineserver'); do tr '\0' '\n' </proc/$s/environ 2>/dev/null | grep -qx "WINEPREFIX=$P" && echo $s; done)" ] || exit 0
done
logger -t solidworks-wine "no SOLIDWORKS application for ${GRACE}s: shutting the Wine session down" 2>/dev/null || true
"$W" wine wineboot --shutdown >/dev/null 2>&1 </dev/null
timeout 60 "$W" wineserver -w >/dev/null 2>&1 || "$W" wineserver -k >/dev/null 2>&1
