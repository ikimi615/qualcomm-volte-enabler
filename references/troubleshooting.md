# Qualcomm VoLTE Troubleshooting Guide (SDM660 / Android 15)

## 1. Hardware SIM Slot Selection (DSDS Restriction)
On dual-SIM Qualcomm platforms (such as Snapdragon 660 / BlackBerry Key2 `athena`), **Slot 0 (Slot 1 in physical tray)** is wired to the primary RF transceiver path with full band support and primary IMS capability.
- Always insert your active voice/VoLTE SIM into **Slot 1 (inner slot)**.
- Using Slot 2 alone frequently causes CS/IMS rejection because secondary slots on legacy DSDS modems lack full primary VoLTE provisioning.

## 2. Multi-SIM Rule: Never Lock `iccid_0` with `chattr +i`
Older single-SIM workarounds locked `/data/vendor/radio/iccid_0` immutable (`chattr +i`) after initial setup.
- **Problem**: If you swap to a different carrier SIM (e.g. China Unicom -> China Telecom / China Mobile / 3HK), `qcrild` cannot update `iccid_0` or trigger MBN re-selection cleanly, and stale settings cause IMS registration failure or modem crash loops (`sw_mbn_loaded=0` reboot bug).
- **Solution**: Run `chattr -i /data/vendor/radio/iccid_0` (automated in both `KEY2-VoLTE-Enabler.apk` and `magisk/post-fs-data.d/fix_volte.sh`), and let `KEY2 VoLTE 助手` re-apply CarrierConfig overrides, MBN mapping, and `ims` APN dynamically for whichever SIM is currently inserted.

## 3. China Unicom & China Telecom `openmkt` MBN Pitfall (and Swapping CMCC → CU/CT Stuck on `3G HSPA`)
Even when hardware `/nv/item_files/ims/IMS_enable` is `0x01`, some carrier `openmkt` software MBNs on Key2 (`mcfg_sw/generic/china/cu/commerci/openmkt/mcfg_sw.mbn` or `ct/commerci/openmkt/mcfg_sw.mbn`) lack active VoLTE policy compared to the sibling `cu/commerci/volte/mcfg_sw.mbn` or `ct/commerci/volte_op/mcfg_sw.mbn`.
- **Why swapping CMCC → China Unicom/Telecom can stay on `3G / HSPA`**: Before running the app's repair, `qcrild` writes the newly inserted SIM's ICCID into `/data/vendor/radio/iccid_0` while loading the old non-VoLTE `openmkt` MBN. Replacing `openmkt/mcfg_sw.mbn` on disk without deleting `/data/vendor/radio/iccid_0` causes `qcrild` to skip flashing the new VoLTE MBN into modem EFS.
- **Fix (automated in APK v1.2)**: `volte_engine.sh` checks SHA-256 hashes, saves an automatic `.bak` backup on first run, replaces `openmkt` with the carrier's VoLTE MBN (preserving `0440 radio:root` and `u:object_r:vendor_mbn_data_file:s0`), deletes `/data/vendor/radio/iccid_0` whenever MBN is patched or IMS remains unregistered, polls LTE/IMS registration up to 16 seconds, and prompts a single **reboot** so `qcrild` cleanly flashes the new MBN into the modem.
- Also verify the SIM's Preferred Network Type includes `LTE` (VoLTE cannot register while camped on `HSPA` / `UMTS` / `GSM`).

## 4. Android 15 Verification Changes (`TelephonyDebugService`)
In LineageOS 22.2 / Android 15, `dumpsys telephony.registry` may no longer populate `mIsImsRegistered=true`.
- Use `dumpsys activity service com.android.phone/.TelephonyDebugService` (as implemented in `scripts/verify_volte_status.sh` and `scripts/check_volte_device.sh`) to inspect live `ImsPhone`, `mImsRegistered=true`, and `mMmTelCapabilities` (`Voice: true`, `SMS: true`, `Video: true`).
- Also check `mVopsSupport = 2` in `dumpsys telephony.registry` and verify `cmd phone cc get-value -s 0 config_ims_package_override_string` returns `org.codeaurora.ims`.

## 5. Modem Stability: SSR `related` + Stopping Broken `imsrcsd`
On LineageOS 22.2 for `athena`, two background issues can trigger spontaneous reboots or log spam:
1. Qualcomm subsystem restart (`SSR`) defaults to `SYSTEM` instead of `RELATED`, causing any transient modem/DSP error to hard-reboot the entire phone.
2. Legacy `vendor.imsrcsservice` (`imsrcsd`) may crash in a `SIGABRT` loop every few seconds without affecting VoLTE calling.
- `magisk/post-fs-data.d/fix_volte.sh` and `magisk/service.d/key2_stability_guard.sh` force all `/sys/bus/msm_subsys/devices/subsys*/restart_level` nodes to `related` and stop `vendor.imsrcsservice`.

## 6. Root Errors: `error=2 (No such file or directory)`, Magisk Timeout (`code=-91`) & Android 15 `<queries>`
- **`Cannot run program "su": error=2, No such file or directory` (`code=-1`)**:
  1. Device is not actually rooted (or only Magisk App is installed without flashing a patched `boot.img`, or Root was lost after OTA — Magisk home shows `N/A`).
  2. **KernelSU / APatch**: Both hide `su` from non-whitelisted apps by default. Open KernelSU/APatch → **Superuser** → manually grant Root to **KEY2 VoLTE 助手** and disable module unmount/hide for it.
  3. **Magisk DenyList / Kitsune Mask SuList**: Make sure **KEY2 VoLTE 助手** is NOT checked in Magisk's DenyList (or IS added to SuList if using whitelist mode).
- **`Root 弹窗超时` (`code=-91`)**:
  Ensure Magisk App and `magiskd` daemon are on the **exact same version** (`su -v` vs Magisk App; if mismatched, tap **Install -> Direct Install** in Magisk and reboot).
- **Android 15 `<queries>`**: `KEY2-VoLTE-Enabler.apk` **v1.2** (`versionCode=3`) declares `<queries>` for Magisk, KernelSU, KernelSU Next, and APatch plus multi-path `su` probing.

## 7. Machine Translation Quirk: "不支持该付款方式"
In `*#*#4636#*#*` -> Phone Info -> IMS Status on Chinese locales, `Not supported` is famously mistranslated as `不支持该付款方式`. It strictly indicates IMS capability/registration is inactive, not anything payment-related. Once registered, VoLTE changes to `可用`.
