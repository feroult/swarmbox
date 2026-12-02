#!/bin/sh
# The Android emulator of the stack, with its screen in the browser.
#
#   sh scripts/emulator.sh up [PORT]   start it (once) and print the preview address of its screen
#   sh scripts/emulator.sh down        stop it
#   sh scripts/emulator.sh status      whether it runs, and the address
#
# The emulator draws its window on a virtual X display (Xvfb, $SB_EMULATOR_SCREEN, default 1600x1000) with a window manager
# (openbox: drag a window by its title bar, or with Alt held anywhere in it; close it from its title bar); x11vnc serves that display on 127.0.0.1 and noVNC turns it into
# a web page on 127.0.0.1:PORT (default 6080, or $SB_EMULATOR_PORT), shared with `swarmbox-preview` as `android`, behind the
# box's login. adb sees the emulator as emulator-5554, so `flutter run` and `adb` reach it as usual.
# The AVD `swarmbox` (Android 36, Google APIs, x86_64) is made on the first run, in .android/avd (the stack's ANDROID_AVD_HOME).
# Needs /dev/kvm in the box (`swarmbox-stack doctor`). Logs and pids: .android/emulator/.
set -eu

mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$mobile"

avd=swarmbox
image='system-images;android-36;google_apis;x86_64'
device=pixel_6
port=${SB_EMULATOR_PORT:-6080}
state=$mobile/.android/emulator

say() { echo "emulator: $*"; }
die() { echo "emulator: $*" >&2; exit 1; }

alive() { [ -s "$state/$1.pid" ] && kill -0 "$(cat "$state/$1.pid")" 2>/dev/null; }

stop() {
  [ -s "$state/$1.pid" ] || return 0
  pid=$(cat "$state/$1.pid")
  kill "$pid" 2>/dev/null || true
  i=0
  while kill -0 "$pid" 2>/dev/null && [ $i -lt 50 ]; do i=$((i + 1)); sleep 0.2; done
  kill -9 "$pid" 2>/dev/null || true
  rm -f "$state/$1.pid"
}

# A process in the background, its pid in $state/NAME.pid and its output in $state/NAME.log.
start() {
  name=$1; shift
  setsid "$@" > "$state/$name.log" 2>&1 < /dev/null &
  echo $! > "$state/$name.pid"
}

address() {
  url=$(swarmbox-preview url "$(cat "$state/port")" 2>/dev/null) || url="http://127.0.0.1:$(cat "$state/port")/"
  echo "${url%/}/vnc.html?autoconnect=1&resize=scale"
}

up() {
  for tool in emulator adb avdmanager Xvfb openbox x11vnc novnc; do
    command -v "$tool" > /dev/null 2>&1 || die "no $tool here; run it from mobile/ (its stack loads by itself), see swarmbox-stack doctor"
  done
  [ -r /dev/kvm ] && [ -w /dev/kvm ] || die "the box cannot open /dev/kvm (swarmbox-stack doctor says why)"
  mkdir -p "$state"

  if alive emulator; then
    say "already running"
    address
    return 0
  fi
  down quiet

  if [ ! -e "${ANDROID_AVD_HOME:-$HOME/.android/avd}/$avd.ini" ]; then
    say "making the AVD $avd ($image)"
    echo no | avdmanager create avd -n "$avd" -k "$image" -d "$device" > "$state/avdmanager.log" 2>&1 ||
      die "avdmanager failed, see $state/avdmanager.log"
  fi

  if command -v ss > /dev/null 2>&1 && ss -ltnH "sport = :$port" | grep -q .; then
    die "port $port is already in use in the box (ss -ltnp shows by whom); give another: sh scripts/emulator.sh up PORT"
  fi

  # A free display and a free VNC port.
  display=90
  while [ -e "/tmp/.X11-unix/X$display" ] || [ -e "/tmp/.X$display-lock" ]; do display=$((display + 1)); done
  vnc=$((5900 + display))

  start xvfb Xvfb ":$display" -screen 0 ${SB_EMULATOR_SCREEN:-1600x1000}x24 -nolisten tcp
  i=0
  while [ ! -e "/tmp/.X11-unix/X$display" ]; do
    i=$((i + 1)); [ $i -lt 50 ] || die "Xvfb did not start, see $state/xvfb.log"; sleep 0.1
  done

  # Without a window manager the emulator's other windows (extended controls, dialogs) cannot be moved or closed.
  DISPLAY=":$display" start openbox openbox

  # -no-metrics: no usage reports to Google. swiftshader_indirect: the GPU in software, since the box has no X GPU.
  # Without the stack's LD_LIBRARY_PATH: it puts build-tools' older libc++ before the emulator's own (symbol lookup error).
  DISPLAY=":$display" start emulator env -u LD_LIBRARY_PATH emulator -avd "$avd" -no-metrics -no-audio -no-boot-anim -gpu swiftshader_indirect
  start x11vnc x11vnc -display ":$display" -localhost -rfbport "$vnc" -forever -shared -nopw -noxdamage -quiet
  start novnc novnc --listen "127.0.0.1:$port" --vnc "127.0.0.1:$vnc" --file-only
  echo "$port" > "$state/port"
  swarmbox-preview "$port" --name android > /dev/null 2>&1 || say "swarmbox-preview failed: the screen is only on 127.0.0.1:$port"

  say "booting (adb wait-for-device; the first boot takes a minute or two)"
  i=0
  until [ "$(adb -s emulator-5554 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
    alive emulator || die "the emulator stopped, see $state/emulator.log"
    i=$((i + 1)); [ $i -lt 300 ] || die "no boot after 10 minutes, see $state/emulator.log"; sleep 2
  done
  say "ready: emulator-5554"
  address
}

down() {
  for name in novnc x11vnc emulator openbox xvfb; do stop "$name"; done
  if [ -s "$state/port" ]; then
    swarmbox-preview rm "$(cat "$state/port")" > /dev/null 2>&1 || true
    rm -f "$state/port"
  fi
  [ "${1:-}" = quiet ] || say "stopped"
}

case ${1:-} in
  up)
    case ${2:-} in
      '') ;;
      *[!0-9]*) die "the port must be a number: $2" ;;
      *) port=$2 ;;
    esac
    up ;;
  down) down ;;
  status)
    if alive emulator; then say "running"; address; else say "not running"; fi ;;
  *) echo "usage: sh scripts/emulator.sh up [PORT] | down | status" >&2; exit 2 ;;
esac
