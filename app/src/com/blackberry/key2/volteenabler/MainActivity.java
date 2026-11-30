package com.blackberry.key2.volteenabler;

import android.app.Activity;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.widget.Button;
import android.widget.TextView;
import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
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
        btnOpenMagisk.setOnClickListener(v -> {
            try {
                android.content.Intent i = getPackageManager().getLaunchIntentForPackage("com.topjohnwu.magisk");
                if (i == null) {
                    i = new android.content.Intent(android.content.Intent.ACTION_MAIN);
                    i.addCategory(android.content.Intent.CATEGORY_LAUNCHER);
                    i.setClassName("com.topjohnwu.magisk", "com.topjohnwu.magisk.ui.MainActivity");
                }
                i.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK);
                startActivity(i);
            } catch (Exception e) {
                android.widget.Toast.makeText(
                        MainActivity.this,
                        "无法拉起 Magisk (" + e.getMessage() + ")，请从桌面手动打开 Magisk",
                        android.widget.Toast.LENGTH_LONG
                ).show();
            }
        });

        runEngine("status");
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        executor.shutdownNow();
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
            tvLog.setText("正在执行全自动 VoLTE 检测与修复...");
        } else if ("restart_modem".equals(mode)) {
            tvLog.setText("正在软重启基带并等待重新注网...");
        } else {
            tvLog.setText("正在恢复状态栏徽标...");
        }

        executor.execute(() -> {
            final Map<String, String> kv = new HashMap<>();
            final StringBuilder logBuf = new StringBuilder();
            int exitCode = -1;
            boolean timedOut = false;
            final Process[] procHolder = new Process[1];
            try {
                final String script = readEngineScript();
                final Process proc = new ProcessBuilder("su", "-c", "sh -s " + mode)
                        .redirectErrorStream(true)
                        .start();
                procHolder[0] = proc;

                long waitSec = ("repair".equals(mode) || "restart_modem".equals(mode)) ? 30L : 7L;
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
                logBuf.append("[ERROR] 执行异常: ").append(e.getMessage()).append('\n');
            }

            final int code = exitCode;
            final boolean isTimeout = timedOut;
            mainHandler.post(() -> {
                updateUi(kv, logBuf.toString(), code, mode, isTimeout);
                setBusy(false);
            });
        });
    }

    private void updateUi(Map<String, String> kv, String logText, int exitCode, String mode, boolean timedOut) {
        if (!"1".equals(kv.get("ROOT"))) {
            btnOpenMagisk.setVisibility(android.view.View.VISIBLE);
            String simOp = getSysProp("gsm.sim.operator.alpha", "未识别").split(",")[0];
            String mccmnc = getSysProp("gsm.sim.operator.numeric", "--").split(",")[0];
            String netType = getSysProp("gsm.network.type", "Unknown").split(",")[0];
            String netOp = getSysProp("gsm.operator.alpha", "无").split(",")[0];

            tvBadge.setText(timedOut ? "Root 弹窗超时" : "需要 Root 授权");
            tvBadge.setBackgroundResource(R.drawable.bg_pill_warn);
            tvBadge.setTextColor(Color.parseColor("#E67E22"));
            tvSimSummary.setText("卡1: " + simOp + " (" + mccmnc + ")");
            tvNetDetail.setText("驻留网络: " + netOp + " · " + netType + "  |  尚未获得 su 授权 (code=" + exitCode + ")");

            if (timedOut) {
                tvLog.setText("[!] su 请求超时未返回授权结果。\n"
                        + "• 最常见原因：手机上 Magisk App 与内核后台 magiskd 版本不一致，导致超级用户弹窗被系统拦截。\n"
                        + "• 解决方法：点击上方「打开 Magisk 管理器」完成一次「安装 → 直接安装」对齐版本并重启；或在 Magisk 超级用户列表授予「KEY2 VoLTE 助手」权限后点「刷新状态」。");
            } else {
                tvLog.setText(logText.isEmpty()
                        ? "未获取到 Root 权限 (code=" + exitCode + ")，请点击上方按钮打开 Magisk 检查超级用户授权。"
                        : logText.trim());
            }
            return;
        }
        btnOpenMagisk.setVisibility(android.view.View.GONE);

        boolean imsReg = "true".equalsIgnoreCase(kv.get("IMS_REG"));
        boolean voice = "true".equalsIgnoreCase(kv.get("IMS_VOICE"));
        boolean sms = "true".equalsIgnoreCase(kv.get("IMS_SMS"));

        if (imsReg && voice) {
            tvBadge.setText("VoLTE 已注册 · 可用");
            tvBadge.setBackgroundResource(R.drawable.bg_pill_ok);
            tvBadge.setTextColor(Color.parseColor("#2ECC71"));
        } else if (imsReg) {
            tvBadge.setText("IMS 已连 · 语音待就绪");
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
        String netType = nonEmpty(kv.get("NET_TYPE"), "Unknown");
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

        if (logText.trim().isEmpty()) {
            tvLog.setText("[" + mode + "] 检测完成：当前卡槽 1 状态已刷新。\n如果换入全新 SIM 卡后显示“未注册”，点击上方金色「一键检测并自动修复 VoLTE」即可全自动打通。");
        } else {
            tvLog.setText(logText.trim());
        }
    }

    private String nonEmpty(String s, String def) {
        return (s == null || s.trim().isEmpty()) ? def : s.trim();
    }
}
