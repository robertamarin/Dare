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

xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b

# The TV is a menu item in the Simulator app, so the app has to be open with this phone in it.
# Xcode 27 moved the Simulator app, so look for it inside the Xcode that is in use.
XCODE="$(dirname "$(dirname "$(xcode-select -p)")")"
SIM="$(find "$XCODE/Contents" -maxdepth 5 -name 'Simulator.app' -not -path '*/Platforms/*' 2>/dev/null | head -1)"
echo "Xcode: $XCODE" > "$OUT/setup.txt"
echo "Simulator app: ${SIM:-not found}" >> "$OUT/setup.txt"
if [ -z "$SIM" ]; then
  # Not inside Xcode: ask the Mac where the app with the Simulator's id lives, then look in the usual places.
  SIM="$(mdfind "kMDItemCFBundleIdentifier == 'com.apple.iphonesimulator'" 2>/dev/null | head -1)"
  if [ -z "$SIM" ]; then
    SIM="$(find /Applications /Library/Developer /System/Library/CoreServices /System/Applications -maxdepth 7 -iname '*simulator*.app' -not -path '*/Runtimes/*' -not -path '*/Platforms/*' 2>/dev/null | head -1)"
  fi
  echo "Simulator app, second look: ${SIM:-not found}" >> "$OUT/setup.txt"
  find /Applications /Library/Developer /System/Library/CoreServices /System/Applications -maxdepth 7 -iname '*simulator*.app' -not -path '*/Runtimes/*' 2>/dev/null | head -20 >> "$OUT/setup.txt"
fi
if [ -z "$SIM" ]; then
  open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$DEVICE" >> "$OUT/setup.txt" 2>&1
else
  open "$SIM" --args -CurrentDeviceUDID "$DEVICE" >> "$OUT/setup.txt" 2>&1
fi
# A cold Mac can take a minute to bring the Simulator app up.
for try in $(seq 1 30); do
  if pgrep -x Simulator > /dev/null; then break; fi
  sleep 5
done
sleep 25
pgrep -lx Simulator >> "$OUT/setup.txt" 2>&1
osascript -e 'tell application "System Events" to get name of every process whose background only is false' >> "$OUT/setup.txt" 2>&1
cat "$OUT/setup.txt"

# Picks an entry of I/O > External Displays by a piece of its name.
display() {
  osascript - "$1" <<'EOF'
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
EOF
}

# What the menus are called on this Xcode, in case the pick above finds nothing.
osascript > "$OUT/menus.txt" 2>&1 <<'EOF'
tell application "System Events"
  tell process "Simulator"
    set bar to name of every menu bar item of menu bar 1
    set io to name of every menu item of menu 1 of menu bar item "I/O" of menu bar 1
    set tv to name of every menu item of menu 1 of menu item "External Displays" of menu 1 of menu bar item "I/O" of menu bar 1
    return {bar, io, tv}
  end tell
end tell
EOF
cat "$OUT/menus.txt"

shoot() {
  xcrun simctl io "$DEVICE" screenshot "$OUT/$1-phone.png" >> "$OUT/pictures.txt" 2>&1 || echo "$1: no phone picture"
  xcrun simctl io "$DEVICE" screenshot --display=external "$OUT/$1-tv.png" >> "$OUT/pictures.txt" 2>&1 || echo "$1: no TV picture"
}

open_app() {
  xcrun simctl terminate "$DEVICE" "$BUNDLE" > /dev/null 2>&1 || true
  sleep 2
  xcrun simctl launch "$DEVICE" "$BUNDLE" -AppleLanguages "(en)" -AppleLocale en_US -uitest 1 "$@"
  sleep 20
}

echo "TV on: $(display 1080 2>&1)" | tee "$OUT/display.txt"
sleep 10
xcrun simctl io "$DEVICE" enumerate > "$OUT/screens.txt" 2>&1 || true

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

xcrun simctl spawn "$DEVICE" log show --last 10m --info --predicate 'subsystem == "dare.tv"' > "$OUT/log.txt" 2>&1 || true
grep "TV:" "$OUT/log.txt" || echo "the app logged nothing about a TV"
xcrun simctl terminate "$DEVICE" "$BUNDLE" > /dev/null 2>&1 || true
ls -la "$OUT"
