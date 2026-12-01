package com.blackberry.key2.volteenabler;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.widget.Button;
import android.widget.TextView;
import android.widget.Toast;
import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

public class MainActivity extends Activity {
    private static final String[] SU_CANDIDATES = {
            "/system/bin/su",
            "/system/xbin/su",
            "/sbin/su",
            "/debug_ramdisk/su",
            "/su/bin/su",
            "/data/adb/ap/bin/su",
            "/data/adb/ksu/bin/su"
    };

    private static final String[] ROOT_MANAGER_PKGS = {
            "com.topjohnwu.magisk",
            "me.weishu.kernelsu",
            "com.rifsxd.ksunext",
            "me.bmax.apatch"
    };

    private TextView tvBadge;
    private TextView tvSimSummary;
    private TextView tvNetDetail;
    private TextView rowIms;
    private TextView rowPdn;
    private TextView rowCc;
    private TextView rowApnMbn;
    private TextView rowBadge;
    private TextView tvLog;

    private Button btnRepair;
    private Button btnRefresh;
    private Button btnRestartModem;
    private Button btnRestoreBadge;
    private Button btnOpenMagisk;

    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private volatile boolean busy = false;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        tvBadge = findViewById(R.id.tv_volte_badge);
        tvSimSummary = findViewById(R.id.tv_sim_summary);
        tvNetDetail = findViewById(R.id.tv_network_detail);
        rowIms = findViewById(R.id.row_ims);
        rowPdn = findViewById(R.id.row_pdn);
        rowCc = findViewById(R.id.row_cc);
        rowApnMbn = findViewById(R.id.row_apn_mbn);
        rowBadge = findViewById(R.id.row_badge);
        tvLog = findViewById(R.id.tv_log);

        btnRepair = findViewById(R.id.btn_repair);
        btnRefresh = findViewById(R.id.btn_refresh);
        btnRestartModem = findViewById(R.id.btn_restart_modem);
        btnRestoreBadge = findViewById(R.id.btn_restore_badge);
        btnOpenMagisk = findViewById(R.id.btn_open_magisk);

        btnRepair.setOnClickListener(v -> runEngine("repair"));
        btnRefresh.setOnClickListener(v -> runEngine("status"));
        btnRestartModem.setOnClickListener(v -> runEngine("restart_modem"));
        btnRestoreBadge.setOnClickListener(v -> runEngine("restore_badge"));
        btnOpenMagisk.setOnClickListener(v -> openRootManager());

        runEngine("status");
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        executor.shutdownNow();
    }

    private void openRootManager() {
        try {
            Intent launch = null;
            for (String pkg : ROOT_MANAGER_PKGS) {
                launch = getPackageManager().getLaunchIntentForPackage(pkg);
                if (launch != null) break;
            }
            if (launch == null) {
                launch = new Intent(Intent.ACTION_MAIN);
                launch.addCategory(Intent.CATEGORY_LAUNCHER);
                launch.setClassName("com.topjohnwu.magisk", "com.topjohnwu.magisk.ui.MainActivity");
            }
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(launch);
        } catch (Exception e) {
            Toast.makeText(
                    MainActivity.this,
                    "未检测到已安装的 Magisk / KernelSU / APatch，请先刷入 Root 或从桌面手动打开管理器",
                    Toast.LENGTH_LONG
            ).show();
        }
    }

    private String resolveSuBinary() {
        for (String path : SU_CANDIDATES) {
            File f = new File(path);
            if (f.exists() && f.canExecute()) {
                return path;
            }
        }
        return "su";
    }

    private void setBusy(boolean isBusy) {
        busy = isBusy;
        btnRepair.setEnabled(!isBusy);
        btnRefresh.setEnabled(!isBusy);
        btnRestartModem.setEnabled(!isBusy);
        btnRestoreBadge.setEnabled(!isBusy);
        btnRepair.setAlpha(isBusy ? 0.55f : 1.0f);
    }

    private String getSysProp(String key, String def) {
        try {
            Class<?> sp = Class.forName("android.os.SystemProperties");
            String v = (String) sp.getMethod("get", String.class, String.class).invoke(null, key, def);
            return (v == null || v.isEmpty()) ? def : v;
        } catch (Exception e) {
            return def;
        }
    }

    private String readEngineScript() throws Exception {
        try (InputStream in = getResources().openRawResource(R.raw.volte_engine);
             ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) != -1) {
                out.write(buf, 0, n);
            }
            return out.toString(StandardCharsets.UTF_8.name());
        }
    }

    private void runEngine(final String mode) {
        if (busy) return;
        setBusy(true);
        if ("status".equals(mode)) {
            tvLog.setText("正在读取系统 VoLTE 与基带状态...");
        } else if ("repair".equals(mode)) {
            tvLog.setText("正在执行全自动 VoLTE 检测与修复（可能需要 10~20 秒）...");
        } else if ("restart_modem".equals(mode)) {
            tvLog.setText("正在软重启基带并轮询等待切回 4G LTE...");
        } else {
            tvLog.setText("正在恢复状态栏徽标...");
        }

        executor.execute(() -> {
            final Map<String, String> kv = new HashMap<>();
            final StringBuilder logBuf = new StringBuilder();
            int exitCode = -1;
            boolean timedOut = false;
            boolean suMissing = false;
            try {
                final String script = readEngineScript();
                final String suBin = resolveSuBinary();
                final Process proc = new ProcessBuilder(suBin, "-c", "sh -s " + mode)
                        .redirectErrorStream(true)
                        .start();

                long waitSec = ("repair".equals(mode) || "restart_modem".equals(mode)) ? 45L : 8L;
                Thread ioThread = new Thread(() -> {
                    try {
                        try (OutputStream os = proc.getOutputStream()) {
                            os.write(script.getBytes(StandardCharsets.UTF_8));
                            os.flush();
                        }
                        try (BufferedReader br = new BufferedReader(
                                new InputStreamReader(proc.getInputStream(), StandardCharsets.UTF_8))) {
                            String line;
                            while ((line = br.readLine()) != null) {
                                if (line.startsWith("KV:")) {
                                    int eq = line.indexOf('=');
                                    if (eq > 3) {
                                        kv.put(line.substring(3, eq), line.substring(eq + 1));
                                    }
                                } else if (!line.trim().isEmpty()) {
                                    logBuf.append(line).append('\n');
                                }
                            }
                        }
                    } catch (Exception ignored) {
                    }
                });
                ioThread.start();

                boolean finished = proc.waitFor(waitSec, TimeUnit.SECONDS);
                if (!finished) {
                    timedOut = true;
                    proc.destroyForcibly();
                } else {
                    exitCode = proc.exitValue();
                }
                ioThread.join(500);
            } catch (Exception e) {
                String msg = e.getMessage() == null ? "" : e.getMessage();
                if (msg.contains("error=2") || msg.contains("No such file or directory")) {
                    suMissing = true;
                }
                logBuf.append("[ERROR] 执行异常: ").append(msg).append('\n');
            }

            final int code = exitCode;
            final boolean isTimeout = timedOut;
            final boolean isSuMissing = suMissing;
            mainHandler.post(() -> {
                updateUi(kv, logBuf.toString(), code, mode, isTimeout, isSuMissing);
                setBusy(false);
            });
        });
    }

    private void updateUi(Map<String, String> kv, String logText, int exitCode, String mode,
                          boolean timedOut, boolean suMissing) {
        if (!"1".equals(kv.get("ROOT"))) {
            btnOpenMagisk.setVisibility(android.view.View.VISIBLE);
            String simOp = getSysProp("gsm.sim.operator.alpha", "未识别").split(",")[0];
            String mccmnc = getSysProp("gsm.sim.operator.numeric", "--").split(",")[0];
            String netType = getSysProp("gsm.network.type", "Unknown").split(",")[0];
            String netOp = getSysProp("gsm.operator.alpha", "无").split(",")[0];

            tvBadge.setBackgroundResource(R.drawable.bg_pill_warn);
            tvBadge.setTextColor(Color.parseColor("#E67E22"));
            tvSimSummary.setText("卡1: " + simOp + " (" + mccmnc + ")");

            if (suMissing) {
                tvBadge.setText("未检测到 Root");
                tvNetDetail.setText("驻留网络: " + netOp + " · " + netType + "  |  未找到 su (未 Root 或被隐藏)");
                tvLog.setText("[!] 系统中找不到 su 可执行文件 (error=2)。常见原因：\n"
                        + "1. 手机尚未真正刷入 Root（或只装了 Magisk App 未修补刷入 boot.img / OTA 后 Root 失效，打开 Magisk 看顶部「当前」是否为 N/A）。\n"
                        + "2. 若使用 KernelSU / APatch：它们默认对未授权 App 隐藏 su，请打开管理器 → 超级用户 → 手动开启「KEY2 VoLTE 助手」授权并关闭隐藏模块。\n"
                        + "3. 若使用 Magisk：请勿在「排除列表 (DenyList)」中勾选本 App；Kitsune Mask 若开启 SuList 白名单，需把本 App 加入白名单。");
            } else if (timedOut) {
                tvBadge.setText("Root 弹窗超时");
                tvNetDetail.setText("驻留网络: " + netOp + " · " + netType + "  |  尚未获得 su 授权 (code=" + exitCode + ")");
                tvLog.setText("[!] su 请求超时未返回授权结果。\n"
                        + "• 最常见原因：手机上 Magisk App 与内核后台 magiskd 版本不一致，导致超级用户弹窗被系统拦截。\n"
                        + "• 解决方法：点击上方按钮打开 Magisk 完成一次「安装 → 直接安装」对齐版本并重启；或在超级用户列表授予「KEY2 VoLTE 助手」权限后点「刷新状态」。");
            } else {
                tvBadge.setText("需要 Root 授权");
                tvNetDetail.setText("驻留网络: " + netOp + " · " + netType + "  |  尚未获得 su 授权 (code=" + exitCode + ")");
                tvLog.setText(logText.isEmpty()
                        ? "未获取到 Root 权限 (code=" + exitCode + ")，请点击上方按钮打开 Root 管理器检查超级用户授权。"
                        : logText.trim() + "\n\n• 请点击上方按钮打开 Root 管理器 → 超级用户，开启「KEY2 VoLTE 助手」权限后点「刷新状态」。");
            }
            return;
        }
        btnOpenMagisk.setVisibility(android.view.View.GONE);

        boolean imsReg = "true".equalsIgnoreCase(kv.get("IMS_REG"));
        boolean voice = "true".equalsIgnoreCase(kv.get("IMS_VOICE"));
        boolean sms = "true".equalsIgnoreCase(kv.get("IMS_SMS"));
        boolean isLte = "1".equals(kv.get("IS_LTE"));
        boolean needsReboot = "1".equals(kv.get("NEEDS_REBOOT"));
        String netType = nonEmpty(kv.get("NET_TYPE"), "Unknown");

        if (imsReg && voice) {
            tvBadge.setText("VoLTE 已注册 · 可用");
            tvBadge.setBackgroundResource(R.drawable.bg_pill_ok);
            tvBadge.setTextColor(Color.parseColor("#2ECC71"));
        } else if (imsReg) {
            tvBadge.setText("IMS 已连 · 语音待就绪");
            tvBadge.setBackgroundResource(R.drawable.bg_pill_warn);
            tvBadge.setTextColor(Color.parseColor("#F5B041"));
        } else if (!isLte) {
            tvBadge.setText("未驻留 4G (" + netType + ")");
            tvBadge.setBackgroundResource(R.drawable.bg_pill_warn);
            tvBadge.setTextColor(Color.parseColor("#E67E22"));
        } else if (needsReboot) {
            tvBadge.setText("请重启加载新 MBN");
            tvBadge.setBackgroundResource(R.drawable.bg_pill_warn);
            tvBadge.setTextColor(Color.parseColor("#F5B041"));
        } else {
            tvBadge.setText("VoLTE 未注册");
            tvBadge.setBackgroundResource(R.drawable.bg_pill_warn);
            tvBadge.setTextColor(Color.parseColor("#E74C3C"));
        }

        String simOp = nonEmpty(kv.get("SIM_OP"), "未识别SIM");
        String mccmnc = nonEmpty(kv.get("MCCMNC"), "--");
        String slot0State = nonEmpty(kv.get("SLOT0_STATE"), "ABSENT");
        tvSimSummary.setText("卡1: " + simOp + " (" + mccmnc + ") [" + slot0State + "]");

        String netOp = nonEmpty(kv.get("NET_OP"), "无服务");
        String roamStr = "true".equalsIgnoreCase(kv.get("ROAMING")) ? "漫游" : "本地";
        String iccid = nonEmpty(kv.get("ICCID"), "N/A");
        String iccidTail = iccid.length() > 6 ? "…" + iccid.substring(iccid.length() - 6) : iccid;
        tvNetDetail.setText("驻留网络: " + netOp + " · " + netType + " (" + roamStr + ")  |  ICCID " + iccidTail + "  |  subId=" + nonEmpty(kv.get("SUB_ID"), "-1"));

        rowIms.setText("• IMS 语音能力: "
                + (imsReg ? "✅ 已注册" : "❌ 未注册")
                + "  [语音:" + (voice ? "支持" : "无") + " · 短信:" + (sms ? "支持" : "无") + "]");

        String pdn = nonEmpty(kv.get("IMS_PDN"), "none");
        boolean vopsOk = "2".equals(kv.get("VOPS"));
        rowPdn.setText("• IMS 专网与 VoPS: "
                + ("none".equals(pdn) ? "⚠️ 未见独立IMS通道" : "✅ " + pdn)
                + "  |  VoPS: " + (vopsOk ? "已支持" : "未知/不支持"));

        String ccVolte = nonEmpty(kv.get("CC_VOLTE"), "null");
        String ccPkg = nonEmpty(kv.get("CC_IMS_PKG"), "null");
        String ccE4g = nonEmpty(kv.get("CC_4G_DEF"), "null");
        boolean ccOk = "true".equals(ccVolte) && "org.codeaurora.ims".equals(ccPkg);
        rowCc.setText("• CarrierConfig 策略: "
                + (ccOk ? "✅ 正常" : "⚠️ 需修复")
                + "  [VoLTE=" + ccVolte + ", 4G默认=" + ccE4g + ", " + ccPkg + "]");

        String apnOk = "ok".equals(kv.get("IMS_APN")) ? "✅ ims APN 已启用" : "❌ 缺 ims APN";
        String mbnSt = nonEmpty(kv.get("MBN_STATUS"), "GENERIC");
        rowApnMbn.setText("• APN 与基带 MBN: " + apnOk + "  |  MBN=" + mbnSt);

        boolean victorOk = "1".equals(kv.get("VICTOR_BADGE"));
        boolean ssrOk = "1".equals(kv.get("SSR_OK"));
        rowBadge.setText("• 状态栏 4点+[VoLTE]: " + (victorOk ? "✅ 已开启" : "⚠️ 未开启")
                + "  |  防重启保护: " + (ssrOk ? "✅ related" : "⚠️ 未设"));

        StringBuilder displayLog = new StringBuilder();
        if (logText.trim().isEmpty()) {
            displayLog.append("[").append(mode).append("] 检测完成：当前卡槽 1 状态已刷新。");
            if (imsReg && voice) {
                displayLog.append("\n当前 VoLTE 已就绪。若日后换入新 SIM 卡未自动注册，点击上方金色「一键检测并自动修复 VoLTE」即可。");
            }
        } else {
            displayLog.append(logText.trim());
        }

        if (!imsReg) {
            if (!isLte) {
                displayLog.append("\n\n[诊断提示] 当前驻留在 ").append(netType)
                        .append("（非 4G LTE），VoLTE 仅能在 4G LTE 网络下注册：\n")
                        .append("• 若刚更换不同运营商 SIM 卡（如移动换联通/电信），请先【重启手机一次】让高通基带重新刷入新 MBN。\n")
                        .append("• 检查 SIM 卡「首选网络类型」是否含 LTE 及默认上网 APN，可开关飞行模式 10 秒或拨 *#*#4636#*#* 切换 LTE only 测试。");
            } else {
                displayLog.append("\n\n[诊断提示] 当前已驻留 4G LTE，但 IMS 尚未注册：\n");
                if (needsReboot) {
                    displayLog.append("• 已更新/清理基带 MBN 与 iccid_0 缓存，请先【重启手机一次】，开机后等 15~20 秒再点「刷新状态」。\n");
                }
                displayLog.append("• 若为首次刷机的新设备，请确认已用电脑运行过一次 scripts/auto_enable_volte.sh 打开基带底层 EFS 开关 (IMS_enable=0x01)。");
            }
        }
        tvLog.setText(displayLog.toString());
    }

    private String nonEmpty(String s, String def) {
        return (s == null || s.trim().isEmpty()) ? def : s.trim();
    }
}
