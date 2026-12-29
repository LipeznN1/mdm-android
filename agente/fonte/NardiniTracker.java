package com.hmdm.launcher.util;

import android.Manifest;
import android.annotation.SuppressLint;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.database.sqlite.SQLiteDatabase;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.BatteryManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;

import androidx.core.content.ContextCompat;

import com.hmdm.launcher.Const;
import com.hmdm.launcher.db.DatabaseHelper;
import com.hmdm.launcher.db.InfoHistoryTable;
import com.hmdm.launcher.json.DetailedInfo;
import com.hmdm.launcher.pro.worker.DetailedInfoWorker;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * GPS tracking: buffers the positions in info_history. DetailedInfoWorker uploads them.
 */
public class NardiniTracker {
    public static final String PUSH_LOCATE = "nardiniLocate";

    private static final float MIN_DISTANCE_M = 25f;
    private static final long MAX_IDLE_MS = 5 * 60 * 1000L;
    // Network positions are ignored for a while after a GPS one, otherwise their jitter looks like movement
    private static final long GPS_PRIORITY_MS = 2 * 60 * 1000L;
    private static final long LOCATE_TIMEOUT_MS = 90 * 1000L;
    // Positions which could not be sent are kept for this long
    private static final long KEEP_MS = 7 * 24 * 3600 * 1000L;

    private static final String PREFS = "nardini_tracker";
    private static final String KEY_KNOWN = "known";
    private static final String KEY_SEND = "send";
    private static final String KEY_INTERVAL = "interval";
    private static final String KEY_LAST_UPLOAD = "lastUpload";

    private static final ExecutorService executor = Executors.newSingleThreadExecutor();

    // Accessed from the executor thread only
    private static Location lastStored;
    private static long lastStoredAt;
    private static long lastGpsAt;

    // --- Plugin settings ("send data" and interval) ---

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public static void saveSettings(Context context, boolean sendData, int intervalMins) {
        prefs(context).edit().putBoolean(KEY_KNOWN, true).putBoolean(KEY_SEND, sendData)
                .putInt(KEY_INTERVAL, Math.max(1, intervalMins)).apply();
    }

    /** Until the settings are read for the first time, positions are buffered but not sent */
    public static boolean settingsKnown(Context context) {
        return prefs(context).getBoolean(KEY_KNOWN, false);
    }

    public static boolean sendData(Context context) {
        return prefs(context).getBoolean(KEY_SEND, false);
    }

    public static int intervalMins(Context context) {
        return prefs(context).getInt(KEY_INTERVAL, 15);
    }

    public static void markUploaded(Context context) {
        prefs(context).edit().putLong(KEY_LAST_UPLOAD, System.currentTimeMillis()).apply();
    }

    // --- Recording ---

    public static void onLocation(Context context, Location location, String provider) {
        if (location == null) {
            return;
        }
        final Context app = context.getApplicationContext();
        executor.execute(() -> {
            try {
                long now = System.currentTimeMillis();
                if (LocationManager.GPS_PROVIDER.equals(provider)) {
                    lastGpsAt = now;
                } else if (now - lastGpsAt < GPS_PRIORITY_MS) {
                    return;
                }
                if (settingsKnown(app) && !sendData(app)) {
                    return;
                }
                // A negative difference means that the clock was set back
                long idle = now - lastStoredAt;
                if (lastStored != null && idle >= 0 && idle < MAX_IDLE_MS
                        && lastStored.distanceTo(location) < MIN_DISTANCE_M) {
                    return;
                }
                store(app, location, now);
                lastStored = location;
                lastStoredAt = now;

                // WorkManager does not repeat a job more often than each 15 minutes, so shorter intervals are served here
                long sinceUpload = now - prefs(app).getLong(KEY_LAST_UPLOAD, 0);
                if (sendData(app) && (sinceUpload < 0 || sinceUpload >= intervalMins(app) * 60000L)) {
                    DetailedInfoWorker.uploadNow(app, false);
                }
            } catch (Exception e) {
                RemoteLogger.log(app, Const.LOG_WARN, "Failed to store location: " + e.getMessage());
            }
        });
    }

    private static void store(Context context, Location location, long ts) {
        DetailedInfo.Gps gps = new DetailedInfo.Gps();
        gps.setState("active");
        gps.setProvider(location.getProvider());
        gps.setLat(location.getLatitude());
        gps.setLon(location.getLongitude());
        if (location.hasAltitude()) {
            gps.setAlt(location.getAltitude());
        }
        if (location.hasSpeed()) {
            // Android reports m/s
            gps.setSpeed(location.getSpeed() * 3.6);
        }
        if (location.hasBearing()) {
            gps.setCourse((double) location.getBearing());
        }

        DetailedInfo info = new DetailedInfo();
        info.setTs(ts);
        info.setGps(gps);
        info.setDevice(battery(context));

        SQLiteDatabase db = DatabaseHelper.instance(context).getWritableDatabase();
        InfoHistoryTable.insert(db, info);
        db.delete("info_history", "ts < ?", new String[]{Long.toString(System.currentTimeMillis() - KEEP_MS)});
    }

    private static DetailedInfo.Device battery(Context context) {
        DetailedInfo.Device device = new DetailedInfo.Device();
        device.setGps(true);
        Intent intent = context.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (intent != null) {
            int level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
            int scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1);
            if (level >= 0 && scale > 0) {
                device.setBatteryLevel(level * 100 / scale);
            }
            switch (intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0)) {
                case BatteryManager.BATTERY_PLUGGED_AC:
                    device.setBatteryCharging("ac");
                    break;
                case BatteryManager.BATTERY_PLUGGED_USB:
                    device.setBatteryCharging("usb");
                    break;
                case BatteryManager.BATTERY_PLUGGED_WIRELESS:
                    device.setBatteryCharging("wireless");
                    break;
            }
        }
        return device;
    }

    // --- "Locate now" ---

    private static boolean granted(Context context, String permission) {
        return ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED;
    }

    public static void locateNow(Context context) {
        final Context app = context.getApplicationContext();
        new Handler(Looper.getMainLooper()).post(() -> {
            try {
                doLocateNow(app);
            } catch (Exception e) {
                RemoteLogger.log(app, Const.LOG_WARN, "Locate request failed: " + e.getMessage());
            }
        });
    }

    @SuppressLint("MissingPermission")
    private static void doLocateNow(Context context) {
        boolean fine = granted(context, Manifest.permission.ACCESS_FINE_LOCATION);
        if (!fine && !granted(context, Manifest.permission.ACCESS_COARSE_LOCATION)) {
            RemoteLogger.log(context, Const.LOG_WARN, "Locate request failed: no location permission");
            return;
        }
        LocationManager lm = (LocationManager) context.getSystemService(Context.LOCATION_SERVICE);

        Location best = null;
        for (String provider : lm.getProviders(true)) {
            try {
                Location l = lm.getLastKnownLocation(provider);
                if (l != null && (best == null || l.getTime() > best.getTime())) {
                    best = l;
                }
            } catch (SecurityException e) {
                // The provider requires the fine location
            }
        }
        if (best != null) {
            // The last position keeps its own time: the panel must not show it as a fresh one
            storeAndUpload(context, best, best.getTime() > 0 ? best.getTime() : System.currentTimeMillis());
        }

        // The single position which arrives first is sent
        final Handler handler = new Handler(Looper.getMainLooper());
        final boolean[] done = {false};
        final LocationListener listener = new LocationListener() {
            @Override
            public void onLocationChanged(Location location) {
                if (done[0]) {
                    return;
                }
                done[0] = true;
                handler.removeCallbacksAndMessages(null);
                lm.removeUpdates(this);
                storeAndUpload(context, location, System.currentTimeMillis());
            }

            @Override
            public void onStatusChanged(String provider, int status, Bundle extras) {
            }

            @Override
            public void onProviderEnabled(String provider) {
            }

            @Override
            public void onProviderDisabled(String provider) {
            }
        };
        boolean requested = false;
        for (String provider : new String[]{LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER}) {
            try {
                if (lm.isProviderEnabled(provider)
                        && (fine || !LocationManager.GPS_PROVIDER.equals(provider))) {
                    lm.requestLocationUpdates(provider, 0, 0, listener, Looper.getMainLooper());
                    requested = true;
                }
            } catch (Exception e) {
                // The device has no such provider
            }
        }
        if (!requested) {
            RemoteLogger.log(context, Const.LOG_WARN, "Locate request: location is turned off on the device");
            return;
        }
        handler.postDelayed(() -> {
            if (!done[0]) {
                done[0] = true;
                lm.removeUpdates(listener);
                RemoteLogger.log(context, Const.LOG_WARN, "Locate request: no new position in "
                        + LOCATE_TIMEOUT_MS / 1000 + " s");
            }
        }, LOCATE_TIMEOUT_MS);
    }

    private static void storeAndUpload(Context context, Location location, long ts) {
        executor.execute(() -> {
            try {
                store(context, location, ts);
                DetailedInfoWorker.uploadNow(context, true);
            } catch (Exception e) {
                RemoteLogger.log(context, Const.LOG_WARN, "Failed to send location: " + e.getMessage());
            }
        });
    }
}
