#!/usr/bin/env bash
# Quick verification of VoLTE, IMS Registration, MMTEL Capabilities, and Badge status via ADB
# Supports Android 15 (LineageOS 22.2 TelephonyDebugService) as well as legacy Android builds.

set -euo pipefail

ADB="${ADB:-adb}"
SERIAL_ARGS=()
if [ -n "${ANDROID_SERIAL:-}" ]; then
    SERIAL_ARGS=(-s "$ANDROID_SERIAL")
fi

echo "=== 1. SIM Slot 1 & Network Registration ==="
"$ADB" "${SERIAL_ARGS[@]}" shell "
    printf 'SIM State     : %s\n' \"\$(getprop gsm.sim.state)\"
    printf 'SIM Operator  : %s (%s)\n' \"\$(getprop gsm.sim.operator.alpha)\" \"\$(getprop gsm.sim.operator.numeric)\"
    printf 'Network       : %s [%s] (roaming=%s)\n' \"\$(getprop gsm.operator.alpha)\" \"\$(getprop gsm.network.type)\" \"\$(getprop gsm.operator.isroaming)\"
"

echo -e "\n=== 2. Android 15 IMS / MMTEL State (TelephonyDebugService) ==="
"$ADB" "${SERIAL_ARGS[@]}" shell "
    out=\$(dumpsys activity service com.android.phone/.TelephonyDebugService 2>/dev/null | grep -E 'ImsPhone extends:|Phone: subId=|mPhoneId=|mImsRegistered=|mMmTelCapabilities=' || true)
    if [ -z \"\$out\" ] && command -v su >/dev/null 2>&1; then
        out=\$(su -c \"dumpsys activity service com.android.phone/.TelephonyDebugService 2>/dev/null | grep -E 'ImsPhone extends:|Phone: subId=|mPhoneId=|mImsRegistered=|mMmTelCapabilities='\" 2>/dev/null || true)
    fi
    if [ -n \"\$out\" ]; then
        printf '%s\n' \"\$out\"
    else
        dumpsys telephony.registry | grep -iE 'mVoiceRegState|mDataRegState|mIsImsRegistered|mImsRegistrationTech|mVopsSupport' | head -8 || true
    fi
"

echo -e "\n=== 3. VoPS & Legacy MMTEL Fallback Check ==="
"$ADB" "${SERIAL_ARGS[@]}" shell "
    dumpsys telephony.registry 2>/dev/null | grep -oE 'mVoiceRegState=[^,]+|mDataRegState=[^,]+|getRilVoiceRadioTechnology=[^,]+|mCssIndicator=[^,]+|mVopsSupport = [0-9]+|mIsImsRegistered=[^,]+' | head -12 || true
    dumpsys phone 2>/dev/null | grep -iE 'notifyFeatureStateChanged.*MMTEL' | tail -4 || true
"

echo -e "\n=== 4. CarrierConfig & System Properties ==="
"$ADB" "${SERIAL_ARGS[@]}" shell "
    for p in persist.dbg.ims_volte_enable persist.dbg.volte_avail_ovr persist.vendor.radio.voice_on_lte persist.vendor.radio.sw_mbn_volte; do
        printf '%s=%s\n' \"\$p\" \"\$(getprop \"\$p\")\"
    done
    dumpsys carrier_config 2>/dev/null | grep -iE 'carrier_volte_available_bool|enhanced_4g_lte_on_by_default_bool|config_ims_package_override' | head -10 || true
"

echo -e "\n=== 5. BlackBerry Status Icon Badge & SSR Stability ==="
"$ADB" "${SERIAL_ARGS[@]}" shell "
    cmd overlay list 2>/dev/null | grep 'com.android.theme.icon_pack.victor.systemui' || true
    for d in /sys/bus/msm_subsys/devices/subsys*; do
        [ -r \"\$d/restart_level\" ] && printf '%s (%s): %s\n' \"\$(basename \"\$d\")\" \"\$(cat \"\$d/name\" 2>/dev/null || echo ?)\" \"\$(cat \"\$d/restart_level\")\" || true
    done
"
