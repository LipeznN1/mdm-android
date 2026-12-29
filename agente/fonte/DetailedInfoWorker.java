package com.hmdm.launcher.pro.worker;

import android.content.Context;
import android.database.sqlite.SQLiteDatabase;

import androidx.annotation.NonNull;
import androidx.work.Data;
import androidx.work.ExistingPeriodicWorkPolicy;
import androidx.work.ExistingWorkPolicy;
import androidx.work.OneTimeWorkRequest;
import androidx.work.PeriodicWorkRequest;
import androidx.work.WorkManager;
import androidx.work.Worker;
import androidx.work.WorkerParameters;

import com.hmdm.launcher.Const;
import com.hmdm.launcher.db.DatabaseHelper;
import com.hmdm.launcher.db.InfoHistoryTable;
import com.hmdm.launcher.helper.SettingsHelper;
import com.hmdm.launcher.json.DetailedInfo;
import com.hmdm.launcher.json.DetailedInfoConfig;
import com.hmdm.launcher.json.DetailedInfoConfigResponse;
import com.hmdm.launcher.server.ServerService;
import com.hmdm.launcher.server.ServerServiceKeeper;
import com.hmdm.launcher.util.NardiniTracker;
import com.hmdm.launcher.util.RemoteLogger;

import org.json.JSONObject;

import java.util.List;
import java.util.concurrent.TimeUnit;

import okhttp3.ResponseBody;
import retrofit2.Response;

/**
 * Sends the buffered positions to the "deviceinfo" plugin.
 * No network constraint here: WorkManager treats a LAN without Internet access as "not connected".
 */
public class DetailedInfoWorker extends Worker {
    private static final int MIN_PERIOD_MINS = 15;
    private static final int BATCH = 100;
    private static final String STATUS_OK = "OK";

    private static final String WORK_PERIODIC = "com.hmdm.launcher.WORK_TAG_DETAILEDINFO";
    private static final String WORK_CONFIG = "com.hmdm.launcher.WORK_TAG_DETAILEDINFO_CONFIG";
    private static final String WORK_UPLOAD = "com.hmdm.launcher.WORK_TAG_DETAILEDINFO_UPLOAD";

    private static final String KEY_MODE = "mode";
    private static final String MODE_CONFIG = "config";
    private static final String MODE_UPLOAD = "upload";
    private static final String MODE_FORCE = "force";

    private static final Object uploadLock = new Object();

    private final Context context;

    public DetailedInfoWorker(@NonNull Context context, @NonNull WorkerParameters params) {
        super(context, params);
        this.context = context.getApplicationContext();
    }

    public static void schedule(Context context) {
        int period = Math.max(MIN_PERIOD_MINS, NardiniTracker.intervalMins(context));
        PeriodicWorkRequest request =
                new PeriodicWorkRequest.Builder(DetailedInfoWorker.class, period, TimeUnit.MINUTES)
                        .addTag(Const.WORK_TAG_COMMON)
                        .build();
        WorkManager.getInstance(context.getApplicationContext())
                .enqueueUniquePeriodicWork(WORK_PERIODIC, ExistingPeriodicWorkPolicy.REPLACE, request);
    }

    /** Called at each configuration update: re-read the plugin settings */
    public static void requestConfigUpdate(Context context) {
        enqueue(context, WORK_CONFIG, MODE_CONFIG);
    }

    /** @param force send even if "send data" is off (the administrator asked for the position explicitly) */
    public static void uploadNow(Context context, boolean force) {
        enqueue(context, force ? WORK_UPLOAD + "_FORCE" : WORK_UPLOAD, force ? MODE_FORCE : MODE_UPLOAD);
    }

    private static void enqueue(Context context, String name, String mode) {
        OneTimeWorkRequest request = new OneTimeWorkRequest.Builder(DetailedInfoWorker.class)
                .addTag(Const.WORK_TAG_COMMON)
                .setInputData(new Data.Builder().putString(KEY_MODE, mode).build())
                .build();
        // APPEND: a request made while the previous one is running must not be lost
        WorkManager.getInstance(context.getApplicationContext())
                .enqueueUniqueWork(name, ExistingWorkPolicy.APPEND_OR_REPLACE, request);
    }

    @NonNull
    @Override
    public Result doWork() {
        SettingsHelper settings = SettingsHelper.getInstance(context);
        String number = settings.getDeviceId();
        if (settings.getConfig() == null || number == null || number.isEmpty()) {
            // Not enrolled yet. Success, otherwise the failure would be propagated to the appended requests
            return Result.success();
        }
        String mode = getInputData().getString(KEY_MODE);
        try {
            if (MODE_CONFIG.equals(mode)) {
                loadSettings(settings);
                return Result.success();
            }
            if (!NardiniTracker.settingsKnown(context)) {
                loadSettings(settings);
            }
            if (MODE_FORCE.equals(mode) || NardiniTracker.sendData(context)) {
                upload(settings);
            }
        } catch (Exception e) {
            RemoteLogger.log(context, Const.LOG_WARN, "Failed to send device location data: " + e.getMessage());
        }
        return Result.success();
    }

    private void loadSettings(SettingsHelper settings) {
        DetailedInfoConfig data = requestSettings(
                ServerServiceKeeper.getServerServiceInstance(context), settings);
        if (data == null) {
            data = requestSettings(ServerServiceKeeper.getSecondaryServerServiceInstance(context), settings);
        }
        if (data == null) {
            return;
        }
        int oldInterval = NardiniTracker.intervalMins(context);
        boolean send = data.getSendData() != null && data.getSendData();
        int interval = data.getIntervalMins() != null ? data.getIntervalMins() : MIN_PERIOD_MINS;
        NardiniTracker.saveSettings(context, send, interval);
        if (!send) {
            // Nothing must be kept on the device if sending is turned off
            synchronized (uploadLock) {
                DatabaseHelper.instance(context).getWritableDatabase().delete("info_history", null, null);
            }
        }
        if (oldInterval != NardiniTracker.intervalMins(context)) {
            schedule(context);
        }
    }

    private DetailedInfoConfig requestSettings(ServerService service, SettingsHelper settings) {
        try {
            Response<DetailedInfoConfigResponse> response =
                    service.getDetailedInfoConfig(settings.getServerProject(), settings.getDeviceId()).execute();
            if (response.isSuccessful() && response.body() != null
                    && STATUS_OK.equals(response.body().getStatus())) {
                return response.body().getData();
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return null;
    }

    private void upload(SettingsHelper settings) {
        synchronized (uploadLock) {
            SQLiteDatabase db = DatabaseHelper.instance(context).getWritableDatabase();
            while (!isStopped()) {
                List<DetailedInfo> items = InfoHistoryTable.select(db, BATCH);
                if (items.isEmpty()) {
                    NardiniTracker.markUploaded(context);
                    return;
                }
                for (DetailedInfo item : items) {
                    trim(item);
                }
                if (!send(ServerServiceKeeper.getServerServiceInstance(context), settings, items)
                        && !send(ServerServiceKeeper.getSecondaryServerServiceInstance(context), settings, items)) {
                    // Keep the data, the next run will try again
                    return;
                }
                InfoHistoryTable.delete(db, items);
            }
        }
    }

    // The database returns zeros for the values we never collect. Do not send them as if they were measured
    private static void trim(DetailedInfo item) {
        item.setWifi(null);
        item.setMobile(null);
        item.setMobile2(null);
        if (item.getDevice() != null) {
            DetailedInfo.Device device = new DetailedInfo.Device();
            device.setBatteryLevel(item.getDevice().getBatteryLevel());
            device.setBatteryCharging(item.getDevice().getBatteryCharging());
            device.setGps(item.getDevice().getGps());
            item.setDevice(device);
        }
    }

    private boolean send(ServerService service, SettingsHelper settings, List<DetailedInfo> items) {
        try {
            Response<ResponseBody> response =
                    service.sendDetailedInfo(settings.getServerProject(), settings.getDeviceId(), items).execute();
            if (!response.isSuccessful() || response.body() == null) {
                return false;
            }
            // The server replies 200 to the errors as well: check the status before deleting the data
            return STATUS_OK.equals(new JSONObject(response.body().string()).optString("status"));
        } catch (Exception e) {
            e.printStackTrace();
            return false;
        }
    }
}
