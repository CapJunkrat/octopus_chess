package com.johnz.octochain.taptapgate;

import android.app.Activity;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.util.Log;

import androidx.annotation.NonNull;

import com.taptap.sdk.compliance.TapTapCompliance;
import com.taptap.sdk.compliance.TapTapComplianceCallback;
import com.taptap.sdk.compliance.option.TapTapComplianceOptions;
import com.taptap.sdk.core.TapTapRegion;
import com.taptap.sdk.core.TapTapSdk;
import com.taptap.sdk.core.TapTapSdkOptions;
import com.taptap.sdk.kit.internal.callback.TapTapCallback;
import com.taptap.sdk.kit.internal.exception.TapTapException;
import com.taptap.sdk.login.TapTapAccount;
import com.taptap.sdk.login.TapTapLogin;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Thin bridge from GDScript to TapTap's official TapSDK: TapTap login and the
 * 实名认证 / 防沉迷 (compliance) check. It makes no decisions; scripts/game/store_gate.gd
 * decides what happens on each result.
 *
 * The Client ID and Client Token come from <meta-data> entries that the export plugin
 * (godot/addons/taptap_gate/taptap_gate_export.gd) writes into the TapTap APK's manifest.
 * Call init_sdk() only after the player has agreed to the privacy policy (TapTap's
 * compliance guide: initialise the SDK after consent).
 */
public class TapTapGatePlugin extends GodotPlugin {
    private static final String TAG = "TapTapGate";
    private static final String META_CLIENT_ID = "com.johnz.octochain.taptapgate.CLIENT_ID";
    private static final String META_CLIENT_TOKEN = "com.johnz.octochain.taptapgate.CLIENT_TOKEN";

    /** Values that look like tokens or keys; debug_log() masks them before the player copies it. */
    private static final Pattern SECRET = Pattern.compile(
            "(?i)(token|mac_key|kid|secret|access_token|authorization|cookie)([\"'\\s:=]+)([A-Za-z0-9._\\-/+=]{6,})");

    private boolean initialised = false;

    private final TapTapComplianceCallback complianceCallback = new TapTapComplianceCallback() {
        @Override
        public void onComplianceResult(int code, Map<String, ?> extra) {
            Log.i(TAG, "compliance result " + code + " " + extra);
            emit("compliance_result", code);
        }
    };

    public TapTapGatePlugin(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "TapTapGate";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> signals = new HashSet<>();
        signals.add(new SignalInfo("login_succeeded", String.class));
        signals.add(new SignalInfo("login_failed", String.class));
        signals.add(new SignalInfo("login_cancelled"));
        signals.add(new SignalInfo("compliance_result", Integer.class));
        signals.add(new SignalInfo("consent_answered", Boolean.class));
        return signals;
    }

    /** True when the APK carries a Client ID and Client Token. */
    @UsedByGodot
    public boolean is_configured() {
        return !meta(META_CLIENT_ID).isEmpty() && !meta(META_CLIENT_TOKEN).isEmpty();
    }

    /**
     * Shows the privacy consent as a native dialog (ConsentDialog) and answers with
     * consent_answered(agreed). Returns false when there is no activity, so the caller can fall
     * back to its own consent buttons.
     */
    @UsedByGodot
    public boolean show_consent_dialog(String title, String message, String linkText, String policyUrl,
                                       String agreeText, String declineText) {
        final Activity activity = getActivity();
        if (activity == null) {
            return false;
        }
        activity.runOnUiThread(() -> {
            ConsentDialog.show(activity, title, message, linkText, policyUrl, agreeText, declineText,
                    agreed -> {
                        Log.i(TAG, "privacy consent: " + (agreed ? "agreed" : "declined"));
                        emit("consent_answered", agreed);
                    });
            Log.i(TAG, "privacy consent dialog shown");
        });
        return true;
    }

    /** Initialises TapSDK with login and compliance. Safe to call more than once. */
    @UsedByGodot
    public void init_sdk() {
        if (initialised) {
            return;
        }
        Activity activity = getActivity();
        if (activity == null) {
            return;
        }
        TapTapSdkOptions sdkOptions = new TapTapSdkOptions(meta(META_CLIENT_ID), meta(META_CLIENT_TOKEN), TapTapRegion.CN);
        sdkOptions.setEnableLog(true);  // TapSDK's own log lines, for debug_log()
        // no switch-account button; no age range (silent, the game does not use it)
        TapTapComplianceOptions complianceOptions = new TapTapComplianceOptions(false, false);
        // OaidOffOptions: TapSDK must not read OAID (TapTap 合规检测 flagged it)
        TapTapSdk.init(activity.getApplicationContext(), sdkOptions, complianceOptions, new OaidOffOptions());
        TapTapCompliance.registerComplianceCallback(complianceCallback);
        initialised = true;
        Log.i(TAG, "TapSDK initialised");
    }

    /** openId of the TapTap account already logged in on this device, or "". */
    @UsedByGodot
    public String cached_open_id() {
        if (!initialised) {
            return "";
        }
        TapTapAccount account = TapTapLogin.getCurrentTapAccount();
        return account == null || account.getOpenId() == null ? "" : account.getOpenId();
    }

    /** Opens TapTap login; answers with login_succeeded / login_failed / login_cancelled. */
    @UsedByGodot
    public void login() {
        final Activity activity = getActivity();
        if (activity == null || !initialised) {
            emit("login_failed", "not initialised");
            return;
        }
        activity.runOnUiThread(() -> TapTapLogin.loginWithScopes(activity, new String[]{"public_profile"},
                new TapTapCallback<TapTapAccount>() {
                    @Override
                    public void onSuccess(TapTapAccount account) {
                        Log.i(TAG, "login ok");
                        emit("login_succeeded", account.getOpenId());
                    }

                    @Override
                    public void onCancel() {
                        Log.i(TAG, "login cancelled");
                        emit("login_cancelled");
                    }

                    @Override
                    public void onFail(@NonNull TapTapException e) {
                        Log.w(TAG, "login failed", e);
                        emit("login_failed", String.valueOf(e.getMessage()));
                    }
                }));
    }

    /** Starts 实名认证 / 防沉迷 for this player; answers with compliance_result(code). */
    @UsedByGodot
    public void start_compliance(String userIdentifier) {
        final Activity activity = getActivity();
        if (activity == null || !initialised) {
            emit("compliance_result", 1200);
            return;
        }
        Log.i(TAG, "compliance startup");
        activity.runOnUiThread(() -> {
            try {
                // registerComplianceCallback() silently does nothing while TapSDK does not yet
                // count as initialised (as right after init()), so register again here; TapSDK
                // ignores a callback that is already registered.
                TapTapCompliance.registerComplianceCallback(complianceCallback);
                TapTapCompliance.startup(activity, userIdentifier);
            } catch (Throwable t) {
                Log.e(TAG, "compliance startup failed", t);
                emit("compliance_result", 1200);
            }
        });
    }

    /**
     * The last maxLines lines of this app's own logcat (TapSDK and this plugin included), with
     * the Client ID / Token and anything that looks like a token masked. For the hidden debug
     * panel on the gate screen, so a tester can copy it without a computer.
     */
    @UsedByGodot
    public String debug_log(int maxLines) {
        StringBuilder out = new StringBuilder();
        try {
            // filter by pid first, then keep the last maxLines (logcat's -t counts before --pid)
            Process p = new ProcessBuilder("logcat", "-d", "-v", "time",
                    "--pid=" + android.os.Process.myPid()).redirectErrorStream(true).start();
            java.util.ArrayDeque<String> last = new java.util.ArrayDeque<>();
            try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line;
                while ((line = r.readLine()) != null) {
                    if (line.contains("hiddenapi:")) {
                        continue;  // TapSDK's okhttp probing; noise
                    }
                    last.addLast(line);
                    if (last.size() > maxLines) {
                        last.removeFirst();
                    }
                }
            }
            p.waitFor();
            for (String line : last) {
                out.append(line).append('\n');
            }
        } catch (Exception e) {
            out.append("logcat failed: ").append(e).append('\n');
        }
        String text = out.toString();
        for (String key : new String[]{META_CLIENT_ID, META_CLIENT_TOKEN}) {
            String value = meta(key);
            if (!value.isEmpty()) {
                text = text.replace(value, "<" + key.substring(key.lastIndexOf('.') + 1) + ">");
            }
        }
        Matcher m = SECRET.matcher(text);
        return m.replaceAll("$1$2***");
    }

    /** Clears the compliance state and the TapTap login on this device. */
    @UsedByGodot
    public void logout() {
        if (!initialised) {
            return;
        }
        TapTapCompliance.exit();
        TapTapLogin.logout();
    }

    /** Seconds of play left today, as reported by the compliance service. */
    @UsedByGodot
    public int remaining_seconds() {
        return initialised ? TapTapCompliance.getRemainingTime() : 0;
    }

    private void emit(String signal, Object... args) {
        runOnRenderThread(() -> emitSignal(signal, args));
    }

    private String meta(String key) {
        Activity activity = getActivity();
        if (activity == null) {
            return "";
        }
        try {
            ApplicationInfo info = activity.getPackageManager()
                    .getApplicationInfo(activity.getPackageName(), PackageManager.GET_META_DATA);
            Bundle data = info.metaData;
            String value = data == null ? null : data.getString(key);
            return value == null ? "" : value;
        } catch (PackageManager.NameNotFoundException e) {
            return "";
        }
    }
}
