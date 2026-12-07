#!/system/bin/sh
LOG=/cache/gigax_tweaks.log
exec >> "$LOG" 2>&1
echo "=== service $(date) ==="

# Wait for boot to finish, then make sure zram is 8GB.
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 150 ]; do
    sleep 2
    i=$((i + 1))
done
sleep 5

# The GSI ships com.android.webview but does not select a provider by default.
# WebView Shell and the launcher search crash with "No WebView installed".
if [ "$(settings get global webview_provider)" != "com.android.webview" ]; then
    cmd webviewupdate set-webview-implementation com.android.webview
fi
echo "webview_provider=$(settings get global webview_provider)"

# Settings -> Display -> "Smooth display" (流畅画面) switch.
# The RRO is signed with the AOSP platform key so it can target com.android.settings.
MODDIR=/data/adb/modules/gigax_tweaks
RRO=$MODDIR/files/GigaXSmoothDisplay.apk
if [ -f "$RRO" ]; then
    if ! pm list packages | grep -q '^package:com.gigax.smoothdisplay$'; then
        pm install -r "$RRO"
    fi
    cmd overlay enable --user 0 com.gigax.smoothdisplay
    echo "smooth_display: $(cmd overlay list | grep com.gigax.smoothdisplay)"
fi

# One-time migration from the old forced-90 block: clear min/user so the
# Settings "Smooth display" switch controls the peak rate.
if [ ! -f /data/adb/gigax_refresh_migrated ]; then
    settings delete system min_refresh_rate
    settings delete system user_refresh_rate
    touch /data/adb/gigax_refresh_migrated
fi
echo "refresh_rate peak=$(settings get system peak_refresh_rate) min=$(settings get system min_refresh_rate) user=$(settings get system user_refresh_rate)"

TARGET=8589934592
cur=$(cat /sys/block/zram0/disksize 2>/dev/null)
echo "zram before: $cur"
if [ -n "$cur" ] && [ "$cur" -lt "$TARGET" ]; then
    swapoff /dev/block/zram0 2>/dev/null
    echo 1 > /sys/block/zram0/reset 2>/dev/null
    echo "$TARGET" > /sys/block/zram0/disksize 2>/dev/null
    mkswap /dev/block/zram0 >/dev/null 2>&1
    swapon /dev/block/zram0 2>/dev/null
fi
echo "zram after: $(cat /sys/block/zram0/disksize)"
cat /proc/swaps >> "$LOG" 2>&1
