#!/system/bin/sh
# Android 15 (LineageOS 22.2) VoLTE & BlackBerry Status Icon checker for Key2 (athena)

stream_tel_debug() {
    out=$(dumpsys activity service com.android.phone/.TelephonyDebugService 2>/dev/null | grep -E "ImsPhone extends:|Phone: subId=|mPhoneId=|mImsRegistered=|mMmTelCapabilities=")
    if [ -z "$out" ] && command -v su >/dev/null 2>&1; then
        out=$(su -c "dumpsys activity service com.android.phone/.TelephonyDebugService 2>/dev/null | grep -E 'ImsPhone extends:|Phone: subId=|mPhoneId=|mImsRegistered=|mMmTelCapabilities='" 2>/dev/null)
    fi
    if [ -n "$out" ]; then
        echo "$out"
    fi
}

echo "=========================================="
echo "   🍇 BlackBerry Key2 VoLTE 状态检查 (A15)"
echo "=========================================="

sim_state=$(getprop gsm.sim.state)
sim_op=$(getprop gsm.sim.operator.alpha)
sim_num=$(getprop gsm.sim.operator.numeric)
net_op=$(getprop gsm.operator.alpha)
net_type=$(getprop gsm.network.type)
roam_state=$(getprop gsm.operator.isroaming)

echo "SIM 卡插槽状态: ${sim_state:-未知}"
echo "SIM 运营商: ${sim_op:-未识别} (${sim_num:-N/A})"
echo "驻留网络/制式: ${net_op:-无} [${net_type:-Unknown}] (漫游: ${roam_state:-false})"

ims_info=$(stream_tel_debug | awk '
    /ImsPhone extends:/ { in_ims=1; cur_slot=""; cur_sub=""; next }
    in_ims && /Phone: subId=/ {
        sub(/^.*subId=/, "", $0); cur_sub=$0; next
    }
    in_ims && /mPhoneId=/ {
        sub(/^.*mPhoneId=/, "", $0); cur_slot=$0; next
    }
    in_ims && /mImsRegistered=/ {
        sub(/^.*mImsRegistered=/, "", $0)
        if ($0 == "true" && !seen_true[cur_slot]) {
            seen_true[cur_slot]=1; reg[cur_slot]="true"
        } else if (reg[cur_slot] == "") {
            reg[cur_slot]=$0
        }
        next
    }
    in_ims && /mMmTelCapabilities=/ {
        sub(/^.*mMmTelCapabilities=/, "", $0)
        if (caps[cur_slot] == "" || index($0, "true") > 0) caps[cur_slot]=$0
        in_ims=0
        printf "SLOT=%s SUB=%s REG=%s CAPS=%s\n", cur_slot, cur_sub, (reg[cur_slot]==""?"false":reg[cur_slot]), caps[cur_slot]
    }
')

tel_reg_dump=$(dumpsys telephony.registry 2>/dev/null)
legacy_reg=$(echo "$tel_reg_dump" | grep -i "mIsImsRegistered=true")
vops_support=$(echo "$tel_reg_dump" | grep -oE "mVopsSupport = [0-9]+" | head -n 1 | grep -oE "[0-9]+")

if echo "$ims_info" | grep -q "REG=true" || [ -n "$legacy_reg" ]; then
    echo "✅ IMS VoLTE 状态: [已成功注册 (REGISTERED)]"
    echo "$ims_info" | grep "REG=true" | while IFS= read -r line; do
        slot=$(echo "$line" | sed -n 's/.*SLOT=\([^ ]*\).*/\1/p')
        subid=$(echo "$line" | sed -n 's/.*SUB=\([^ ]*\).*/\1/p')
        caps=$(echo "$line" | sed -n 's/.*CAPS=//p')
        echo "   • 卡槽 $((slot + 1)) (subId=${subid}): ${caps}"
    done
    [ "$vops_support" = "2" ] && echo "   • 基站 VoPS 语音承载: 已支持 (SUPPORTED)"
else
    echo "⚠️ IMS VoLTE 状态: [未注册 / 未就绪]"
    if [ -n "$ims_info" ]; then
        echo "$ims_info" | while IFS= read -r line; do
            echo "   • $line"
        done
    fi
    echo "   请检查移动数据、4G 增强开关、ims APN 或基带 MBN 配置。"
fi

victor_line=$(cmd overlay list 2>/dev/null | grep "com.android.theme.icon_pack.victor.systemui" | head -n 1)
case "$victor_line" in
    *"[x]"*) echo "🍇 状态栏 4点+[VoLTE] 徽标: ✅ 已启用 ($victor_line)" ;;
    *)       echo "🍇 状态栏 4点+[VoLTE] 徽标: ⚠️ 未启用 (${victor_line:-未找到})" ;;
esac
echo "=========================================="
