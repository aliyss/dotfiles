#!/system/bin/sh
# Apply the ReVanced YouTube module mount after boot.
#
# Installed on the phone as /data/adb/service.d/revanced-youtube.sh, where
# SukiSU/KernelSU runs it at late_start on every boot. This is a fallback for
# the module's own service.sh: a module reinstall/update restores the upstream
# version check that breaks on YouTube's two versionName lines, and the APK
# would otherwise not be mounted until someone fixes it by hand.
#
# Install/refresh:
#   su -c 'cp /data/data/com.termux/files/home/.config/aliyss-phone/scripts/revanced-youtube.sh /data/adb/service.d/revanced-youtube.sh && chmod 755 /data/adb/service.d/revanced-youtube.sh'

LOG=/data/adb/revanced-youtube.log
PKG=com.google.android.youtube
MODULE=/data/adb/modules/com.google.android.youtube-revanced
APK="$MODULE/$PKG.apk"

exec >>"$LOG" 2>&1
echo "--- $(/system/bin/date) boot hook start"

# Wait for Android to finish booting (max 10 min).
i=0
while [ "$(/system/bin/getprop sys.boot_completed)" != 1 ] && [ $i -lt 120 ]; do
  sleep 5
  i=$((i + 1))
done

# The module's own service.sh acts at boot_completed + 5s; run after it so we
# only take over when it failed, and so PackageManager has settled.
sleep 20

if [ ! -f "$APK" ]; then
  echo "missing module apk: $APK"
  exit 1
fi

stock_path=""
i=0
while [ -z "$stock_path" ] && [ $i -lt 24 ]; do
  stock_path="$(/system/bin/pm path "$PKG" 2>/dev/null | /system/bin/grep base | /system/bin/sed 's/package://g')"
  [ -z "$stock_path" ] && sleep 5 && i=$((i + 1))
done

if [ -z "$stock_path" ]; then
  echo "stock apk not resolved for $PKG"
  exit 1
fi

if /system/bin/mount | /system/bin/grep -q "$stock_path"; then
  echo "already mounted: $stock_path"
  exit 0
fi

label="$(/system/bin/ls -Z "$stock_path" | /system/bin/cut -d ' ' -f1)"
[ -n "$label" ] && /system/bin/chcon "$label" "$APK"

if /system/bin/mount -o bind "$APK" "$stock_path"; then
  echo "mounted $APK -> $stock_path"
else
  echo "mount failed: $APK -> $stock_path"
  exit 1
fi
