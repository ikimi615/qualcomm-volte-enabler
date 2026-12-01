---
name: qualcomm-volte-enabler
description: >-
  Enables VoLTE and IMS HD calling on Qualcomm Snapdragon devices (e.g. BlackBerry Key2
  athena, SDM660, and legacy devices running LineageOS 22.2 / Android 15) without QPST or Windows.
  Includes DIAG EFS activation, multi-SIM auto-repair APK, Android 15 verification scripts,
  and BlackBerry 4-dot + [VoLTE] status bar overlay support.
---

# Qualcomm Snapdragon VoLTE Enabler (No QPST / Multi-SIM / Android 15 Friendly)

This skill provides an end-to-end, reproducible workflow to enable and maintain Voice over LTE (VoLTE) and IMS calling on rooted Qualcomm Snapdragon devices (such as BlackBerry Key2 `athena` / SDM660 on LineageOS 22.2 / Android 15) across multiple carriers (China Unicom, China Telecom, CMCC, 3HK, etc.) without Windows or QPST.

---

## 📌 Problem Symptoms

1. **4G LTE data works, but calls immediately drop** ("No service" or "Call Ended" within 200ms) after 2G/3G CSFB sunset.
2. In `*#*#4636#*#*` -> Phone Info -> IMS Status:
   - `IMS Status: Not Registered`
   - `VoLTE / Video Calling: Not supported` (or Chinese mistranslation `不支持该付款方式`).
3. On **Android 15 (LineageOS 22.2)**: legacy `dumpsys telephony.registry | grep mIsImsRegistered` no longer reports IMS status reliably; check `dumpsys activity service com.android.phone/.TelephonyDebugService` instead.
4. **Swapping SIM cards breaks VoLTE**: Often caused by `chattr +i /data/vendor/radio/iccid_0`, mismatched China Unicom/Telecom `openmkt` MBNs, stale `com.google.android.ims` override in `carrierconfig-*.xml`, or missing `ims` APN for the newly inserted MCC/MNC.

---

## 🛠️ Step-by-Step Enablement Runbook

### Step 1: Primary SIM Slot & Hardware NV (Run Once via PC + ADB)
1. Ensure the primary voice/data SIM is inserted in **Slot 1** (`simSlotIndex=0`, wired to the primary RF/IMS chain on SDM660 DSDS devices).
2. Enable hardware IMS in Qualcomm modem EFS (`/nv/item_files/ims/IMS_enable = 0x01`):
   ```bash
   bash scripts/auto_enable_volte.sh
   ```
   Or step-by-step via `qcom-efsd` + `scripts/diag_efs_inspect.py` + `scripts/enable_volte_efs.py`, then reboot (`adb reboot`).

### Step 2: Android 15 Multi-SIM & Framework Repair (On-Device APK or Root Shell)
Install [KEY2-VoLTE-Enabler.apk](./KEY2-VoLTE-Enabler.apk) (`com.blackberry.key2.volteenabler`, v1.2) on the device:
- When inserting any new SIM card, launch **KEY2 VoLTE 助手**, grant Root access in Magisk / KernelSU / APatch (note: KernelSU & APatch hide `su` until manually allowed, causing `error=2`), and tap **"一键检测并自动修复 VoLTE"**.
- Under the hood (`app/res/raw/volte_engine.sh`):
  1. Unlocks `/data/vendor/radio/iccid_0` (`chattr -i`) so `qcrild` can re-match new SIMs cleanly (do **not** lock `iccid_0` immutable on multi-SIM setups).
  2. Sets persistent `persist.dbg.*` and `persist.vendor.radio.*` (`sw_mbn_volte=1`, `sw_mbn_openmkt=1`, `voice_on_lte=1`, `calls.on.ims=1`).
  3. Checks Slot 1 MCC/MNC and hot-patches `openmkt/mcfg_sw.mbn` -> VoLTE MBN (`.bak` backup preserved) for China Unicom (`46001/06/09`) and China Telecom (`46003/11/45502/45507`), automatically clearing `/data/vendor/radio/iccid_0` so `qcrild` reloads the updated MBN into modem EFS on reboot.
  4. Executes Android 15 live overrides (`cmd phone ims set-ims-service -s 0 -c/-d org.codeaurora.ims` and `cmd phone cc set-value -s 0 -p ...`) plus syncs matching `/data/user_de/0/com.android.phone/files/carrierconfig-*-${iccid}-*.xml`.
  5. Inserts an active `IPV4V6` `ims` APN for the active `numeric` MCC/MNC if absent, enables `volte_vt_enabled`, calls `cmd phone ims enable -s 0`, polls LTE/IMS attach up to 16s, and prompts a single reboot whenever MBN was patched or IMS remains unregistered after swapping carriers (e.g. CMCC -> China Unicom stuck on 3G `HSPA`).

### Step 3: Boot Persistence & Crash Loop Guard (Magisk Hooks)
Install:
- [magisk/post-fs-data.d/fix_volte.sh](./magisk/post-fs-data.d/fix_volte.sh) -> `/data/adb/post-fs-data.d/fix_volte.sh` (`chmod 755`)
- [magisk/service.d/key2_stability_guard.sh](./magisk/service.d/key2_stability_guard.sh) -> `/data/adb/service.d/key2_stability_guard.sh` (`chmod 755`)

These scripts switch Qualcomm subsystem `restart_level` to `related` (preventing modem hiccups from triggering full device reboot loops) and cleanly stop the crashing legacy `vendor.imsrcsservice` RCS daemon.

### Step 4: Status Bar Badge & Android 15 Verification
1. *(Optional)* Flash [magisk/BlackBerry-Status-Icons-VoLTE.zip](./magisk/BlackBerry-Status-Icons-VoLTE.zip) to restore `com.android.theme.icon_pack.victor.systemui` (BlackBerry 4-dot + `[VoLTE]` badge) and install `/system/bin/check_volte`.
2. Verify from host via [scripts/verify_volte_status.sh](./scripts/verify_volte_status.sh) or directly on device via [scripts/check_volte_device.sh](./scripts/check_volte_device.sh):
   - Confirm `mImsRegistered=true` and `Voice: true` under `TelephonyDebugService`.
   - Confirm `mVopsSupport = 2` (network VoPS supported) and an active secondary `rmnet_dataX` IMS PDN interface.
   - Place a real call (`10010` / `10086` / `10000`) and confirm the status bar remains on `4G` / `LTE` + `[VoLTE]`.

---

## 📚 References & Background Notes
- [Troubleshooting & FAQ](./references/troubleshooting.md) for Android 15 detection changes, multi-SIM `iccid_0` rules, `openmkt` MBN patching, Magisk `<queries>` / daemon mismatch fixes, and SSR `related` protection.
