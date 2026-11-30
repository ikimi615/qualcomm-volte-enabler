#!/system/bin/sh
# Multi-SIM safe VoLTE / IMS setup (supports China Unicom 46001, China Telecom 46011, CMCC 46000, 3HK 45403, etc.)

# Symlink modem config directory
if [ ! -L /data/modem_config ] && [ -d /data/vendor/modem_config ]; then
    ln -s /data/vendor/modem_config /data/modem_config 2>/dev/null || true
fi

# Ensure iccid_0 is NOT locked immutable so qcrild can match whichever SIM is inserted
if [ -f /data/vendor/radio/iccid_0 ]; then
    chattr -i /data/vendor/radio/iccid_0 2>/dev/null || true
    chown radio:radio /data/vendor/radio/iccid_0 2>/dev/null || true
    chmod 660 /data/vendor/radio/iccid_0 2>/dev/null || true
fi

# Persistent VoLTE / IMS properties (do NOT force sw_mbn_loaded=0 on every boot)
setprop persist.dbg.ims_volte_enable 1
setprop persist.dbg.volte_avail_ovr 1
setprop persist.dbg.vt_avail_ovr 1
setprop persist.dbg.wfc_avail_ovr 1
setprop persist.vendor.radio.mbn_path /data/vendor/modem_config/
setprop persist.vendor.radio.sw_mbn_volte 1
setprop persist.vendor.radio.sw_mbn_openmkt 1
setprop persist.vendor.radio.voice_on_lte 1
setprop persist.vendor.radio.calls.on.ims 1
setprop persist.vendor.radio.volte_is_needed 1

# Ensure qcril db permissions
if [ -f /data/vendor/radio/qcril.db ]; then
    chown radio:radio /data/vendor/radio/qcril*.db 2>/dev/null || true
    chmod 660 /data/vendor/radio/qcril*.db 2>/dev/null || true
fi

# Switch Qualcomm subsystem restart_level to RELATED early (before qcrild/modem boot)
for subsys in /sys/bus/msm_subsys/devices/subsys*; do
    if [ -w "$subsys/restart_level" ]; then
        echo related > "$subsys/restart_level" 2>/dev/null || true
    fi
done
