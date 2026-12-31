#!/bin/bash
# Runs the whole-app test on an emulator. The test cannot touch Android's own
# screens, so this grants permissions, presses "Save" and closes the share list.
# It also checks that recording shows Android's background notice.
package=com.girishparmar.transcript
services=$(mktemp)
screens=$(mktemp)
(
  while true; do
    adb shell pm grant $package android.permission.RECORD_AUDIO >/dev/null 2>&1
    adb shell pm grant $package android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
    adb shell dumpsys activity services $package 2>/dev/null |
      grep -E "isForeground=true" >> "$services"
    focus=$(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus)
    case "$focus" in
      *documentsui*)
        echo "save: $focus" >> "$screens"
        adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
        bounds=$(adb shell cat /sdcard/ui.xml 2>/dev/null | tr '>' '\n' |
          grep -iE 'text="save"' | grep -oE '\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]' | head -1)
        if [[ $bounds =~ ([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+) ]]; then
          adb shell input tap $(((BASH_REMATCH[1] + BASH_REMATCH[3]) / 2)) \
            $(((BASH_REMATCH[2] + BASH_REMATCH[4]) / 2))
        fi
        ;;
      *Chooser* | *Resolver* | *intentresolver*)
        echo "share: $focus" >> "$screens"
        adb shell input keyevent BACK
        ;;
    esac
    sleep 1
  done
) &
watcher=$!
adb logcat -c
timeout 20m flutter test integration_test/app_test.dart -d emulator-5554
result=$?
if [ $result != 0 ]; then
  [ $result = 124 ] && echo "The test hung."
  echo "On screen: $(adb shell dumpsys window | grep mCurrentFocus)"
  echo "App running as: $(adb shell pidof $package)"
  adb logcat -d | grep -E "flutter|$package|AndroidRuntime|FATAL|ANR|DEBUG  *:" | tail -200
fi
kill $watcher
echo "Background service states seen:"
sort "$services" | uniq -c
echo "Android screens seen:"
sort "$screens" | uniq -c
echo "Saved subtitles:"
saved=$(adb shell 'cat /sdcard/Download/*.srt')
echo "$saved"
[ $result = 0 ] || exit $result
fail() { echo "$1"; exit 1; }
[ -s "$services" ] || fail "The background service never ran."
grep -q "^share" "$screens" || fail "The share list never opened."
grep -q "Corrected text" <<< "$saved" || fail "The saved file is missing or wrong."
