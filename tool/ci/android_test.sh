#!/bin/bash
# Runs the whole-app test on an emulator. Allows the microphone as soon as the
# app is installed, and checks that recording shows Android's background notice.
package=com.girishparmar.transcript
services=$(mktemp)
(
  while true; do
    adb shell pm grant $package android.permission.RECORD_AUDIO >/dev/null 2>&1
    adb shell pm grant $package android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
    adb shell dumpsys activity services $package 2>/dev/null |
      grep -E "isForeground=true" >> "$services"
    sleep 1
  done
) &
watcher=$!
flutter test integration_test/app_test.dart -d emulator-5554
result=$?
kill $watcher
echo "Background service states seen:"
sort "$services" | uniq -c
if [ $result = 0 ] && ! [ -s "$services" ]; then
  echo "The background service never ran."
  exit 1
fi
exit $result
