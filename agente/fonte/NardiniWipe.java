package com.hmdm.launcher.util;

import android.content.Context;

import com.hmdm.launcher.Const;
import com.hmdm.launcher.helper.SettingsHelper;

import org.json.JSONObject;

/**
 * Factory reset from the panel. Payload: {"confirm":"device number"}
 */
public class NardiniWipe {
    public static final String PUSH_WIPE = "nardiniWipe";

    // Time for the log to reach the server
    private static final long LOG_DELAY_MS = 5000;
    private static final long CHECK_DELAY_MS = 60000;

    public static void request(Context context, JSONObject payload) {
        final Context app = context.getApplicationContext();
        final String deviceId = SettingsHelper.getInstance(app).getDeviceId();
        String confirm = payload != null ? payload.optString("confirm", "") : "";
        if (deviceId == null || deviceId.isEmpty() || !deviceId.equals(confirm)) {
            RemoteLogger.log(app, Const.LOG_WARN, "Factory reset refused: the confirmation does not match this device");
            RemoteLogger.sendLogsToServer(app);
            return;
        }
        // Own thread: waiting must not block the other push messages
        new Thread(() -> wipe(app, deviceId), "nardini-wipe").start();
    }

    private static void wipe(Context context, String deviceId) {
        RemoteLogger.log(context, Const.LOG_WARN, "Factory reset requested from the panel, device " + deviceId);
        RemoteLogger.sendLogsToServer(context);
        try {
            Thread.sleep(LOG_DELAY_MS);
        } catch (InterruptedException e) {
            // The request is confirmed, go on
        }
        if (!Utils.factoryReset(context)) {
            RemoteLogger.log(context, Const.LOG_ERROR, "Factory reset failed: rejected by Android (is the agent the device owner?)");
            RemoteLogger.sendLogsToServer(context);
            return;
        }
        try {
            Thread.sleep(CHECK_DELAY_MS);
        } catch (InterruptedException e) {
            return;
        }
        RemoteLogger.log(context, Const.LOG_ERROR, "Factory reset failed: the device is still running "
                + CHECK_DELAY_MS / 1000 + " s after the request");
        RemoteLogger.sendLogsToServer(context);
    }
}
