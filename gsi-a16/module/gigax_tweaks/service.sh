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

# User choice: force 90 Hz on every boot.
# If you want 60 Hz permanently, change these three values to 60
# (or disable this block / the module) and reboot.
settings put system peak_refresh_rate 90
settings put system min_refresh_rate 90
settings put system user_refresh_rate 90
echo "refresh_rate max=$(settings get system peak_refresh_rate) min=$(settings get system min_refresh_rate) user=$(settings get system user_refresh_rate)"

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
