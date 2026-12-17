#!/bin/bash

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Kingshot
# @raycast.mode silent

# Optional parameters:
# @raycast.icon 👑
# @raycast.packageName Gaming

AVD_NAME="hugo"
PORTS="5562,5563"
SERIAL="emulator-5562"
EMULATOR="$HOME/android-sdk/emulator/emulator"
ADB="$HOME/android-sdk/platform-tools/adb"

# If already running, just focus the window instead of launching a duplicate
if "$ADB" devices | grep -q "$SERIAL"; then
  osascript -e '
tell application "System Events"
  repeat with proc in (every process whose name contains "qemu-system")
    repeat with win in (every window of proc)
      if name of win contains ":5562" then
        set frontmost of proc to true
        perform action "AXRaise" of win
        return
      end if
    end repeat
  end repeat
end tell
'
  echo "Kingshot is already running"
  exit 0
fi

# Start the emulator detached from Raycast so Raycast doesn't hang waiting for it to close
nohup "$EMULATOR" -avd "$AVD_NAME" -no-boot-anim -gpu host -no-metrics -no-snapshot-load -no-snapshot-save -ports "$PORTS" >/dev/null 2>&1 &

echo "Launching Kingshot ($AVD_NAME)..."
