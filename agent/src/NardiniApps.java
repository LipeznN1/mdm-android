package com.hmdm.launcher.util;

import android.annotation.SuppressLint;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;

import androidx.localbroadcastmanager.content.LocalBroadcastManager;
import androidx.work.ExistingWorkPolicy;
import androidx.work.OneTimeWorkRequest;
import androidx.work.WorkManager;

import com.hmdm.launcher.Const;
import com.hmdm.launcher.helper.SettingsHelper;
import com.hmdm.launcher.json.Application;
import com.hmdm.launcher.json.ServerConfig;
import com.hmdm.launcher.worker.SendDeviceInfoWorker;

import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Collection;
import java.util.LinkedHashSet;
import java.util.LinkedList;
import java.util.List;
import java.util.Set;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Applications managed on a single device from the panel: installation, "extras" and per-device icons.
 */
public class NardiniApps {
    public static final String PUSH_INSTALL = "nardiniInstall";
    /** Local broadcast: MainActivity redraws the icons and refreshes the kiosk */
    public static final String ACTION_REFRESH = "com.hmdm.launcher.NARDINI_REFRESH";

    private static final String ACTION_STATUS = "com.hmdm.launcher.NARDINI_INSTALL_STATUS";
    private static final String PREFS = "nardini_apps";
    private static final String KEY_EXTRAS = "extras";
    private static final String SETTING_HIDE = "nardini.kiosk.hide";
    private static final String SETTING_SHOW = "nardini.kiosk.show";
    // The panel always stores the per-device icons for this package, whatever the application ID of the build is
    private static final String PANEL_AGENT_PACKAGE = "com.hmdm.launcher";
    private static final String WORK_DEVICE_INFO = "com.hmdm.launcher.WORK_TAG_NARDINI_DEVICEINFO";

    private static final String RESTRICTION_INSTALL = "no_install_apps";
    private static final String RESTRICTION_UNINSTALL = "no_uninstall_apps";
    private static final long INSTALL_TIMEOUT_SEC = 5 * 60;
    private static final long UNINSTALL_TIMEOUT_SEC = 60;

    // Installations and removals share the queue, so the restrictions are never locked back in the middle of one of them
    private static final ExecutorService queue = Executors.newSingleThreadExecutor();
    private static final AtomicInteger pending = new AtomicInteger();

    // --- Queue ---

    private static void enqueue(Context context, Runnable job) {
        pending.incrementAndGet();
        queue.execute(() -> {
            try {
                job.run();
            } catch (Throwable e) {
                RemoteLogger.log(context, Const.LOG_WARN, "Application job failed: " + e.getMessage());
            } finally {
                if (pending.decrementAndGet() == 0) {
                    onQueueEmpty(context);
                }
            }
        });
    }

    private static void onQueueEmpty(Context context) {
        try {
            lockBack(context);
            refresh(context);
            OneTimeWorkRequest request = new OneTimeWorkRequest.Builder(SendDeviceInfoWorker.class)
                    .addTag(Const.WORK_TAG_COMMON).build();
            WorkManager.getInstance(context).enqueueUniqueWork(WORK_DEVICE_INFO, ExistingWorkPolicy.REPLACE, request);
        } catch (Exception e) {
            RemoteLogger.log(context, Const.LOG_WARN, "Failed to refresh after application changes: " + e.getMessage());
        }
    }

    // Only the restrictions released here are locked, and only if the configuration requires them
    private static void lockBack(Context context) {
        ServerConfig config = SettingsHelper.getInstance(context).getConfig();
        if (config == null || config.getRestrictions() == null) {
            return;
        }
        for (String r : config.getRestrictions().split(",")) {
            r = r.trim();
            if (RESTRICTION_INSTALL.equals(r) || RESTRICTION_UNINSTALL.equals(r)) {
                Utils.lockUserRestrictions(context, r);
            }
        }
    }

    private static void refresh(Context context) {
        NardiniLocks.updateAllowedApps(context, SettingsHelper.getInstance(context).getConfig());
        LocalBroadcastManager.getInstance(context).sendBroadcast(new Intent(ACTION_REFRESH));
    }

    // --- Installation ---

    public static void install(Context context, JSONObject payload) {
        final Context app = context.getApplicationContext();
        final String pkg = payload != null ? payload.optString("pkg", "").trim() : "";
        final String url = payload != null ? payload.optString("url", "").trim() : "";
        if (pkg.isEmpty() || url.isEmpty()) {
            RemoteLogger.log(app, Const.LOG_WARN, "Install request failed: no package or URL specified");
            return;
        }
        if (pkg.equals(app.getPackageName())) {
            RemoteLogger.log(app, Const.LOG_WARN, "Install request ignored: it is the MDM agent itself");
            return;
        }
        String scheme = Uri.parse(url).getScheme();
        if (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme)) {
            RemoteLogger.log(app, Const.LOG_WARN, "Install request failed: unsupported URL for " + pkg);
            return;
        }
        if (!Utils.isDeviceOwner(app)) {
            RemoteLogger.log(app, Const.LOG_WARN, "Install request failed: no device owner");
            return;
        }
        enqueue(app, () -> doInstall(app, pkg, url));
    }

    private static void doInstall(Context context, String pkg, String url) {
        File file = null;
        try {
            RemoteLogger.log(context, Const.LOG_INFO, "Downloading " + pkg + " by request from the panel");
            file = InstallUtils.downloadFile(context, url, (progress, total, current) -> { });
            // The configuration may forbid installing apps: this is for the user, not for the administrator
            Utils.releaseUserRestrictions(context, RESTRICTION_INSTALL);
            String error = installSession(context, file, pkg);
            if (error != null) {
                RemoteLogger.log(context, Const.LOG_WARN, "Failed to install " + pkg + ": " + error);
                return;
            }
            addExtra(context, pkg);
            ServerConfig config = SettingsHelper.getInstance(context).getConfig();
            Utils.autoGrantRequestedPermissions(context, pkg, config != null ? config.getAppPermissions() : null, false);
            RemoteLogger.log(context, Const.LOG_INFO, "Installed by request from the panel: " + pkg);
        } catch (Exception e) {
            RemoteLogger.log(context, Const.LOG_WARN, "Failed to install " + pkg + ": " + e.getMessage());
        } finally {
            if (file != null) {
                InstallUtils.deleteTempApk(file);
            }
        }
    }

    /** @return null on success or the error text */
    @SuppressLint({"WrongConstant", "UnspecifiedRegisterReceiverFlag"})
    private static String installSession(Context context, File file, String pkg) throws Exception {
        PackageInstaller installer = context.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams params = new PackageInstaller.SessionParams(
                PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        // Installation fails if the APK contains another package
        params.setAppPackageName(pkg);
        int sessionId = installer.createSession(params);

        final CountDownLatch latch = new CountDownLatch(1);
        final String[] error = {"timeout"};
        final String action = ACTION_STATUS + "." + sessionId;
        BroadcastReceiver receiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context c, Intent intent) {
                int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
                if (status == PackageInstaller.STATUS_SUCCESS) {
                    error[0] = null;
                } else {
                    String message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
                    error[0] = InstallUtils.getPackageInstallerStatusMessage(status) + (message != null ? " " + message : "");
                }
                latch.countDown();
            }
        };
        HandlerThread thread = new HandlerThread("nardini-install");
        thread.start();
        boolean committed = false;
        try {
            IntentFilter filter = new IntentFilter(action);
            Handler handler = new Handler(thread.getLooper());
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.registerReceiver(receiver, filter, null, handler, Context.RECEIVER_NOT_EXPORTED);
            } else {
                context.registerReceiver(receiver, filter, null, handler);
            }
            try (PackageInstaller.Session session = installer.openSession(sessionId)) {
                try (InputStream in = new FileInputStream(file);
                     OutputStream out = session.openWrite("base.apk", 0, file.length())) {
                    byte[] buffer = new byte[65536];
                    int c;
                    while ((c = in.read(buffer)) != -1) {
                        out.write(buffer, 0, c);
                    }
                    session.fsync(out);
                }
                // Mutable: the installer adds the status. Explicit package: required for a mutable intent on Android 14
                Intent intent = new Intent(action).setPackage(context.getPackageName());
                int flags = PendingIntent.FLAG_UPDATE_CURRENT
                        | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ? PendingIntent.FLAG_MUTABLE : 0);
                session.commit(PendingIntent.getBroadcast(context, sessionId, intent, flags).getIntentSender());
                committed = true;
            }
            latch.await(INSTALL_TIMEOUT_SEC, TimeUnit.SECONDS);
            return error[0];
        } finally {
            if (!committed) {
                try {
                    installer.abandonSession(sessionId);
                } catch (Exception e) {
                    e.printStackTrace();
                }
            }
            try {
                context.unregisterReceiver(receiver);
            } catch (Exception e) {
                e.printStackTrace();
            }
            thread.quitSafely();
        }
    }

    // --- Removal ---

    public static void uninstall(Context context, String pkg) {
        final Context app = context.getApplicationContext();
        enqueue(app, () -> doUninstall(app, pkg));
    }

    private static void doUninstall(Context context, String pkg) {
        Utils.releaseUserRestrictions(context, RESTRICTION_UNINSTALL);
        InstallUtils.silentUninstallApplication(context, pkg);
        long deadline = System.currentTimeMillis() + UNINSTALL_TIMEOUT_SEC * 1000L;
        while (Utils.isPackageInstalled(context, pkg) && System.currentTimeMillis() < deadline) {
            try {
                Thread.sleep(500);
            } catch (InterruptedException e) {
                break;
            }
        }
        if (Utils.isPackageInstalled(context, pkg)) {
            // Still on the device, so it remains an extra: otherwise the user loses its icon
            RemoteLogger.log(context, Const.LOG_WARN, "Failed to uninstall application: " + pkg);
            return;
        }
        removeExtra(context, pkg);
        RemoteLogger.log(context, Const.LOG_INFO, "Uninstalled application: " + pkg);
    }

    // --- Extras ---

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public static synchronized Set<String> extras(Context context) {
        Object value = prefs(context).getAll().get(KEY_EXTRAS);
        Set<String> result = new LinkedHashSet<>();
        if (value instanceof Collection) {
            for (Object o : (Collection<?>) value) {
                result.add(String.valueOf(o));
            }
        } else if (value instanceof String) {
            // Tolerate a comma-separated list saved by another build
            result.addAll(split((String) value));
        }
        return result;
    }

    private static synchronized void addExtra(Context context, String pkg) {
        Set<String> extras = extras(context);
        extras.add(pkg);
        prefs(context).edit().putStringSet(KEY_EXTRAS, extras).commit();
    }

    private static synchronized void removeExtra(Context context, String pkg) {
        Set<String> extras = extras(context);
        if (extras.remove(pkg)) {
            prefs(context).edit().putStringSet(KEY_EXTRAS, extras).commit();
        }
    }

    // --- Per-device icons ---

    public static Set<String> hidden(Context context) {
        return setting(context, SETTING_HIDE);
    }

    public static Set<String> shown(Context context) {
        return setting(context, SETTING_SHOW);
    }

    private static Set<String> setting(Context context, String name) {
        SettingsHelper settings = SettingsHelper.getInstance(context);
        String value = settings.getAppPreference(context.getPackageName(), name);
        if (value == null) {
            value = settings.getAppPreference(PANEL_AGENT_PACKAGE, name);
        }
        return split(value);
    }

    private static Set<String> split(String value) {
        Set<String> result = new LinkedHashSet<>();
        if (value != null) {
            for (String s : value.split(",")) {
                if (!s.trim().isEmpty()) {
                    result.add(s.trim());
                }
            }
        }
        return result;
    }

    /** Packages added to the home screen and to the kiosk of this device on top of the configuration */
    public static Set<String> added(Context context) {
        Set<String> result = extras(context);
        result.addAll(shown(context));
        result.remove(context.getPackageName());
        ServerConfig config = SettingsHelper.getInstance(context).getConfig();
        if (config != null && config.getApplications() != null) {
            for (Application a : config.getApplications()) {
                if (a.isRemove()) {
                    result.remove(a.getPkg());
                }
            }
        }
        return result;
    }

    // --- Device info ---

    /** Applications installed outside the configuration, by the user or from the panel */
    public static List<Application> otherInstalledApps(Context context, Collection<Application> reported) {
        Set<String> known = new LinkedHashSet<>();
        known.add(context.getPackageName());
        for (Application a : reported) {
            if (a.getPkg() != null) {
                known.add(a.getPkg());
            }
        }
        List<Application> result = new LinkedList<>();
        try {
            PackageManager pm = context.getPackageManager();
            for (PackageInfo p : pm.getInstalledPackages(0)) {
                if (p.applicationInfo == null || (p.applicationInfo.flags & ApplicationInfo.FLAG_SYSTEM) != 0
                        || !known.add(p.packageName)) {
                    continue;
                }
                Application a = new Application();
                a.setName(String.valueOf(p.applicationInfo.loadLabel(pm)));
                a.setPkg(p.packageName);
                a.setVersion(p.versionName != null ? p.versionName : "0");
                result.add(a);
            }
        } catch (Exception e) {
            RemoteLogger.log(context, Const.LOG_WARN, "Failed to list installed apps: " + e.getMessage());
        }
        return result;
    }
}
