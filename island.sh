#!/bin/sh
# (Re)start the island, choosing the Wayland or the X11 version for this session.
#   -f      stay in the foreground and show errors
#   --x11   use the X11 version, through XWayland on a Wayland desktop
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
say() { echo "island: $*" >&2; }

FOREGROUND= FORCE_X11=
for arg in "$@"; do
  case $arg in
    -f) FOREGROUND=1 ;;
    --x11) FORCE_X11=1 ;;
    *) say "unknown option $arg; use -f or --x11"; exit 2 ;;
  esac
done
INFO=$(conky --version 2>/dev/null) || { say "conky was not found"; exit 1; }

# Whether the Wayland version can run here; says why if not.
wayland_ok() {
  VERSION=$(printf '%s\n' "$INFO" | sed -n 's/^conky \([0-9]*\.[0-9]*\).*/\1/p' | head -n 1)
  MAJOR=${VERSION%%.*} MINOR=${VERSION#*.}
  [ "${MAJOR:-0}" -gt 1 ] || { [ "${MAJOR:-0}" -eq 1 ] && [ "${MINOR:-0}" -ge 24 ]; } ||
    { say "Conky 1.24 or later is needed for Wayland; this is ${VERSION:-unknown}"; return 1; }
  printf '%s\n' "$INFO" | grep -q '^ *Wayland:' ||
    { say "this Conky was built without Wayland support"; return 1; }
  case ":$XDG_CURRENT_DESKTOP:" in
    *:GNOME:*) say "GNOME has no wlr-layer-shell, which the Wayland version needs"; return 1 ;;
  esac
}

if [ -n "$WAYLAND_DISPLAY" ] && [ -z "$FORCE_X11" ] && wayland_ok; then
  CONF=$DIR/wayland/island.conf LOG=island-wayland.log
elif [ -n "$DISPLAY" ]; then
  if [ -n "$WAYLAND_DISPLAY" ]; then
    say "using the X11 version through XWayland"
    unset WAYLAND_DISPLAY
    export XDG_SESSION_TYPE=x11
  fi
  CONF=$DIR/island.conf LOG=island.log
else
  say "no usable X11 or Wayland session was found"
  exit 1
fi

# Stop whichever is running, never both at once. Conky 1.24.2 hangs on a normal
# exit on Wayland, so that one gets SIGKILL.
STOPPED=
pkill -xf "conky -c $DIR/island.conf" && STOPPED=1
pkill -KILL -xf "conky -c $DIR/wayland/island.conf" && STOPPED=1
[ -z "$STOPPED" ] || sleep 0.5

cd "$DIR" || exit 1
[ -z "$FOREGROUND" ] || exec conky -c "$CONF"
mkdir -p "$HOME/.cache/conky-island"
setsid conky -c "$CONF" </dev/null >"$HOME/.cache/conky-island/$LOG" 2>&1 &
