#!/usr/bin/env bash
# Source this (". tests/headless.sh") to run test SOLIDWORKS instances on a private, invisible X server
# (Xvfb, software OpenGL), so they never appear on the user's desktop. Without Xvfb it refuses, unless
# SW_TEST_VISIBLE=1 is set.
if [ "${SW_TEST_VISIBLE:-0}" != 1 ]; then
  if ! command -v Xvfb >/dev/null; then
    echo "headless: Xvfb not installed (sudo pacman -S xorg-server-xvfb), or set SW_TEST_VISIBLE=1" >&2
    return 1 2>/dev/null || exit 1
  fi
  SW_XVFB_DISPLAY="${SW_XVFB_DISPLAY:-:77}"
  if [ ! -e "/tmp/.X11-unix/X${SW_XVFB_DISPLAY#:}" ]; then
    setsid -f Xvfb "$SW_XVFB_DISPLAY" -screen 0 1920x1080x24 +extension GLX -nolisten tcp >/dev/null 2>&1 </dev/null
    for _i in $(seq 1 50); do [ -e "/tmp/.X11-unix/X${SW_XVFB_DISPLAY#:}" ] && break; sleep 0.1; done
  fi
  # A Wine session belongs to one display: never attach to a prefix whose session is already running (it is
  # probably the user's, on the real screen), and shut the session down when the test exits, so the user's next
  # SOLIDWORKS does not join background processes that live on the invisible display.
  _hw="${HERE:-$PWD}/scripts/sw-env.sh"   # callers set HERE to the repository root
  _hp="$("$_hw" bash -c 'echo $WINEPREFIX')"
  for _p in $(pgrep -f 'wineserver' 2>/dev/null); do
    if { tr '\0' '\n' </proc/$_p/environ; } 2>/dev/null | grep -qx "WINEPREFIX=$_hp"; then
      if ! tr '\0' '\n' </proc/$_p/environ 2>/dev/null | grep -qx "DISPLAY=$SW_XVFB_DISPLAY"; then
        echo "headless: a Wine session for $_hp is running on another display (SOLIDWORKS open?) - not touching it" >&2
        return 1 2>/dev/null || exit 1
      fi
    fi
  done
  trap '"$_hw" wineserver -k 2>/dev/null' EXIT
  export DISPLAY="$SW_XVFB_DISPLAY"; unset WAYLAND_DISPLAY
  echo "headless: test display $DISPLAY (invisible)" >&2
fi
