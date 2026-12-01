# Qualcomm VoLTE Enabler (No QPST / Multi-SIM / Android 15 Friendly)

[![GitHub Repo](https://img.shields.io/badge/GitHub-ikimi615%2Fqualcomm--volte--enabler-181717.svg?logo=github)](https://github.com/ikimi615/qualcomm-volte-enabler)
[![Qualcomm](https://img.shields.io/badge/Qualcomm-Snapdragon%20SDM660-blue.svg)](https://www.qualcomm.com/)
[![Android](https://img.shields.io/badge/Android-Oreo%20to%2015-green.svg)](https://source.android.com/)
[![LineageOS](https://img.shields.io/badge/LineageOS-22.2%20(Android%2015)-orange.svg)](https://lineageos.org/)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

[English](#english) | [中文说明](#中文说明)

---

## English

### 📌 Overview
**Qualcomm VoLTE Enabler** is an open-source toolkit, Android companion app (**KEY2 VoLTE Enabler**), Magisk status-badge module, and [Google Antigravity](https://github.com/) Agent Skill to enable **Voice over LTE (VoLTE)** and **IMS HD Calling** on rooted Qualcomm Snapdragon devices without Windows, QPST, or PDC tools.

Battle-tested on **BlackBerry Key2 (`athena`, SDM660)** running **LineageOS 22.2 (Android 15)** across **China Unicom, China Telecom, China Mobile, and 3HK** SIM cards.

### ✨ What's New (v2.1 / APK v1.2 · Android 15 + Multi-SIM Release)
1. **On-Device Android App ([KEY2-VoLTE-Enabler.apk](KEY2-VoLTE-Enabler.apk) v1.2)**:
   - One-tap **Check & Auto-Repair VoLTE** directly on the phone after swapping any SIM card — no PC needed after initial hardware EFS activation.
   - Dynamically identifies Slot 1 carrier (`MCC/MNC`, `subId`, `ICCID`), unlocks and clears stale `/data/vendor/radio/iccid_0` cache whenever carrier MBN is patched or IMS remains unregistered (fixing CMCC → China Unicom/Telecom swaps stuck on old MBN / `3G HSPA`), automatically maps China Unicom / China Telecom `openmkt` MBN profiles to VoLTE-enabled MBNs (`.bak` backup preserved), applies Android 15 `cmd phone cc` + `org.codeaurora.ims` overrides, injects an `IPV4V6` `ims` APN if missing, and polls LTE/IMS attach up to 16s after soft modem reload (`cmd phone restart-modem`).
   - Built-in **non-LTE (`HSPA/UMTS/GSM`)** status warning + reboot reminder after MBN changes, multi-path `su` probing, Android 15 `<queries>` support for **Magisk / KernelSU / KernelSU Next / APatch**, and clear diagnostics when `su` is missing (`error=2`) or `magiskd` daemon versions mismatch.
   - Standalone Gradle-free source & build script in [`app/`](app/) (`bash app/build_apk.sh`).
2. **Android 15 Verification Scripts**:
   - Updated [`scripts/verify_volte_status.sh`](scripts/verify_volte_status.sh) and on-device [`scripts/check_volte_device.sh`](scripts/check_volte_device.sh) (`/system/bin/check_volte`) to query `TelephonyDebugService` (`ImsPhone`, `mImsRegistered`, `mMmTelCapabilities`), `mVopsSupport`, `CarrierConfig`, and status bar badge state on Android 15 (with fallback to legacy `telephony.registry`).
3. **BlackBerry 4-Dot + `[VoLTE]` Status Bar Module ([`magisk/BlackBerry-Status-Icons-VoLTE.zip`](magisk/BlackBerry-Status-Icons-VoLTE.zip))**:
   - Restores the classic BlackBerry status icon overlay (`com.android.theme.icon_pack.victor.systemui`) using `cmd overlay enable-exclusive --category` on boot and bundles Android 15 `/system/bin/check_volte`.
4. **Multi-SIM Stability Hooks ([`magisk/post-fs-data.d/fix_volte.sh`](magisk/post-fs-data.d/fix_volte.sh) & [`magisk/service.d/key2_stability_guard.sh`](magisk/service.d/key2_stability_guard.sh))**:
   - **Important upgrade**: Ensures `/data/vendor/radio/iccid_0` is **not** locked immutable (`chattr -i`) so swapping SIM cards works smoothly.
   - Sets Qualcomm subsystem `restart_level` to `related` and stops crashing legacy `vendor.imsrcsservice` to prevent full system reboot loops.

---

### 🛠️ Quick Start

#### Option 1: Initial Baseband NV Activation (PC + ADB, Run Once)
If your Qualcomm device has never had `/nv/item_files/ims/IMS_enable` flipped to `0x01` in modem EFS:
```bash
git clone https://github.com/ikimi615/qualcomm-volte-enabler.git
cd qualcomm-volte-enabler
bash scripts/auto_enable_volte.sh
```
Reboot the device once prompted, then verify on Android 15 or earlier:
```bash
bash scripts/verify_volte_status.sh
```

#### Option 2: Multi-SIM Auto-Repair on the Phone (`KEY2-VoLTE-Enabler.apk`)
Once hardware `IMS_enable = 0x01` is active:
1. Install [`KEY2-VoLTE-Enabler.apk`](KEY2-VoLTE-Enabler.apk) on your rooted phone (`adb install -r KEY2-VoLTE-Enabler.apk`).
2. Whenever you insert a new SIM card (e.g. switching between China Unicom, China Telecom, China Mobile, or 3HK) into **Slot 1**, open **KEY2 VoLTE 助手**, grant Root permission in Magisk, and tap **"一键检测并自动修复 VoLTE"**.
   - *(Optional)* Copy `magisk/post-fs-data.d/fix_volte.sh` to `/data/adb/post-fs-data.d/` and `magisk/service.d/key2_stability_guard.sh` to `/data/adb/service.d/` (`chmod 755`) for boot-time SSR & property protection.
   - *(Optional)* Flash [`magisk/BlackBerry-Status-Icons-VoLTE.zip`](magisk/BlackBerry-Status-Icons-VoLTE.zip) in Magisk Manager to enable the classic BlackBerry 4-dot + `[VoLTE]` badge and `/system/bin/check_volte`.

#### Building the APK from Source
No Gradle or Android Studio project import required (requires Android SDK `build-tools` + `platforms/android-35` and JDK 11+):
```bash
bash app/build_apk.sh
```

---

## 中文说明

### 📌 项目简介
**Qualcomm VoLTE Enabler** 是一个面向高通骁龙平台（基于 **BlackBerry Key2 / `athena` / 骁龙 660** + **LineageOS 22.2 Android 15** 实机深度打磨）的免 QPST 开源工具集，现已演进为包含 **电脑端基带激活脚本 + 手机端一键多卡修复 APK + Android 15 检测脚本 + 黑莓 `[VoLTE]` 状态栏徽标模块** 的完整方案，支持**中国联通、中国电信、中国移动、香港 3HK 等多运营商 SIM 卡热切换**。

### ✨ 本次重大更新（v2.1 / APK v1.2 · Android 15 & 全自动多卡适配版）

#### 1. 全新手机端「KEY2 VoLTE 助手」APK（[KEY2-VoLTE-Enabler.apk](KEY2-VoLTE-Enabler.apk) v1.2）
无需每次换卡都连电脑！在底包硬件 EFS 已打开 `IMS_enable = 0x01` 后，无论换入**联通、电信、移动还是境外卡**，插在卡槽 1 打开 App 点一下**「一键检测并自动修复 VoLTE」**即可自动完成全套适配：
* **多卡 MBN 智能自愈与 `iccid_0` 缓存清理（v1.2 新增）**：检测联通（`46001/06/09`）或电信（`46003/11`）时，自动检查并将 `openmkt/mcfg_sw.mbn` 替换为官方 VoLTE MBN（自动保留 `.bak` 原版备份）；当替换新 MBN 或跨运营商换卡后 IMS 暂未就绪时，自动清除 `/data/vendor/radio/iccid_0` 缓存并提示**重启手机一次**，解决先插移动再换联通/电信时 `qcrild` 沿用旧缓存导致停留在 3G `HSPA` 的问题。
* **智能 LTE 轮询与 3G/非 4G 告警（v1.2 新增）**：`restart-modem` 后改为最多轮询等待 16 秒直至附着 LTE 与 IMS 就绪；若手机仍停留在 `HSPA`/`UMTS`/`GSM`，界面直接醒目标注「未驻留 4G」并给出首选网络/飞行模式/重启排查指引。
* **Android 15 实时策略下发**：通过 `cmd phone ims set-ims-service` 强制绑定 `org.codeaurora.ims`，使用 `cmd phone cc set-value` 实时下发 `carrier_volte_available_bool`、`enhanced_4g_lte_on_by_default_bool`、`imsvoice.carrier_volte_roaming_available_bool` 等策略并同步回写当前 ICCID 的磁盘 `carrierconfig-*.xml` 缓存。
* **自动补全 `ims` 接入点**：若当前运营商缺少已启用的 `ims` APN，自动注入 `IPV4V6` `ims` APN 并打开卡槽 1 VoLTE 开关。
* **多路径 `su` 探测与全 Root 管理器适配（v1.2 升级）**：在 `AndroidManifest.xml` 中声明 **Magisk / KernelSU / KernelSU Next / APatch** 的 `<queries>` 包可见性并支持一键跳转对应管理器；遇到 `error=2 (No such file or directory)` 时直接展示「未刷入 Root / KernelSU·APatch 隐藏 `su` / Magisk 排除列表与 SuList」分步中文排查指引。
* **完整源码可复现构建**：纯原生 Java + Shell 引擎（零第三方闭源依赖），源码位于 [`app/`](app/)，可直接执行 `bash app/build_apk.sh` 编译签名。

#### 2. 适配 Android 15 的 VoLTE 检测脚本
* Android 15 废弃了旧版 `dumpsys telephony.registry` 中的 `mIsImsRegistered` 字段。新版 [`scripts/verify_volte_status.sh`](scripts/verify_volte_status.sh)（电脑 ADB 端）与 [`scripts/check_volte_device.sh`](scripts/check_volte_device.sh)（手机 `/system/bin/check_volte`）改为解析 `TelephonyDebugService`（`ImsPhone` / `mImsRegistered` / `mMmTelCapabilities` Voice·SMS·Video 能力）及 `mVopsSupport`，同时兼容旧版本 Android。

#### 3. 黑莓四点 + `[VoLTE]` 状态栏徽标模块与多卡稳定性脚本
* 更新 [`magisk/BlackBerry-Status-Icons-VoLTE.zip`](magisk/BlackBerry-Status-Icons-VoLTE.zip)（v2.0）：使用 `cmd overlay enable-exclusive --category --user 0 com.android.theme.icon_pack.victor.systemui` 在开机后稳定独占激活经典黑莓四点与 `[VoLTE]` 状态栏图标，并随模块内置新版 Android 15 `/system/bin/check_volte`。
* 新增 [`magisk/post-fs-data.d/fix_volte.sh`](magisk/post-fs-data.d/fix_volte.sh) 与 [`magisk/service.d/key2_stability_guard.sh`](magisk/service.d/key2_stability_guard.sh)：
  * **关键修正**：不再使用 `chattr +i` 锁死 `iccid_0`（旧方案锁死 `iccid_0` 会导致换新 SIM 卡时 `qcrild` 无法匹配新运营商），也不再每次开机强制重置 `sw_mbn_loaded=0`。
  * **防重启保护**：将高通子系统 `restart_level` 设为 `related` 并停止持续崩溃的废弃 `vendor.imsrcsservice`，避免基带波动拉崩整机。

---

### 📦 目录结构
```text
qualcomm-volte-enabler/
├── KEY2-VoLTE-Enabler.apk            # 手机端一键检测与多卡 VoLTE 自动修复 App (v1.2, A15)
├── app/                              # APK 完整独立源码与免 Gradle 编译脚本
│   ├── build_apk.sh                  # macOS/Linux 一键编译打包脚本
│   ├── AndroidManifest.xml           # 含 Android 15 Magisk <queries> 声明
│   ├── src/.../MainActivity.java     # 黑金仪表盘 UI 与 su 执行调度
│   └── res/raw/volte_engine.sh       # 通用多卡 VoLTE 诊断与自愈引擎核心脚本
├── bin/
│   └── qcom-efsd                     # aarch64 Qualcomm DIAG 守护进程独立二进制
├── magisk/
│   ├── BlackBerry-Status-Icons-VoLTE.zip  # Magisk 刷入包 (4点+[VoLTE]图标 + A15 check_volte)
│   ├── bb-status-icons/              # 模块解包源码目录
│   ├── post-fs-data.d/fix_volte.sh   # 多卡安全版开机挂载/属性/SSR 守护脚本
│   └── service.d/key2_stability_guard.sh  # 开机后 SSR=related 与 imsrcsd 清理脚本
├── scripts/
│   ├── auto_enable_volte.sh          # 电脑端首次一键写入基带 EFS IMS_enable=0x01
│   ├── diag_efs_inspect.py           # EFS 与 IMS 状态诊断与备份脚本
│   ├── enable_volte_efs.py           # EFS 自动写入与 VoLTE 激活脚本
│   ├── verify_volte_status.sh        # 电脑端 VoLTE 状态验证脚本 (支持 Android 15 & 旧版)
│   └── check_volte_device.sh         # 手机端 check_volte 独立检查脚本 (Android 15)
├── references/
│   └── troubleshooting.md            # 多卡换卡、MBN、Android 15 与 Magisk 排查指南
├── README.md                         # 项目中英文完整文档
├── SKILL.md                          # Antigravity Agent Skill 规范配置
└── LICENSE                           # MIT 开源许可证
```

### ⚠️ 免责声明
本工具涉及对底层高通基带 EFS 分区与系统属性的读写。首次 EFS 操作前脚本会自动备份相关 NV 项，App 端替换 `openmkt` MBN 前也会自动保留 `.bak` 备份；请确保设备已解锁并具备有效 Root 权限后按说明操作。
