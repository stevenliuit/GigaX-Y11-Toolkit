# Settings "Smooth display" RRO

This is the Runtime Resource Overlay (RRO) used by `gigax_tweaks` to expose the
AOSP **Smooth display** switch in **Settings → Display → 其他显示控件**.

It overrides:

```
com.android.settings:bool/config_show_smooth_display = true
```

`display_settings.xml` already contains:

```xml
<SwitchPreferenceCompat
    android:title="@string/peak_refresh_rate_title"
    android:key="peak_refresh_rate"
    android:summary="@string/peak_refresh_rate_summary"
    settings:controller="com.android.settings.display.PeakRefreshRatePreferenceController" />
```

The controller is hidden while `config_show_smooth_display` is `false`. With the
RRO it becomes available and the switch controls the peak refresh rate:

- switch ON  → 90 Hz peak
- switch OFF → 60 Hz peak

The APK is signed with the **AOSP platform key** (the same certificate as the
GSI's `Settings.apk`, SHA256 `C8:A2:E9:BC:…:19:2A:B8`). Without that signature,
PackageManager rejects the overlay with:

```
Overlay ... and target com.android.settings signed with different certificates,
and the overlay lacks <overlay android:targetName>
```

The signed APK is shipped in `module/gigax_tweaks/files/GigaXSmoothDisplay.apk`.
`service.sh` installs it with `pm install` if missing and enables it with
`cmd overlay enable --user 0 com.gigax.smoothdisplay`; `uninstall.sh` removes it.

The source files here are for transparency; rebuilding requires the public AOSP
platform test key and `aapt2` + `apksigner`.
