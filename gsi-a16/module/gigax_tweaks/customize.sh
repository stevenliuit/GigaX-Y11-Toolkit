#!/system/bin/sh
# Magisk module installer hook for gigax_tweaks.
# Copies the currently installed Magisk binary into the module's system
# overlay so the GSI's built-in PHH su cannot steal /system/xbin/magisk and
# /debug_ramdisk/magisk. No Magisk binary is stored in the repo itself.

SKIPUNZIP=0

ui_print "- GigaX Y11 tweaks: preparing Magisk su overlay"

MAGISK_BIN="${MAGISK:-/data/adb/magisk/magisk}"
if [ ! -x "$MAGISK_BIN" ]; then
    MAGISK_BIN="/debug_ramdisk/magisk"
fi

if [ ! -x "$MAGISK_BIN" ]; then
    ui_print "! Magisk binary not found; skipping su overlay."
    ui_print "! The rest of the module (zram/gestures/telephony) will still work."
else
    mkdir -p "$MODPATH/system/bin" "$MODPATH/system/xbin"
    cp -f "$MAGISK_BIN" "$MODPATH/system/bin/phh-su"
    cp -f "$MAGISK_BIN" "$MODPATH/system/xbin/magisk"
    chmod 755 "$MODPATH/system/bin/phh-su" "$MODPATH/system/xbin/magisk"
    ui_print "- su overlay: $MAGISK_BIN -> system/bin/phh-su, system/xbin/magisk"
fi
