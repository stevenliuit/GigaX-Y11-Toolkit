#!/system/bin/sh
# Remove the Settings "Smooth display" RRO installed by this module.
cmd overlay disable --user 0 com.gigax.smoothdisplay 2>/dev/null
pm uninstall com.gigax.smoothdisplay 2>/dev/null
