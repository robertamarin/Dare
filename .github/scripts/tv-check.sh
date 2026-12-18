#!/bin/bash
# Plugs a pretend TV into a simulator, opens the app and photographs the phone and the TV.
# A TV that shows the Dare Daddy logo on its own wide screen passed. A TV that shows a copy
# of the phone (or nothing) did not.
#
#   tv-check.sh <simulator id> <path to Dare.app> <folder for the pictures>
set +e

DEVICE="$1"
APP="$2"
OUT="$3"
BUNDLE="pretty-decent-Q.DareYou1"
mkdir -p "$OUT"
START="$(date '+%Y-%m-%d %H:%M:%S')"

xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b

# On Xcode 26 the TV is a menu item in the Simulator app, so the app has to be open with this phone in it.
# Xcode 27 has no Simulator app (Device Hub replaced it, without the TV menu), so there the TV is
# switched on from the command line instead.
XCODE="$(dirname "$(dirname "$(xcode-select -p)")")"
SIM="$(find "$XCODE/Contents" -maxdepth 5 -name 'Simulator.app' -not -path '*/Platforms/*' 2>/dev/null | head -1)"
echo "Xcode: $XCODE" > "$OUT/setup.txt"
echo "Simulator app: ${SIM:-none, using the command line}" >> "$OUT/setup.txt"
if [ -n "$SIM" ]; then
  open "$SIM" --args -CurrentDeviceUDID "$DEVICE" >> "$OUT/setup.txt" 2>&1
  # A cold Mac can take a minute to bring the Simulator app up.
  for try in $(seq 1 30); do
    if pgrep -x Simulator > /dev/null; then break; fi
    sleep 5
  done
  sleep 25
  pgrep -lx Simulator >> "$OUT/setup.txt" 2>&1
  osascript -e 'tell application "System Events" to get name of every process whose background only is false' >> "$OUT/setup.txt" 2>&1
else
  xcrun simctl io "$DEVICE" screenConfig >> "$OUT/setup.txt" 2>&1
fi
cat "$OUT/setup.txt"

# Picks an entry of I/O > External Displays by a piece of its name.
menu_display() {
  osascript - "$1" <<'EOF2'
on run argv
  set want to item 1 of argv
  tell application "System Events"
    tell process "Simulator"
      set frontmost to true
      delay 1
      set sub to menu 1 of menu item "External Displays" of menu 1 of menu bar item "I/O" of menu bar 1
      set found to "no entry with " & want
      repeat with one in (menu items of sub)
        set label to name of one
        if label is not missing value and label contains want then
          click one
          set found to "picked " & label
          exit repeat
        end if
      end repeat
      return found
    end tell
  end tell
end run
EOF2
}

# Turns the pretend TV on ("1080") or off ("Disabled").
display() {
  if [ -n "$SIM" ]; then
    menu_display "$1"
  elif [ "$1" = "Disabled" ]; then
    tv_set power off
  else
    tv_set power on
    tv_set geometry 1920x1080
  fi
}

# The command line TV: by its "external" name first, by its number if that name is not known.
tv_set() {
  for which in external 2; do
    if xcrun simctl io "$DEVICE" screenConfig --display="$which" "$@" 2>&1; then
      echo "command line, $* on display $which"
      return 0
    fi
  done
  echo "command line, could not $*"
}

# What the menus are called on this Xcode, in case the pick above finds nothing.
if [ -n "$SIM" ]; then
osascript > "$OUT/menus.txt" 2>&1 <<'EOF2'
tell application "System Events"
  tell process "Simulator"
    set bar to name of every menu bar item of menu bar 1
    set io to name of every menu item of menu 1 of menu bar item "I/O" of menu bar 1
    set tv to name of every menu item of menu 1 of menu item "External Displays" of menu 1 of menu bar item "I/O" of menu bar 1
    return {bar, io, tv}
  end tell
end tell
EOF2
cat "$OUT/menus.txt"
fi

shoot() {
  xcrun simctl io "$DEVICE" screenshot "$OUT/$1-phone.png" >> "$OUT/pictures.txt" 2>&1 || echo "$1: no phone picture"
  xcrun simctl io "$DEVICE" screenshot --display=external "$OUT/$1-tv.png" >> "$OUT/pictures.txt" 2>&1 \
    || xcrun simctl io "$DEVICE" screenshot --display=2 "$OUT/$1-tv.png" >> "$OUT/pictures.txt" 2>&1 \
    || echo "$1: no TV picture"
}

open_app() {
  xcrun simctl terminate "$DEVICE" "$BUNDLE" > /dev/null 2>&1 || true
  sleep 2
  xcrun simctl launch "$DEVICE" "$BUNDLE" -AppleLanguages "(en)" -AppleLocale en_US -uitest 1 "$@"
  sleep 20
}

echo "TV on: $(display 1080 2>&1)" | tee "$OUT/display.txt"
sleep 10
if [ -z "$SIM" ]; then
  # From the command line the first switch-on does not reach the phone (it still counts one
  # display), so unplug the TV and plug it back in before the app opens.
  echo "TV off, first time: $(display Disabled 2>&1)" | tee -a "$OUT/display.txt"
  sleep 8
  echo "TV on, for real: $(display 1080 2>&1)" | tee -a "$OUT/display.txt"
  sleep 10
fi
xcrun simctl io "$DEVICE" enumerate > "$OUT/screens.txt" 2>&1 || true
grep -i -E "screen|display|power|external" "$OUT/screens.txt" | head -40

xcrun simctl install "$DEVICE" "$APP"

# 1. The TV is already on when the app opens, and the app does not ask for it (how 2.4 works).
open_app -tv-old-way
shoot 1-old-way

# 2. The same, and the app asks for the TV.
open_app
shoot 2-asks

# 3. The TV goes away and comes back while the app is open, the way mirroring starts at a party.
echo "TV off: $(display Disabled 2>&1)" | tee -a "$OUT/display.txt"
sleep 8
shoot 3-tv-off
echo "TV on again: $(display 1080 2>&1)" | tee -a "$OUT/display.txt"
sleep 12
shoot 4-tv-back

# 5. The app is closed and opened again with the TV still on (mirroring started before the app).
open_app
shoot 5-opened-again

# 6. The same, and the app asks for a TV scene outright (an experiment, not how the app ships).
open_app -tv-request
shoot 6-requests

xcrun simctl spawn "$DEVICE" log show --start "$START" --info --predicate 'subsystem == "dare.tv"' > "$OUT/log.txt" 2>&1 || true
grep "TV:" "$OUT/log.txt" || echo "the app logged nothing about a TV"
xcrun simctl terminate "$DEVICE" "$BUNDLE" > /dev/null 2>&1 || true
ls -la "$OUT"
