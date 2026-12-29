#!/usr/bin/env python3
# Aplica as alteracoes sobre o clone limpo. Cada troca exige exatamente 1 ocorrencia.
import shutil, sys, os
N = os.environ.get('NARDINI_SRC', '/opt/agente-nardini-novo')
F = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'fonte')
J = N + '/app/src/main/java/com/hmdm/launcher'
R = N + '/app/src/main/res/drawable'


def edit(path, *pairs):
    s = open(path, encoding='utf-8', newline='').read()
    crlf = '\r\n' in s
    s = s.replace('\r\n', '\n')
    for old, new in pairs:
        n = s.count(old)
        if n != 1:
            sys.exit('%s: %d ocorrencias de:\n%s' % (path, n, old))
        s = s.replace(old, new)
    if crlf:
        s = s.replace('\n', '\r\n')
    open(path, 'w', encoding='utf-8', newline='').write(s)


for name, dst in [('NardiniTracker', 'util'), ('NardiniApps', 'util'), ('NardiniLocks', 'util'),
                  ('NardiniWipe', 'util'), ('DetailedInfoWorker', 'pro/worker')]:
    shutil.copyfile('%s/%s.java' % (F, name), '%s/%s/%s.java' % (J, dst, name))

WIFI = ('M12,21l3.6,-4.8C14.6,15.4 13.35,15 12,15s-2.6,0.45 -3.6,1.2L12,21z'
        'M12,3C7.95,3 4.21,4.34 1.2,6.6L3,9c2.5,-1.88 5.62,-3 9,-3s6.5,1.12 9,3l1.8,-2.4C19.79,4.34 16.05,3 12,3z'
        'M12,9c-2.7,0 -5.19,0.89 -7.2,2.4l1.8,2.4c1.5,-1.13 3.37,-1.8 5.4,-1.8s3.9,0.67 5.4,1.8l1.8,-2.4C17.19,9.89 14.7,9 12,9z')
for name, color in [('black', '#33333333'), ('opaque', '#33ffffff')]:
    open('%s/ic_network_%s_24dp.xml' % (R, name), 'w').write(
        '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
        android:width="24dp"
        android:height="24dp"
        android:viewportWidth="24.0"
        android:viewportHeight="24.0">
    <path
        android:fillColor="%s"
        android:pathData="%s"/>
</vector>
''' % (color, WIFI))

edit(N + '/app/build.gradle',
     ('    compileSdkVersion 34\n', '    compileSdkVersion((project.findProperty("targetSdk") ?: "34") as int)\n'),
     ('        applicationId "com.hmdm.launcher"\n', '        applicationId((project.findProperty("appId") ?: "com.hmdm.launcher").toString())\n'),
     ('        targetSdkVersion 34\n        versionCode 15400\n        versionName "6.40"\n',
      '        targetSdkVersion((project.findProperty("targetSdk") ?: "34") as int)\n'
      '        versionCode((project.findProperty("verCode") ?: "15411") as int)\n'
      '        versionName "6.40-nardini.11"\n'),
     ('        buildConfigField("String", "REQUEST_SIGNATURE", "\\"changeme-C3z9vi54\\"")\n',
      '        // Never stored in the sources: must be equal to hash.secret of the server\n'
      '        def secretFile = new File("/root/nardini-hash.secret")\n'
      '        if (!secretFile.canRead()) {\n'
      '            throw new GradleException("Missing or unreadable /root/nardini-hash.secret: it must contain the hash.secret of the server")\n'
      '        }\n'
      '        def requestSecret = secretFile.text.trim()\n'
      '        if (requestSecret.isEmpty() || requestSecret.contains("\\"") || requestSecret.contains("\\\\")) {\n'
      '            throw new GradleException("/root/nardini-hash.secret is empty or contains quotes or backslashes")\n'
      '        }\n'
      '        buildConfigField("String", "REQUEST_SIGNATURE", "\\"" + requestSecret + "\\"")\n'),
     ('    buildTypes {\n        release {\n            minifyEnabled false\n',
      '    signingConfigs {\n'
      '        nardini {\n'
      '            def propsFile = new File((project.findProperty("signingProps") ?: "/root/nardini-signing.properties").toString())\n'
      '            if (!propsFile.canRead()) {\n'
      '                throw new GradleException("Missing or unreadable signing properties file: " + propsFile)\n'
      '            }\n'
      '            def props = new Properties()\n'
      '            propsFile.withInputStream { props.load(it) }\n'
      '            ["storeFile", "storePassword", "keyAlias", "keyPassword"].each {\n'
      '                if (!props.getProperty(it)) { throw new GradleException("No " + it + " in " + propsFile) }\n'
      '            }\n'
      '            storeFile file(props.getProperty("storeFile"))\n'
      '            storePassword props.getProperty("storePassword")\n'
      '            keyAlias props.getProperty("keyAlias")\n'
      '            keyPassword props.getProperty("keyPassword")\n'
      '        }\n'
      '    }\n'
      '    buildTypes {\n        release {\n            signingConfig signingConfigs.nardini\n            minifyEnabled false\n'))

edit(J + '/pro/ProUtils.java',
     ('    public static void processLocation(Context context, Location location, String provider) {\n        // Stub    \n',
      '    public static void processLocation(Context context, Location location, String provider) {\n'
      '        com.hmdm.launcher.util.NardiniTracker.onLocation(context, location, provider);\n'))

edit(J + '/util/DeviceInfoProvider.java',
     ('                List<RemoteFile> requiredFiles = SettingsHelper',
      '                // Apps installed outside the configuration, by the user or from the panel\n'
      '                applications.addAll(NardiniApps.otherInstalledApps(context, applications));\n\n'
      '                List<RemoteFile> requiredFiles = SettingsHelper'))

edit(J + '/ui/AppShortcutManager.java',
     ('import com.hmdm.launcher.util.AppInfo;\n', 'import com.hmdm.launcher.util.AppInfo;\nimport com.hmdm.launcher.util.NardiniApps;\n'),
     ('                        requiredLinks.put(application.getIntent(), application);\n                    }\n                }\n            }\n',
      '                        requiredLinks.put(application.getIntent(), application);\n                    }\n                }\n            }\n'
      '            if (!bottom) {\n'
      '                // Icons added on this device only, unless the configuration shows them anyway\n'
      '                for (String pkg : NardiniApps.added(context)) {\n'
      '                    boolean configured = false;\n'
      '                    for (Application application : applications) {\n'
      '                        if (application.isShowIcon() && !application.isRemove() && pkg.equals(application.getPkg())) {\n'
      '                            configured = true;\n'
      '                            break;\n'
      '                        }\n'
      '                    }\n'
      '                    if (!configured) {\n'
      '                        Application extra = new Application();\n'
      '                        extra.setPkg(pkg);\n'
      '                        requiredPackages.put(pkg, extra);\n'
      '                    }\n'
      '                }\n'
      '            }\n'
      '            requiredPackages.keySet().removeAll(NardiniApps.hidden(context));\n'))

edit(J + '/ui/BaseAppListAdapter.java',
     ('                        Intent i = new Intent(appInfo.intent);\n                        i.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TASK);\n',
      '                        if (appInfo.intent.startsWith("android.settings.panel.")) {\n'
      '                            // The "Wi-Fi e redes" shortcut of the panel must work in the kiosk\n'
      '                            com.hmdm.launcher.util.NardiniLocks.allowSettingsTemporarily(parentActivity);\n'
      '                        }\n'
      '                        Intent i = new Intent(appInfo.intent);\n                        i.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TASK);\n'))

edit(J + '/worker/PushNotificationProcessor.java',
     ('import com.hmdm.launcher.util.LegacyUtils;\n',
      'import com.hmdm.launcher.util.LegacyUtils;\nimport com.hmdm.launcher.util.NardiniApps;\n'
      'import com.hmdm.launcher.util.NardiniTracker;\nimport com.hmdm.launcher.util.NardiniWipe;\n'),
     ('            executor.execute(() -> clearAppData(context, message.getPayloadJSON()));\n            return;\n        }\n',
      '            executor.execute(() -> clearAppData(context, message.getPayloadJSON()));\n            return;\n'
      '        } else if (message.getMessageType().equals(NardiniTracker.PUSH_LOCATE)) {\n'
      '            NardiniTracker.locateNow(context);\n            return;\n'
      '        } else if (message.getMessageType().equals(NardiniApps.PUSH_INSTALL)) {\n'
      '            NardiniApps.install(context, message.getPayloadJSON());\n            return;\n'
      '        } else if (message.getMessageType().equals(NardiniWipe.PUSH_WIPE)) {\n'
      '            NardiniWipe.request(context, message.getPayloadJSON());\n            return;\n'
      '        } else if (message.getMessageType().equals(PushMessage.TYPE_APP_CONFIG_UPDATED)) {\n'
      '            // Per-device icons are application settings: reload the configuration to redraw them.\n'
      '            // Not returning here: the message is still broadcast to the apps below\n'
      '            ConfigUpdater.notifyConfigUpdate(context);\n        }\n'),
     ('            String pkg = payload.getString("pkg");\n'
      '            InstallUtils.silentUninstallApplication(context, pkg);\n'
      '            RemoteLogger.log(context, Const.LOG_INFO, "Uninstalled application: " + pkg);\n',
      '            String pkg = payload.getString("pkg");\n'
      '            if (pkg.equals(context.getPackageName())) {\n'
      '                RemoteLogger.log(context, Const.LOG_WARN, "Uninstall request ignored: it is the MDM agent itself");\n'
      '                return;\n'
      '            }\n'
      '            NardiniApps.uninstall(context, pkg);\n'))

edit(J + '/json/PushMessage.java',
     ('    public static final String TYPE_CLEAR_APP_DATA = "clearAppData";\n',
      '    public static final String TYPE_CLEAR_APP_DATA = "clearAppData";\n'
      '    public static final String TYPE_APP_CONFIG_UPDATED = "appConfigUpdated";\n'))

edit(J + '/helper/ConfigUpdater.java',
     # Correcao oficial (h-mdm/hmdm-android 0c515a7): no primeiro cadastro ainda nao ha configuracao
     ('    private void lockBackOnFailure() {\n'
      '        Utils.lockUserRestrictions(context, settingsHelper.getConfig().getRestrictions());\n',
      '    private void lockBackOnFailure() {\n'
      '        ServerConfig config = settingsHelper.getConfig();\n'
      '        if (config != null && config.getRestrictions() != null) {\n'
      '            Utils.lockUserRestrictions(context, config.getRestrictions());\n'
      '        }\n'),
     ('                if (uiNotifier != null) {\n                    uiNotifier.onConfigUpdateComplete();\n                }\n',
      '                if (uiNotifier != null) {\n                    uiNotifier.onConfigUpdateComplete();\n                } else {\n'
      '                    // Updated in the background, the home screen is not running\n'
      '                    com.hmdm.launcher.util.NardiniLocks.updateAllowedApps(context, settingsHelper.getConfig());\n'
      '                }\n'))

edit(J + '/ui/MainActivity.java',
     ('import com.hmdm.launcher.util.InstallUtils;\n',
      'import com.hmdm.launcher.util.InstallUtils;\nimport com.hmdm.launcher.util.NardiniApps;\nimport com.hmdm.launcher.util.NardiniLocks;\n'),
     ('                case Const.ACTION_ADMIN_PANEL:\n                    openAdminPanel();\n                    break;\n',
      '                case Const.ACTION_ADMIN_PANEL:\n                    openAdminPanel();\n                    break;\n\n'
      '                case NardiniApps.ACTION_REFRESH:\n'
      '                    if (mainAppListAdapter != null) {\n'
      '                        mainAppListAdapter.updateShortcuts(MainActivity.this);\n'
      '                        mainAppListAdapter.notifyDataSetChanged();\n'
      '                    }\n'
      '                    if (bottomAppListAdapter != null) {\n'
      '                        bottomAppListAdapter.updateShortcuts(MainActivity.this);\n'
      '                        bottomAppListAdapter.notifyDataSetChanged();\n'
      '                    }\n'
      '                    break;\n'),
     ('    private ImageView updateView;\n', '    private ImageView updateView;\n    private ImageView networkView;\n'),
     ('        intentFilter.addAction(Const.ACTION_ADMIN_PANEL);\n',
      '        intentFilter.addAction(Const.ACTION_ADMIN_PANEL);\n        intentFilter.addAction(NardiniApps.ACTION_REFRESH);\n'),
     ('        reinitApp();\n\n        statusBarUpdater.startUpdating(',
      '        reinitApp();\n\n'
      '        // Not locking before the content is shown: the steps of the initial setup open the system settings\n'
      '        NardiniLocks.onHomeResumed(this, settingsHelper.getConfig(), isContentShown());\n\n'
      '        statusBarUpdater.startUpdating('),
     ('        createUpdateButton();\n    }\n', '        createUpdateButton();\n        createNetworkButton();\n    }\n'),
     ('        updateView.setOnClickListener(this);\n    }\n',
      '        updateView.setOnClickListener(this);\n    }\n\n'
      '    private void createNetworkButton() {\n'
      '        if ( networkView != null ) {\n            return;\n        }\n'
      '        networkView = createManageButton(R.drawable.ic_network_opaque_24dp, R.drawable.ic_network_black_24dp,\n'
      '                (int)(3.1f * getResources().getDimensionPixelOffset(R.dimen.info_icon_margin)));\n'
      '        networkView.setOnClickListener(this);\n    }\n\n'
      '    // Wi-Fi and mobile data, also available in the kiosk\n'
      '    private void openNetworkPanel() {\n'
      '        NardiniLocks.allowSettingsTemporarily(this);\n'
      '        LocalBroadcastManager.getInstance(this).sendBroadcast(new Intent(Const.ACTION_ENABLE_SETTINGS));\n'
      '        try {\n'
      '            startActivity(new Intent(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ?\n'
      '                    Settings.Panel.ACTION_INTERNET_CONNECTIVITY : Settings.ACTION_WIFI_SETTINGS));\n'
      '        } catch (Exception e) {\n'
      '            RemoteLogger.log(this, Const.LOG_WARN, "Failed to open the network panel: " + e.getMessage());\n'
      '        }\n    }\n'),
     ('        applyLatePolicies(config);\n\n        sendDeviceInfoAfterReconfigure();\n',
      '        applyLatePolicies(config);\n        NardiniLocks.onConfigUpdated(this, config, !isBackground);\n\n        sendDeviceInfoAfterReconfigure();\n'),
     ('        if ( updateView != null ) {\n            try { manager.removeView( updateView ); }\n            catch ( Exception e ) { e.printStackTrace(); }\n        }\n',
      '        if ( updateView != null ) {\n            try { manager.removeView( updateView ); }\n            catch ( Exception e ) { e.printStackTrace(); }\n        }\n\n'
      '        if ( networkView != null ) {\n            try { manager.removeView( networkView ); }\n            catch ( Exception e ) { e.printStackTrace(); }\n        }\n'),
     ('    public void networkErrorWifiClicked( View view ) {\n',
      '    public void networkErrorWifiClicked( View view ) {\n        NardiniLocks.allowSettingsTemporarily(this);\n'),
     ('    private void openAdminPanel() {\n', '    private void openAdminPanel() {\n        NardiniLocks.release(this);\n'),
     ('            createAndShowInfoDialog();\n        } else if (v.equals(updateView)) {\n',
      '            createAndShowInfoDialog();\n        } else if (v.equals(networkView)) {\n            openNetworkPanel();\n        } else if (v.equals(updateView)) {\n'),
     ('    private void startActivityOptionalResult(Intent intent, Integer requestCode) {\n',
      '    private void startActivityOptionalResult(Intent intent, Integer requestCode) {\n'
      '        // Location, password and other system settings required by the configuration\n'
      '        NardiniLocks.allowSettingsTemporarily(this);\n'))
print('alteracoes aplicadas')
