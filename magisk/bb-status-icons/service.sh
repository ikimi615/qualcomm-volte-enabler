#!/system/bin/sh
# Wait for Android boot to finish
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 1
done

# Give SystemUI / ThemeOverlayController a moment to initialize
sleep 5

# Exclusively enable the BlackBerry 4-dot + [VoLTE] status icon overlay in icon_pack.systemui
cmd overlay enable-exclusive --category --user 0 com.android.theme.icon_pack.victor.systemui
