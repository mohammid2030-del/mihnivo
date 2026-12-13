#!/bin/bash
# تشغيل الـ APK على المحاكي وجمع سجل الأعطال
PKG=com.mihnivo.mihnivo
adb logcat -c
if [ -f old.apk ]; then
  adb install old.apk
  adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
  sleep 25
  adb shell am force-stop $PKG
  adb install -r new.apk || { echo "UPGRADE_FAILED"; adb uninstall $PKG; adb install new.apk; }
else
  adb install new.apk
fi
adb shell pm grant $PKG android.permission.ACCESS_FINE_LOCATION || true
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
sleep 35
if adb shell pidof $PKG; then echo "APP_RUNNING" | tee smoke.out; else echo "APP_NOT_RUNNING" | tee smoke.out; fi
adb exec-out screencap -p > screen.png || true
adb logcat -d > logcat.txt
echo "===== CRASH ====="
grep -n -A45 "FATAL EXCEPTION" logcat.txt | head -150 || true
echo "===== FLUTTER ====="
grep -n -E " flutter |E/flutter|AndroidRuntime|Abort message|backtrace" logcat.txt | head -80 || true
exit 0
