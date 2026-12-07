#!/system/bin/sh
LOG=/cache/gigax_tweaks.log
exec >> "$LOG" 2>&1
echo "=== post-fs-data $(date) ==="

# GigaX Y11: force on-screen navigation bar so AOSP gestural nav (edge back) works.
/debug_ramdisk/resetprop qemu.hw.mainkeys 0
echo "qemu.hw.mainkeys=$(getprop qemu.hw.mainkeys)"

# Telephony: the vendor modem is DSDS (2 physical slots), but the GSI framework
# defaults to 1 physical slot. Without this, com.android.phone crashes in
# UiccController.onGetIccCardStatusDone (length=1; index=1).
/debug_ramdisk/resetprop -n ro.telephony.sim_slots.count 2
/debug_ramdisk/resetprop -n ro.telephony.phone_count 2
echo "sim_slots.count=$(getprop ro.telephony.sim_slots.count)"
echo "phone_count=$(getprop ro.telephony.phone_count)"

# Overlay vendor fstab so init's swapon_all picks ~8GB zram at boot.
if [ -f /data/adb/modules/gigax_tweaks/vendor/etc/fstab.enableswap ]; then
    mount --bind /data/adb/modules/gigax_tweaks/vendor/etc/fstab.enableswap /vendor/etc/fstab.enableswap
    echo "fstab bind rc=$?"
fi

# Fallback: set up zram directly. At this stage zram may already exist.
sleep 3
if [ -e /sys/block/zram0/disksize ]; then
    cur=$(cat /sys/block/zram0/disksize 2>/dev/null)
    echo "zram before: $cur"
    swapoff /dev/block/zram0 2>/dev/null
    echo 1 > /sys/block/zram0/reset 2>/dev/null
    echo 8589934592 > /sys/block/zram0/disksize 2>/dev/null
    mkswap /dev/block/zram0 >/dev/null 2>&1
    swapon /dev/block/zram0 2>/dev/null
    echo "zram after: $(cat /sys/block/zram0/disksize 2>/dev/null)"
fi
