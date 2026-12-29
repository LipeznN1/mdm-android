package com.hmdm.launcher.util;

import android.app.Activity;
import android.app.ActivityManager;
import android.app.admin.DevicePolicyManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ResolveInfo;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import com.hmdm.launcher.Const;
import com.hmdm.launcher.helper.SettingsHelper;
import com.hmdm.launcher.json.Application;
import com.hmdm.launcher.json.ServerConfig;

import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.Set;

/**
 * Status bar lock and kiosk (lock task) of the launcher itself, by the official device owner API.
 */
public class NardiniLocks {
    private static final long SETTINGS_TIMEOUT_MS = 2 * 60 * 1000L;

    // True while the administrator area is open
    private static volatile boolean released = false;
    private static volatile boolean settingsAllowed = false;

    private static final Handler handler = new Handler(Looper.getMainLooper());

    private static DevicePolicyManager dpm(Context context) {
        return (DevicePolicyManager) context.getSystemService(Context.DEVICE_POLICY_SERVICE);
    }

    private static boolean kioskWanted(Context context, ServerConfig config) {
        if (config == null || !config.isKioskMode()) {
            return false;
        }
        // A separate kiosk app is not handled here
        String kioskApp = config.getMainApp();
        return kioskApp == null || kioskApp.trim().isEmpty() || kioskApp.trim().equals(context.getPackageName());
    }

    private static boolean isLocked(Context context) {
        ActivityManager am = (ActivityManager) context.getSystemService(Context.ACTIVITY_SERVICE);
        return am.getLockTaskModeState() == ActivityManager.LOCK_TASK_MODE_LOCKED;
    }

    /**
     * The home screen is back: the admin area is closed, so everything is locked again.
     * @param canLock false while the initial setup is running: its steps open the system settings
     */
    public static void onHomeResumed(Activity activity, ServerConfig config, boolean canLock) {
        released = false;
        settingsAllowed = false;
        handler.removeCallbacksAndMessages(null);
        apply(activity, config, canLock);
    }

    /** Configuration updated: a device released by the administrator is not locked back */
    public static void onConfigUpdated(Activity activity, ServerConfig config, boolean canLock) {
        if (!released) {
            apply(activity, config, canLock);
        }
    }

    private static void apply(Activity activity, ServerConfig config, boolean canLock) {
        if (config == null || !Utils.isDeviceOwner(activity)) {
            return;
        }
        try {
            setStatusBar(activity, config);
            if (!kioskWanted(activity, config)) {
                unlock(activity);
                return;
            }
            setPackages(activity, config);
            setFeatures(activity, config);
            if (canLock && !isLocked(activity)) {
                // Not from onResume() itself: the task may not be in the foreground yet
                activity.getWindow().getDecorView().post(() -> {
                    if (released || isLocked(activity) || activity.isFinishing()) {
                        return;
                    }
                    try {
                        activity.startLockTask();
                    } catch (Exception e) {
                        RemoteLogger.log(activity, Const.LOG_WARN, "Failed to start the kiosk: " + e.getMessage());
                    }
                });
            }
        } catch (Exception e) {
            RemoteLogger.log(activity, Const.LOG_WARN, "Failed to apply the locks: " + e.getMessage());
        }
    }

    /** Without an activity: only the status bar and the list of apps allowed in the kiosk */
    public static void updateAllowedApps(Context context, ServerConfig config) {
        if (released || config == null || !Utils.isDeviceOwner(context)) {
            return;
        }
        try {
            setStatusBar(context, config);
            if (kioskWanted(context, config)) {
                setPackages(context, config);
                setFeatures(context, config);
            }
        } catch (Exception e) {
            RemoteLogger.log(context, Const.LOG_WARN, "Failed to update the kiosk: " + e.getMessage());
        }
    }

    /** The administrator area is being opened: unlock everything until the home screen is shown again */
    public static void release(Activity activity) {
        released = true;
        settingsAllowed = false;
        handler.removeCallbacksAndMessages(null);
        if (!Utils.isDeviceOwner(activity)) {
            return;
        }
        try {
            dpm(activity).setStatusBarDisabled(LegacyUtils.getAdminComponentName(activity), false);
            unlock(activity);
        } catch (Exception e) {
            RemoteLogger.log(activity, Const.LOG_WARN, "Failed to release the locks: " + e.getMessage());
        }
    }

    // Order matters: if the list is cleared while the task is locked, Android finishes the launcher's activities
    private static void unlock(Activity activity) {
        if (isLocked(activity)) {
            try {
                activity.stopLockTask();
            } catch (Exception e) {
                RemoteLogger.log(activity, Const.LOG_WARN, "Failed to stop the kiosk: " + e.getMessage());
            }
        }
        dpm(activity).setLockTaskPackages(LegacyUtils.getAdminComponentName(activity), new String[0]);
    }

    /** The settings are allowed in the kiosk until the home screen is shown again, or for two minutes at most */
    public static void allowSettingsTemporarily(Context context) {
        final Context app = context.getApplicationContext();
        final ServerConfig config = SettingsHelper.getInstance(app).getConfig();
        if (released || !Utils.isDeviceOwner(app) || !kioskWanted(app, config)) {
            return;
        }
        settingsAllowed = true;
        try {
            setPackages(app, config);
        } catch (Exception e) {
            RemoteLogger.log(app, Const.LOG_WARN, "Failed to allow the settings: " + e.getMessage());
        }
        handler.removeCallbacksAndMessages(null);
        handler.postDelayed(() -> {
            settingsAllowed = false;
            updateAllowedApps(app, SettingsHelper.getInstance(app).getConfig());
        }, SETTINGS_TIMEOUT_MS);
    }

    private static void setStatusBar(Context context, ServerConfig config) {
        boolean lock = config.getLockStatusBar() != null && config.getLockStatusBar();
        dpm(context).setStatusBarDisabled(LegacyUtils.getAdminComponentName(context), lock);
    }

    private static void setPackages(Context context, ServerConfig config) {
        Set<String> packages = new LinkedHashSet<>();
        if (config.getApplications() != null) {
            for (Application a : config.getApplications()) {
                boolean isApp = a.getType() == null || a.getType().equals(Application.TYPE_APP);
                if (isApp && !a.isRemove() && a.getPkg() != null && !a.getPkg().trim().isEmpty()) {
                    packages.add(a.getPkg().trim());
                }
            }
        }
        packages.addAll(NardiniApps.added(context));
        // Other launchers are never allowed: they open the Recents
        packages.removeAll(otherLaunchers(context));
        if (settingsAllowed) {
            packages.add(Const.SETTINGS_PACKAGE_NAME);
        }
        packages.add(context.getPackageName());

        ComponentName admin = LegacyUtils.getAdminComponentName(context);
        dpm(context).setLockTaskPackages(admin, packages.toArray(new String[0]));
    }

    private static Set<String> otherLaunchers(Context context) {
        Set<String> result = new HashSet<>();
        Intent intent = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME);
        for (ResolveInfo info : context.getPackageManager().queryIntentActivities(intent, 0)) {
            if (info.activityInfo != null) {
                result.add(info.activityInfo.packageName);
            }
        }
        result.remove(context.getPackageName());
        // The settings declare a stub HOME activity (FallbackHome), they are not a launcher
        result.remove(Const.SETTINGS_PACKAGE_NAME);
        return result;
    }

    private static boolean on(Boolean value) {
        return value != null && value;
    }

    private static void setFeatures(Context context, ServerConfig config) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return;
        }
        int features = DevicePolicyManager.LOCK_TASK_FEATURE_NONE;
        if (on(config.getKioskHome())) {
            features |= DevicePolicyManager.LOCK_TASK_FEATURE_HOME;
            if (on(config.getKioskRecents())) {
                features |= DevicePolicyManager.LOCK_TASK_FEATURE_OVERVIEW;
            }
        }
        if (!on(config.getLockStatusBar())) {
            // Android refuses NOTIFICATIONS without HOME. The home button opens this launcher
            features |= DevicePolicyManager.LOCK_TASK_FEATURE_NOTIFICATIONS
                    | DevicePolicyManager.LOCK_TASK_FEATURE_HOME;
        }
        if (on(config.getKioskSystemInfo())) {
            features |= DevicePolicyManager.LOCK_TASK_FEATURE_SYSTEM_INFO;
        }
        if (on(config.getKioskKeyguard())) {
            features |= DevicePolicyManager.LOCK_TASK_FEATURE_KEYGUARD;
        }
        if (!on(config.getKioskLockButtons())) {
            features |= DevicePolicyManager.LOCK_TASK_FEATURE_GLOBAL_ACTIONS;
        }
        dpm(context).setLockTaskFeatures(LegacyUtils.getAdminComponentName(context), features);
    }
}
