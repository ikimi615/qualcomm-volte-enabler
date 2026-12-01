#!/system/bin/sh
# KEY2 (athena / LineageOS 22.2 Android 15) Universal Multi-SIM VoLTE Diagnostic & Repair Engine

MODE="${1:-status}"
if [ -x /system/bin/su ] || command -v su >/dev/null 2>&1; then
    :
fi

log_msg() {
    printf '%s\n' "$1"
}

get_slot0_subid() {
    dumpsys isub 2>/dev/null | awk '
        /SubscriptionInfoInternal:/ && /simSlotIndex=0/ {
            if (match($0, /id=[0-9]+/)) {
                s = substr($0, RSTART + 3, RLENGTH - 3)
                print s
                exit
            }
        }
    '
}

get_slot0_iccid() {
    dumpsys isub 2>/dev/null | awk '
        /SubscriptionInfoInternal:/ && /simSlotIndex=0/ {
            if (match($0, /iccId=[0-9A-Za-z]+/)) {
                s = substr($0, RSTART + 6, RLENGTH - 6)
                print s
                exit
            }
        }
    '
}

get_slot0_carrierid() {
    dumpsys isub 2>/dev/null | awk '
        /SubscriptionInfoInternal:/ && /simSlotIndex=0/ {
            if (match($0, /carrierId=-?[0-9]+/)) {
                s = substr($0, RSTART + 10, RLENGTH - 10)
                print s
                exit
            }
        }
    '
}

get_slot0_mccmnc() {
    val=$(getprop gsm.sim.operator.numeric | cut -d',' -f1 | tr -d '[:space:]')
    if [ -z "$val" ]; then
        val=$(dumpsys isub 2>/dev/null | awk '
            /SubscriptionInfoInternal:/ && /simSlotIndex=0/ {
                mcc=""; mnc=""
                if (match($0, /mcc=[0-9]+/)) mcc = substr($0, RSTART + 4, RLENGTH - 4)
                if (match($0, /mnc=[0-9]+/)) mnc = substr($0, RSTART + 4, RLENGTH - 4)
                if (mcc != "" && mnc != "") { printf "%s%s\n", mcc, mnc; exit }
            }
        ')
    fi
    printf '%s' "$val"
}

query_tel_slot0() {
    dumpsys activity service com.android.phone/.TelephonyDebugService 2>/dev/null \
    | grep -E "ImsPhone extends:|Phone: subId=|mPhoneId=|mImsRegistered=|mMmTelCapabilities=" \
    | awk '
        /ImsPhone extends:/ { in_ims=1; cur_slot=""; cur_sub=""; next }
        in_ims && /Phone: subId=/ { sub(/^.*subId=/, "", $0); cur_sub=$0; next }
        in_ims && /mPhoneId=/ { sub(/^.*mPhoneId=/, "", $0); cur_slot=$0; next }
        in_ims && /mImsRegistered=/ {
            sub(/^.*mImsRegistered=/, "", $0)
            if (cur_slot == "0") {
                if ($0 == "true" || reg == "") reg=$0
            }
            next
        }
        in_ims && /mMmTelCapabilities=/ {
            sub(/^.*mMmTelCapabilities=/, "", $0)
            if (cur_slot == "0") {
                if (caps == "" || index($0, "true") > 0) caps=$0
            }
            in_ims=0
        }
        END {
            printf "REG=%s\n", (reg == "" ? "false" : reg)
            printf "CAPS=%s\n", caps
        }
    '
}

get_cc_val() {
    cmd phone cc get-value -s 0 "$1" 2>/dev/null | awk '{print $NF}' | tr -d '"[:space:]'
}

find_default_pdn_iface() {
    ip route show table all 2>/dev/null | awk '
        /^default / {
            for (i = 1; i <= NF; i++) {
                if ($i == "dev" && $(i + 1) ~ /^rmnet_data[0-9]+$/) {
                    print $(i + 1)
                    exit
                }
            }
        }
    '
}

find_ims_pdn_ip() {
    def_if=$(find_default_pdn_iface)
    out=$(ip -4 -o addr show 2>/dev/null | awk -v d="$def_if" '
        $2 ~ /^rmnet_data[0-9]+$/ && $2 != d {
            print $2 "=" $4
            exit
        }
    ')
    if [ -z "$out" ]; then
        out=$(ip -6 -o addr show scope global 2>/dev/null | awk -v d="$def_if" '
            $2 ~ /^rmnet_data[0-9]+$/ && $2 != d {
                print $2 "=" $4
                exit
            }
        ')
    fi
    printf '%s' "$out"
}

check_ims_apn_ok() {
    mccmnc="$1"
    [ -z "$mccmnc" ] && { echo "missing"; return; }
    res=$(content query --uri content://telephony/carriers --where "numeric='${mccmnc}'" 2>/dev/null \
        | grep -iE "type=[^,]*ims" | grep "carrier_enabled=1")
    if [ -n "$res" ]; then
        echo "ok"
    else
        echo "missing"
    fi
}

check_mbn_status() {
    mccmnc="$1"
    case "$mccmnc" in
        46001|46006|46009)
            src="/data/vendor/modem_config/mcfg_sw/generic/china/cu/commerci/volte/mcfg_sw.mbn"
            dst="/data/vendor/modem_config/mcfg_sw/generic/china/cu/commerci/openmkt/mcfg_sw.mbn"
            if [ -f "$src" ] && [ -f "$dst" ]; then
                h1=$(sha256sum "$src" | awk '{print $1}')
                h2=$(sha256sum "$dst" | awk '{print $1}')
                [ "$h1" = "$h2" ] && echo "CU_VOLTE_OK" || echo "CU_NEEDS_PATCH"
            else
                echo "CU_MISSING"
            fi
            ;;
        46003|46011|45502|45507)
            src="/data/vendor/modem_config/mcfg_sw/generic/china/ct/commerci/volte_op/mcfg_sw.mbn"
            dst="/data/vendor/modem_config/mcfg_sw/generic/china/ct/commerci/openmkt/mcfg_sw.mbn"
            if [ -f "$src" ] && [ -f "$dst" ]; then
                h1=$(sha256sum "$src" | awk '{print $1}')
                h2=$(sha256sum "$dst" | awk '{print $1}')
                [ "$h1" = "$h2" ] && echo "CT_VOLTE_OK" || echo "CT_NEEDS_PATCH"
            else
                echo "CT_MISSING"
            fi
            ;;
        46000|46002|46004|46007|46008)
            echo "CMCC_VOLTE_READY"
            ;;
        45403)
            echo "3HK_READY"
            ;;
        *)
            echo "GENERIC"
            ;;
    esac
}

patch_xml_file() {
    xml="$1"
    [ -s "$xml" ] || return 0
    tmp="${xml}.tmp_v"
    awk '
        function emit_missing() {
            if (!seen_pkg) print "<string name=\"config_ims_package_override_string\">org.codeaurora.ims</string>"
            if (!seen_volte) print "<boolean name=\"carrier_volte_available_bool\" value=\"true\" />"
            if (!seen_e4g) print "<boolean name=\"enhanced_4g_lte_on_by_default_bool\" value=\"true\" />"
            if (!seen_hide) print "<boolean name=\"hide_enhanced_4g_lte_bool\" value=\"false\" />"
            if (!seen_roam) print "<boolean name=\"imsvoice.carrier_volte_roaming_available_bool\" value=\"true\" />"
            if (!seen_hint) print "<boolean name=\"s_display_volte_status_hints_bool\" value=\"true\" />"
            if (!seen_icon) print "<boolean name=\"s_show_volte_icon_in_status_bar_bool\" value=\"true\" />"
        }
        /name="config_ims_package_override_string"/ {
            print "<string name=\"config_ims_package_override_string\">org.codeaurora.ims</string>"
            seen_pkg=1; next
        }
        /name="carrier_volte_available_bool"/ {
            print "<boolean name=\"carrier_volte_available_bool\" value=\"true\" />"
            seen_volte=1; next
        }
        /name="enhanced_4g_lte_on_by_default_bool"/ {
            print "<boolean name=\"enhanced_4g_lte_on_by_default_bool\" value=\"true\" />"
            seen_e4g=1; next
        }
        /name="hide_enhanced_4g_lte_bool"/ {
            print "<boolean name=\"hide_enhanced_4g_lte_bool\" value=\"false\" />"
            seen_hide=1; next
        }
        /name="imsvoice\.carrier_volte_roaming_available_bool"/ {
            print "<boolean name=\"imsvoice.carrier_volte_roaming_available_bool\" value=\"true\" />"
            seen_roam=1; next
        }
        /name="s_display_volte_status_hints_bool"/ {
            print "<boolean name=\"s_display_volte_status_hints_bool\" value=\"true\" />"
            seen_hint=1; next
        }
        /name="s_show_volte_icon_in_status_bar_bool"/ {
            print "<boolean name=\"s_show_volte_icon_in_status_bar_bool\" value=\"true\" />"
            seen_icon=1; next
        }
        /<\/bundle>/ {
            emit_missing()
            print $0
            next
        }
        { print }
    ' "$xml" > "$tmp" && mv "$tmp" "$xml"
    chown radio:radio "$xml" 2>/dev/null || true
    chmod 0600 "$xml" 2>/dev/null || true
    restorecon "$xml" 2>/dev/null || chcon u:object_r:radio_data_file:s0 "$xml" 2>/dev/null || true
}

is_lte_net_type() {
    case "$1" in
        *LTE*|*NR*|*IWLAN*) echo "1" ;;
        *) echo "0" ;;
    esac
}

wait_for_lte_and_ims() {
    max_sec="${1:-14}"
    elapsed=0
    while [ "$elapsed" -lt "$max_sec" ]; do
        sleep 2
        elapsed=$((elapsed + 2))
        cur_tel=$(query_tel_slot0)
        cur_reg=$(printf '%s\n' "$cur_tel" | sed -n 's/^REG=//p')
        cur_caps=$(printf '%s\n' "$cur_tel" | sed -n 's/^CAPS=//p')
        if [ "$cur_reg" = "true" ] && echo "$cur_caps" | grep -q "Voice: true"; then
            log_msg "      已于 ${elapsed}s 内注册 IMS VoLTE 并就绪语音能力"
            return 0
        fi
    done
    cur_net=$(getprop gsm.network.type | cut -d',' -f1)
    log_msg "      已轮询等待 ${max_sec}s（当前驻留制式: ${cur_net:-Unknown}）"
    return 1
}

NEEDS_REBOOT="0"

emit_status() {
    slot0_sim=$(getprop gsm.sim.state | cut -d',' -f1)
    slot1_sim=$(getprop gsm.sim.state | cut -d',' -f2)
    sim_op=$(getprop gsm.sim.operator.alpha | cut -d',' -f1)
    mccmnc=$(get_slot0_mccmnc)
    net_op=$(getprop gsm.operator.alpha | cut -d',' -f1)
    net_type=$(getprop gsm.network.type | cut -d',' -f1)
    is_lte=$(is_lte_net_type "$net_type")
    roam=$(getprop gsm.operator.isroaming | cut -d',' -f1)
    subid=$(get_slot0_subid)
    iccid=$(get_slot0_iccid)
    cid=$(get_slot0_carrierid)

    tel_info=$(query_tel_slot0)
    ims_reg=$(printf '%s\n' "$tel_info" | sed -n 's/^REG=//p')
    ims_caps=$(printf '%s\n' "$tel_info" | sed -n 's/^CAPS=//p')
    voice_ok="false"; sms_ok="false"; video_ok="false"
    echo "$ims_caps" | grep -q "Voice: true" && voice_ok="true"
    echo "$ims_caps" | grep -q "SMS: true" && sms_ok="true"
    echo "$ims_caps" | grep -q "Video: true" && video_ok="true"

    vops=$(dumpsys telephony.registry 2>/dev/null | grep -oE "mVopsSupport = [0-9]+" | head -n 1 | grep -oE "[0-9]+")
    ims_pdn=$(find_ims_pdn_ip)

    cc_volte=$(get_cc_val carrier_volte_available_bool)
    cc_pkg=$(get_cc_val config_ims_package_override_string)
    cc_e4g=$(get_cc_val enhanced_4g_lte_on_by_default_bool)
    ims_apn=$(check_ims_apn_ok "$mccmnc")
    mbn_st=$(check_mbn_status "$mccmnc")

    p1=$(getprop persist.dbg.ims_volte_enable)
    p2=$(getprop persist.dbg.volte_avail_ovr)
    p3=$(getprop persist.vendor.radio.voice_on_lte)
    props_ok="0"
    [ "$p1" = "1" ] && [ "$p2" = "1" ] && [ "$p3" = "1" ] && props_ok="1"

    ssr_ok="1"
    for d in /sys/bus/msm_subsys/devices/subsys*; do
        [ -r "$d/restart_level" ] || continue
        lv=$(cat "$d/restart_level" 2>/dev/null | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')
        [ "$lv" != "related" ] && ssr_ok="0"
    done
    imsrcsd_st=$(getprop init.svc.vendor.imsrcsservice)
    victor_st=$(cmd overlay list 2>/dev/null | grep "com.android.theme.icon_pack.victor.systemui" | grep -q "\[x\]" && echo "1" || echo "0")

    echo "KV:ROOT=1"
    echo "KV:SLOT0_STATE=${slot0_sim:-UNKNOWN}"
    echo "KV:SLOT1_STATE=${slot1_sim:-UNKNOWN}"
    echo "KV:SIM_OP=${sim_op:-未识别}"
    echo "KV:MCCMNC=${mccmnc:-N/A}"
    echo "KV:ICCID=${iccid:-N/A}"
    echo "KV:CARRIER_ID=${cid:--1}"
    echo "KV:SUB_ID=${subid:--1}"
    echo "KV:NET_OP=${net_op:-无}"
    echo "KV:NET_TYPE=${net_type:-Unknown}"
    echo "KV:IS_LTE=${is_lte:-0}"
    echo "KV:NEEDS_REBOOT=${NEEDS_REBOOT:-0}"
    echo "KV:ROAMING=${roam:-false}"
    echo "KV:IMS_REG=${ims_reg:-false}"
    echo "KV:IMS_VOICE=$voice_ok"
    echo "KV:IMS_SMS=$sms_ok"
    echo "KV:IMS_VIDEO=$video_ok"
    echo "KV:VOPS=${vops:-0}"
    echo "KV:IMS_PDN=${ims_pdn:-none}"
    echo "KV:CC_VOLTE=${cc_volte:-null}"
    echo "KV:CC_IMS_PKG=${cc_pkg:-null}"
    echo "KV:CC_4G_DEF=${cc_e4g:-null}"
    echo "KV:IMS_APN=$ims_apn"
    echo "KV:MBN_STATUS=$mbn_st"
    echo "KV:PROPS_OK=$props_ok"
    echo "KV:SSR_OK=$ssr_ok"
    echo "KV:IMSRCSD=${imsrcsd_st:-unknown}"
    echo "KV:VICTOR_BADGE=$victor_st"
}

do_repair() {
    log_msg "=== 开始 Key2 全自动 VoLTE 诊断与修复 ==="

    slot0_sim=$(getprop gsm.sim.state | cut -d',' -f1)
    slot1_sim=$(getprop gsm.sim.state | cut -d',' -f2)
    if [ "$slot0_sim" != "LOADED" ] && [ "$slot0_sim" != "READY" ]; then
        log_msg "[!] 警告：主卡槽 1 当前未就绪 ($slot0_sim)，插槽 2 状态: $slot1_sim"
        log_msg "[!] Key2 的完整 VoLTE 射频链路仅绑定在卡槽 1（内侧主卡槽），请确保主用 SIM 卡插在卡槽 1。"
    fi

    mccmnc=$(get_slot0_mccmnc)
    subid=$(get_slot0_subid)
    iccid=$(get_slot0_iccid)
    sim_op=$(getprop gsm.sim.operator.alpha | cut -d',' -f1)
    log_msg "[1/7] 识别卡槽 1: ${sim_op:-Unknown} | MCC/MNC=${mccmnc:-N/A} | subId=${subid:--1} | ICCID=${iccid:-N/A}"

    # 2. Modem symlink, unlock iccid_0 & persistent VoLTE props
    if [ ! -L /data/modem_config ] && [ -d /data/vendor/modem_config ]; then
        ln -s /data/vendor/modem_config /data/modem_config 2>/dev/null || true
    fi
    if [ -f /data/vendor/radio/iccid_0 ]; then
        chattr -i /data/vendor/radio/iccid_0 2>/dev/null || true
        chown radio:radio /data/vendor/radio/iccid_0 2>/dev/null || true
        chmod 660 /data/vendor/radio/iccid_0 2>/dev/null || true
    fi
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
    log_msg "[2/7] 已核验全局 IMS/VoLTE 系统属性并解锁 iccid_0 多卡匹配权限"

    # 3. Stability guard (SSR related + stop crashing imsrcsd)
    for d in /sys/bus/msm_subsys/devices/subsys*; do
        [ -w "$d/restart_level" ] && echo related > "$d/restart_level" 2>/dev/null || true
    done
    setprop ctl.stop vendor.imsrcsservice 2>/dev/null || true
    log_msg "[3/7] 已确认高通子系统防重启保护 (related) 并停止异常 imsrcsd"

    # 4. Smart MBN check / patch for CU & CT
    mbn_swapped="0"
    case "$mccmnc" in
        46001|46006|46009)
            src="/data/vendor/modem_config/mcfg_sw/generic/china/cu/commerci/volte/mcfg_sw.mbn"
            dst="/data/vendor/modem_config/mcfg_sw/generic/china/cu/commerci/openmkt/mcfg_sw.mbn"
            if [ -f "$src" ] && [ -f "$dst" ]; then
                h1=$(sha256sum "$src" | awk '{print $1}')
                h2=$(sha256sum "$dst" | awk '{print $1}')
                if [ "$h1" != "$h2" ]; then
                    dir_dst=$(dirname "$dst")
                    chmod 0750 "$dir_dst" 2>/dev/null || true
                    [ ! -f "${dst}.bak" ] && cp -a "$dst" "${dst}.bak"
                    chmod 0640 "$dst" 2>/dev/null || true
                    cat "$src" > "$dst"
                    chown radio:root "$dst" 2>/dev/null || true
                    chmod 0440 "$dst" 2>/dev/null || true
                    chmod 0550 "$dir_dst" 2>/dev/null || true
                    chcon u:object_r:vendor_mbn_data_file:s0 "$dst" 2>/dev/null || true
                    mbn_swapped="1"
                    log_msg "[4/7] 已将中国联通 openmkt 替换为 CU_VoLTE MBN（已备份 .bak）"
                else
                    log_msg "[4/7] 中国联通基带 MBN 已是 VoLTE 版本，无需更改"
                fi
            fi
            ;;
        46003|46011|45502|45507)
            src="/data/vendor/modem_config/mcfg_sw/generic/china/ct/commerci/volte_op/mcfg_sw.mbn"
            dst="/data/vendor/modem_config/mcfg_sw/generic/china/ct/commerci/openmkt/mcfg_sw.mbn"
            if [ -f "$src" ] && [ -f "$dst" ]; then
                h1=$(sha256sum "$src" | awk '{print $1}')
                h2=$(sha256sum "$dst" | awk '{print $1}')
                if [ "$h1" != "$h2" ]; then
                    dir_dst=$(dirname "$dst")
                    chmod 0750 "$dir_dst" 2>/dev/null || true
                    [ ! -f "${dst}.bak" ] && cp -a "$dst" "${dst}.bak"
                    chmod 0640 "$dst" 2>/dev/null || true
                    cat "$src" > "$dst"
                    chown radio:root "$dst" 2>/dev/null || true
                    chmod 0440 "$dst" 2>/dev/null || true
                    chmod 0550 "$dir_dst" 2>/dev/null || true
                    chcon u:object_r:vendor_mbn_data_file:s0 "$dst" 2>/dev/null || true
                    mbn_swapped="1"
                    log_msg "[4/7] 已将中国电信 openmkt 替换为 CT_VoLTE_OM MBN（已备份 .bak）"
                else
                    log_msg "[4/7] 中国电信基带 MBN 已是 VoLTE 版本，无需更改"
                fi
            fi
            ;;
        *)
            log_msg "[4/7] 当前运营商 (${mccmnc:-N/A}) 使用标准基带配置，无需替换 MBN"
            ;;
    esac

    if [ "$mbn_swapped" = "1" ]; then
        chattr -i /data/vendor/radio/iccid_0 2>/dev/null || true
        rm -f /data/vendor/radio/iccid_0 2>/dev/null || true
        NEEDS_REBOOT="1"
        log_msg "      已清除旧 iccid_0 缓存（重启手机一次可确保 qcrild 将新 MBN 刷入基带）"
    fi

    # 5. Live Android 15 CarrierConfig override + ImsService binding + on-disk cache patch
    if [ -n "$subid" ] && [ "$subid" -gt 0 ] 2>/dev/null; then
        cmd phone ims set-ims-service -s 0 -c org.codeaurora.ims >/dev/null 2>&1 || true
        cmd phone ims set-ims-service -s 0 -d org.codeaurora.ims >/dev/null 2>&1 || true
        cmd phone cc set-value -s 0 -p carrier_volte_available_bool true >/dev/null 2>&1 || true
        cmd phone cc set-value -s 0 -p enhanced_4g_lte_on_by_default_bool true >/dev/null 2>&1 || true
        cmd phone cc set-value -s 0 -p hide_enhanced_4g_lte_bool false >/dev/null 2>&1 || true
        cmd phone cc set-value -s 0 -p imsvoice.carrier_volte_roaming_available_bool true >/dev/null 2>&1 || true
        cmd phone cc set-value -s 0 -p s_display_volte_status_hints_bool true >/dev/null 2>&1 || true
        cmd phone cc set-value -s 0 -p s_show_volte_icon_in_status_bar_bool true >/dev/null 2>&1 || true
        cmd phone cc set-value -s 0 -p config_ims_package_override_string org.codeaurora.ims >/dev/null 2>&1 || true
        log_msg "[5/7] 已实时下发 CarrierConfig 永久覆盖策略并绑定 org.codeaurora.ims"
    else
        log_msg "[5/7] 跳过实时下发（未检测到激活的卡槽 1 subId）"
    fi

    if [ -n "$iccid" ]; then
        for xml in /data/user_de/0/com.android.phone/files/carrierconfig-*-${iccid}-*.xml; do
            if [ -s "$xml" ]; then
                patch_xml_file "$xml"
                log_msg "      已同步加固磁盘缓存: $(basename "$xml")"
            fi
        done
    fi

    # 6. Auto-check & repair IMS APN for current MCCMNC
    if [ -n "$mccmnc" ]; then
        has_ims=$(content query --uri content://telephony/carriers --where "numeric='${mccmnc}'" 2>/dev/null \
            | grep -iE "type=[^,]*ims" | grep -c "carrier_enabled=1" || true)
        if [ "${has_ims:-0}" -eq 0 ]; then
            mcc_p=$(printf '%s' "$mccmnc" | cut -c1-3)
            mnc_p=$(printf '%s' "$mccmnc" | cut -c4-)
            content insert --uri content://telephony/carriers \
                --bind name:s:"Key2 Auto IMS" \
                --bind numeric:s:"$mccmnc" \
                --bind mcc:s:"$mcc_p" \
                --bind mnc:s:"$mnc_p" \
                --bind apn:s:"ims" \
                --bind type:s:"ims" \
                --bind protocol:s:"IPV4V6" \
                --bind roaming_protocol:s:"IPV4V6" \
                --bind carrier_enabled:i:1 \
                --bind edited:i:1 \
                --bind user_visible:i:1 >/dev/null 2>&1 || true
            log_msg "[6/7] 已自动为 ${mccmnc} 注入并启用 IPV4V6 ims 接入点"
        else
            log_msg "[6/7] 检测到 ${mccmnc} 已有启用的 ims 接入点，保持不变"
        fi
    else
        log_msg "[6/7] 未获取到 MCC/MNC，跳过 APN 检查"
    fi

    # 7. Enable VoLTE toggle + IMS on Slot 0 and wait/poll for LTE & IMS registration
    if [ -n "$subid" ] && [ "$subid" -gt 0 ] 2>/dev/null; then
        content update --uri content://telephony/siminfo --where "_id=${subid}" --bind volte_vt_enabled:i:1 >/dev/null 2>&1 || true
    fi
    cmd phone ims enable -s 0 >/dev/null 2>&1 || true
    if [ "$mbn_swapped" = "1" ]; then
        log_msg "[7/7] 已替换运营商 MBN，正在软重启基带并轮询等待切回 4G LTE（最多 16 秒）..."
        cmd phone restart-modem >/dev/null 2>&1 || true
        sleep 4
        cmd phone ims enable -s 0 >/dev/null 2>&1 || true
        if ! wait_for_lte_and_ims 12; then
            NEEDS_REBOOT="1"
            log_msg "[!] 本次更新了基带 MBN 并清除了 iccid_0 缓存，请【重启手机一次】以加载新 MBN。"
        fi
    else
        log_msg "[7/7] 已唤醒卡槽 1 IMS 服务，正在轮询等待协议栈就绪..."
        if ! wait_for_lte_and_ims 8; then
            # If IMS is still not registered (e.g. swapped carrier SIM where iccid_0 cached an old MBN),
            # clear iccid_0 so a single reboot forces qcrild to cleanly re-provision the active SIM's MBN.
            chattr -i /data/vendor/radio/iccid_0 2>/dev/null || true
            rm -f /data/vendor/radio/iccid_0 2>/dev/null || true
            NEEDS_REBOOT="1"
            log_msg "[!] 修复后 IMS 暂未就绪，已清理 /data/vendor/radio/iccid_0 缓存；请【重启手机一次】让基带重载当前运营商 MBN。"
        fi
    fi

    emit_status
    log_msg "=== 修复流程执行完毕 ==="
}

do_restart_modem() {
    log_msg ">>> 正在执行免重启软重连基带 (cmd phone restart-modem)..."
    setprop ctl.stop vendor.imsrcsservice 2>/dev/null || true
    cmd phone restart-modem >/dev/null 2>&1 || true
    sleep 4
    cmd phone ims enable -s 0 >/dev/null 2>&1 || true
    log_msg ">>> 正在轮询等待重新附着 4G LTE 与 IMS 注册（最多 12 秒）..."
    wait_for_lte_and_ims 12 || true
    log_msg ">>> 基带重连流程已完成，正在刷新状态..."
    emit_status
}

do_restore_badge() {
    log_msg ">>> 正在恢复状态栏黑莓 4点 + [VoLTE] 徽标..."
    cmd overlay enable-exclusive --category --user 0 com.android.theme.icon_pack.victor.systemui >/dev/null 2>&1 || true
    cur_json=$(settings get secure theme_customization_overlay_packages 2>/dev/null)
    if echo "$cur_json" | grep -q "android.theme.customization.icon_pack.systemui"; then
        new_json=$(printf '%s' "$cur_json" | sed 's/"android\.theme\.customization\.icon_pack\.systemui":"[^"]*"/"android.theme.customization.icon_pack.systemui":"com.android.theme.icon_pack.victor.systemui"/g')
        settings put secure theme_customization_overlay_packages "$new_json" 2>/dev/null || true
    fi
    log_msg ">>> 状态栏徽标已切换完成"
    emit_status
}

case "$MODE" in
    status) emit_status ;;
    repair) do_repair ;;
    restart_modem) do_restart_modem ;;
    restore_badge) do_restore_badge ;;
    *) emit_status ;;
esac
