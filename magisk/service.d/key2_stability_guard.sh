#!/system/bin/sh
# Keep Qualcomm subsystem restart_level=RELATED so modem/DSP hiccups never trigger a full reboot loop
for subsys in /sys/bus/msm_subsys/devices/subsys*; do
    [ -w "$subsys/restart_level" ] && echo related > "$subsys/restart_level" 2>/dev/null || true
done

# Wait until boot_completed so crashing legacy RCS daemon vendor.imsrcsservice can be stopped cleanly
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 1
done
sleep 6
stop vendor.imsrcsservice 2>/dev/null || true
