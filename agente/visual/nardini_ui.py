# Visual da Nardini no agente: tela de administrador, janela de senha, sem marca Headwind,
# e saida direta para o launcher do sistema. Roda depois do 02-aplicar.py (NARDINI_SRC).
import os

N = os.environ['NARDINI_SRC']
M = N + '/app/src/main'
J = M + '/java/com/hmdm/launcher'
R = M + '/res'


def edit(path, *pairs):
    s = open(path, encoding='utf-8').read()
    for old, new in pairs:
        if s.count(old) != 1:
            raise SystemExit('trecho nao encontrado (ou repetido) em %s: %r' % (path, old[:70]))
        s = s.replace(old, new)
    open(path, 'w', encoding='utf-8').write(s)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'w', encoding='utf-8').write(text)


def shape(color, radius, stroke=None):
    st = '\n    <stroke android:width="1dp" android:color="%s"/>' % stroke if stroke else ''
    return ('<?xml version="1.0" encoding="utf-8"?>\n'
            '<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">\n'
            '    <solid android:color="%s"/>\n    <corners android:radius="%s"/>%s\n</shape>\n' % (color, radius, st))


def vector(name, path):
    write(R + '/drawable/%s.xml' % name,
          '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp"\n'
          '    android:viewportWidth="24" android:viewportHeight="24">\n'
          '    <path android:fillColor="#FFFFFFFF" android:pathData="%s"/>\n</vector>\n' % path)


# ---------- cores ----------
write(R + '/values/nardini_colors.xml', '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="nardini_bg_top">#00473A</color>
    <color name="nardini_bg_bottom">#001F19</color>
    <color name="nardini_card">#0E4F41</color>
    <color name="nardini_line">#1A6655</color>
    <color name="nardini_icon_bg">#1A00B456</color>
    <color name="nardini_green">#00C45E</color>
    <color name="nardini_text">#FFFFFF</color>
    <color name="nardini_text_dim">#9DC2B7</color>
    <color name="nardini_danger">#FF8A80</color>
    <color name="nardini_danger_bg">#1FFF8A80</color>
</resources>
''')

# ---------- fundos ----------
write(R + '/drawable/nardini_bg.xml', '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient android:angle="270" android:startColor="@color/nardini_bg_top" android:endColor="@color/nardini_bg_bottom"/>
</shape>
''')
write(R + '/drawable/nardini_card.xml', shape('@color/nardini_card', '20dp'))
write(R + '/drawable/nardini_chip.xml', shape('#26FFFFFF', '20dp'))
write(R + '/drawable/nardini_icon_bg.xml', shape('@color/nardini_icon_bg', '12dp'))
write(R + '/drawable/nardini_icon_bg_danger.xml', shape('@color/nardini_danger_bg', '12dp'))
write(R + '/drawable/nardini_dialog.xml', shape('#0E4F41', '28dp', '#1A6655'))
write(R + '/drawable/nardini_input.xml', '''<?xml version="1.0" encoding="utf-8"?>
<selector xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:state_focused="true">
        <shape android:shape="rectangle">
            <solid android:color="#14FFFFFF"/><corners android:radius="14dp"/>
            <stroke android:width="2dp" android:color="@color/nardini_green"/>
        </shape>
    </item>
    <item>
        <shape android:shape="rectangle">
            <solid android:color="#14FFFFFF"/><corners android:radius="14dp"/>
            <stroke android:width="1dp" android:color="#3DFFFFFF"/>
        </shape>
    </item>
</selector>
''')
write(R + '/drawable/nardini_btn.xml', '''<?xml version="1.0" encoding="utf-8"?>
<selector xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:state_enabled="false"><shape android:shape="rectangle"><solid android:color="#5500C45E"/><corners android:radius="14dp"/></shape></item>
    <item android:state_pressed="true"><shape android:shape="rectangle"><solid android:color="#00A04C"/><corners android:radius="14dp"/></shape></item>
    <item><shape android:shape="rectangle"><solid android:color="@color/nardini_green"/><corners android:radius="14dp"/></shape></item>
</selector>
''')

# ---------- icones (Material Icons, Apache 2.0) ----------
vector('nardini_ic_settings', 'M19.14,12.94c0.04,-0.3 0.06,-0.61 0.06,-0.94c0,-0.32 -0.02,-0.64 -0.07,-0.94l2.03,-1.58c0.18,-0.14 0.23,-0.41 0.12,-0.61l-1.92,-3.32c-0.12,-0.22 -0.37,-0.29 -0.59,-0.22l-2.39,0.96c-0.5,-0.38 -1.03,-0.7 -1.62,-0.94L14.4,2.81c-0.04,-0.24 -0.24,-0.41 -0.48,-0.41h-3.84c-0.24,0 -0.43,0.17 -0.47,0.41L9.25,5.35C8.66,5.59 8.12,5.92 7.63,6.29L5.24,5.33c-0.22,-0.08 -0.47,0 -0.59,0.22L2.74,8.87C2.62,9.08 2.66,9.34 2.86,9.48l2.03,1.58C4.84,11.36 4.8,11.69 4.8,12s0.02,0.64 0.07,0.94l-2.03,1.58c-0.18,0.14 -0.23,0.41 -0.12,0.61l1.92,3.32c0.12,0.22 0.37,0.29 0.59,0.22l2.39,-0.96c0.5,0.38 1.03,0.7 1.62,0.94l0.36,2.54c0.05,0.24 0.24,0.41 0.48,0.41h3.84c0.24,0 0.44,-0.17 0.47,-0.41l0.36,-2.54c0.59,-0.24 1.13,-0.56 1.62,-0.94l2.39,0.96c0.22,0.08 0.47,0 0.59,-0.22l1.92,-3.32c0.12,-0.22 0.07,-0.47 -0.12,-0.61L19.14,12.94zM12,15.6c-1.98,0 -3.6,-1.62 -3.6,-3.6s1.62,-3.6 3.6,-3.6s3.6,1.62 3.6,3.6S13.98,15.6 12,15.6z')
vector('nardini_ic_unlock', 'M12,17c1.1,0 2,-0.9 2,-2s-0.9,-2 -2,-2 -2,0.9 -2,2 0.9,2 2,2zM18,8h-1V6c0,-2.76 -2.24,-5 -5,-5S7,3.24 7,6h1.9c0,-1.71 1.39,-3.1 3.1,-3.1 1.71,0 3.1,1.39 3.1,3.1v2H6c-1.1,0 -2,0.9 -2,2v10c0,1.1 0.9,2 2,2h12c1.1,0 2,-0.9 2,-2V10c0,-1.1 -0.9,-2 -2,-2zM18,20H6V10h12v10z')
vector('nardini_ic_home', 'M10,20v-6h4v6h5v-8h3L12,3 2,12h3v8z')
vector('nardini_ic_id', 'M3,5v14c0,1.1 0.89,2 2,2h14c1.1,0 2,-0.9 2,-2V5c0,-1.1 -0.9,-2 -2,-2H5C3.89,3 3,3.9 3,5zM15,9c0,1.66 -1.34,3 -3,3s-3,-1.34 -3,-3 1.34,-3 3,-3 3,1.34 3,3zM6,17c0,-2 4,-3.1 6,-3.1s6,1.1 6,3.1v1H6v-1z')
vector('nardini_ic_server', 'M20,13H4c-0.55,0 -1,0.45 -1,1v6c0,0.55 0.45,1 1,1h16c0.55,0 1,-0.45 1,-1v-6c0,-0.55 -0.45,-1 -1,-1zM7,19c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2,0.9 2,2 -0.9,2 -2,2zM20,3H4c-0.55,0 -1,0.45 -1,1v6c0,0.55 0.45,1 1,1h16c0.55,0 1,-0.45 1,-1V4c0,-0.55 -0.45,-1 -1,-1zM7,9c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2,0.9 2,2 -0.9,2 -2,2z')
vector('nardini_ic_wifi', 'M12,21l3.6,-4.8C14.6,15.4 13.35,15 12,15s-2.6,0.45 -3.6,1.2L12,21zM12,3C7.95,3 4.21,4.34 1.2,6.6L3,9c2.5,-1.88 5.62,-3 9,-3s6.5,1.12 9,3l1.8,-2.4C19.79,4.34 16.05,3 12,3zM12,9c-2.7,0 -5.19,0.89 -7.2,2.4l1.8,2.4c1.5,-1.13 3.37,-1.8 5.4,-1.8s3.9,0.67 5.4,1.8l1.8,-2.4C17.19,9.89 14.7,9 12,9z')
vector('nardini_ic_shield', 'M12,1L3,5v6c0,5.55 3.84,10.74 9,12 5.16,-1.26 9,-6.45 9,-12V5l-9,-4zM10,17l-4,-4 1.41,-1.41L10,14.17l6.59,-6.59L18,9l-8,8z')
vector('nardini_ic_restart', 'M17.65,6.35C16.2,4.9 14.21,4 12,4c-4.42,0 -7.99,3.58 -7.99,8s3.57,8 7.99,8c3.73,0 6.84,-2.55 7.73,-6h-2.08c-0.82,2.33 -3.04,4 -5.65,4 -3.31,0 -6,-2.69 -6,-6s2.69,-6 6,-6c1.66,0 3.14,0.69 4.22,1.78L13,11h7V4l-2.35,2.35z')
vector('nardini_ic_sync', 'M12,4V1L8,5l4,4V6c3.31,0 6,2.69 6,6 0,1.01 -0.25,1.97 -0.7,2.8l1.46,1.46C19.54,15.03 20,13.57 20,12c0,-4.42 -3.58,-8 -8,-8zM12,18c-3.31,0 -6,-2.69 -6,-6 0,-1.01 0.25,-1.97 0.7,-2.8L5.24,7.74C4.46,8.97 4,10.43 4,12c0,4.42 3.58,8 8,8v3l4,-4 -4,-4v3z')
vector('nardini_ic_chevron', 'M10,6L8.59,7.41 13.17,12l-4.58,4.59L10,18l6,-6z')

# ---------- tela de administrador ----------
def row(icon, title, sub, click, id_=None, danger=False, hidden=False, first=False):
    tint = '@color/nardini_danger' if danger else '@color/nardini_green'
    color = '@color/nardini_danger' if danger else '@color/nardini_text'
    div = '' if first else '''
                    <View android:layout_width="match_parent" android:layout_height="1dp"
                        android:layout_marginLeft="72dp" android:background="@color/nardini_line"/>'''
    return div + '''
                    <LinearLayout
                        %s%s
                        android:layout_width="match_parent"
                        android:layout_height="wrap_content"
                        android:minHeight="68dp"
                        android:orientation="horizontal"
                        android:gravity="center_vertical"
                        android:paddingLeft="16dp"
                        android:paddingRight="12dp"
                        android:clickable="true"
                        android:focusable="true"
                        android:background="?android:attr/selectableItemBackground"
                        android:onClick="%s">
                        <FrameLayout android:layout_width="40dp" android:layout_height="40dp"
                            android:background="@drawable/%s">
                            <ImageView android:layout_width="22dp" android:layout_height="22dp"
                                android:layout_gravity="center" android:src="@drawable/%s"
                                android:tint="%s" android:contentDescription="@null"/>
                        </FrameLayout>
                        <LinearLayout android:layout_width="0dp" android:layout_height="wrap_content"
                            android:layout_weight="1" android:layout_marginLeft="16dp"
                            android:paddingTop="12dp" android:paddingBottom="12dp" android:orientation="vertical">
                            <TextView android:layout_width="wrap_content" android:layout_height="wrap_content"
                                android:textSize="16sp" android:textStyle="bold" android:textColor="%s"
                                android:text="%s"/>
                            <TextView android:layout_width="wrap_content" android:layout_height="wrap_content"
                                android:layout_marginTop="2dp" android:textSize="13sp"
                                android:textColor="@color/nardini_text_dim" android:text="%s"/>
                        </LinearLayout>
                        <ImageView android:layout_width="20dp" android:layout_height="20dp"
                            android:src="@drawable/nardini_ic_chevron" android:tint="@color/nardini_text_dim"
                            android:contentDescription="@null"/>
                    </LinearLayout>''' % (
        ('android:id="@+id/%s"' % id_) if id_ else '',
        '\n                        android:visibility="gone"' if hidden else '',
        click, 'nardini_icon_bg_danger' if danger else 'nardini_icon_bg', icon, tint, color, title, sub)


def card(title, rows):
    return '''
                <TextView
                    android:layout_width="match_parent"
                    android:layout_height="wrap_content"
                    android:layout_marginTop="26dp"
                    android:layout_marginBottom="10dp"
                    android:paddingLeft="6dp"
                    android:textAllCaps="true"
                    android:letterSpacing="0.1"
                    android:textSize="12sp"
                    android:textStyle="bold"
                    android:textColor="@color/nardini_green"
                    android:text="%s"/>

                <LinearLayout
                    android:layout_width="match_parent"
                    android:layout_height="wrap_content"
                    android:orientation="vertical"
                    android:background="@drawable/nardini_card">%s
                </LinearLayout>
''' % (title, rows)


layout = '''<?xml version="1.0" encoding="utf-8"?>
<!-- Baseado no Headwind MDM (Apache License 2.0). Visual da Nardini. -->
<layout>

    <LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
        xmlns:tools="http://schemas.android.com/tools"
        xmlns:app="http://schemas.android.com/apk/res-auto"
        android:id="@+id/activity_app_list"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:orientation="vertical"
        android:background="@drawable/nardini_bg"
        tools:context="com.hmdm.launcher.ui.AdminActivity">

        <androidx.appcompat.widget.Toolbar
            android:id="@+id/toolbar"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:background="@android:color/transparent"
            app:navigationIcon="@drawable/ic_arrow_back_white_24dp"/>

        <ScrollView
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:overScrollMode="never">

            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:orientation="vertical"
                android:paddingLeft="18dp"
                android:paddingRight="18dp"
                android:paddingBottom="32dp">

                <ImageView
                    android:layout_width="84dp"
                    android:layout_height="84dp"
                    android:layout_gravity="center_horizontal"
                    android:src="@mipmap/ic_launcher"
                    android:elevation="6dp"
                    android:contentDescription="@null"/>

                <TextView
                    android:layout_width="match_parent"
                    android:layout_height="wrap_content"
                    android:layout_marginTop="16dp"
                    android:gravity="center_horizontal"
                    android:textSize="26sp"
                    android:textStyle="bold"
                    android:textColor="@color/nardini_text"
                    android:text="MDM Nardini"/>

                <TextView
                    android:id="@+id/deviceId"
                    android:layout_width="wrap_content"
                    android:layout_height="wrap_content"
                    android:layout_gravity="center_horizontal"
                    android:layout_marginTop="14dp"
                    android:background="@drawable/nardini_chip"
                    android:paddingLeft="18dp"
                    android:paddingRight="18dp"
                    android:paddingTop="7dp"
                    android:paddingBottom="7dp"
                    android:textSize="14sp"
                    android:textStyle="bold"
                    android:textColor="@color/nardini_text"/>
''' + card('Aparelho',
           row('nardini_ic_settings', 'Abrir configurações', 'Configurações do Android, liberadas por pouco tempo', 'allowSettings', first=True)
           + row('nardini_ic_unlock', 'Remover restrições', 'Libera as restrições do sistema neste aparelho', 'clearRestrictions')
           + row('nardini_ic_home', 'Sair para o launcher do sistema', 'Abre a tela inicial original do celular', 'exitToSystemLauncher', 'systemLauncherButton')
           + row('nardini_ic_sync', 'Atualizar configuração', 'Baixa a configuração do servidor', 'updateConfig', hidden=True)) \
    + card('Conexão',
           row('nardini_ic_id', 'Alterar ID do dispositivo', 'Nome deste aparelho no painel', 'changeDeviceId', first=True)
           + row('nardini_ic_server', 'Alterar URL do servidor', 'Endereço do servidor MDM', 'changeServerUrl')
           + row('nardini_ic_wifi', 'Resetar políticas de rede', 'Use se o aparelho ficou sem internet', 'resetNetworkPolicy', 'resetNetworkButton')) \
    + card('Avançado',
           row('nardini_ic_shield', 'Resetar permissões', 'Pede de novo as permissões do agente', 'resetPermissions', 'resetPermissionsButton', first=True)
           + row('nardini_ic_restart', 'Reiniciar dispositivo', 'Desliga e liga o celular', 'reboot', 'rebootButton', danger=True)) \
    + '''
            </LinearLayout>
        </ScrollView>

    </LinearLayout>

</layout>
'''
write(R + '/layout/activity_admin.xml', layout)

edit(J + '/ui/AdminActivity.java',
     ('        binding.toolbar.setTitle(ProUtils.getAppName(this));\n'
      '        binding.toolbar.setSubtitle(ProUtils.getCopyright(this));\n',
      '        // Nardini: no third-party branding on the administrator screen\n'
      '        binding.toolbar.setTitle("");\n'
      '        binding.toolbar.setSubtitle(null);\n'
      '        getWindow().setStatusBarColor(0xFF00473A);\n'
      '        getWindow().setNavigationBarColor(0xFF001F19);\n'))

# ---------- janela de senha ----------
write(R + '/layout/dialog_enter_password.xml', '''<?xml version="1.0" encoding="utf-8"?>
<!-- Baseado no Headwind MDM (Apache License 2.0). Visual da Nardini. -->
<layout xmlns:android="http://schemas.android.com/apk/res/android"
        xmlns:tools="http://schemas.android.com/tools"
        xmlns:bind="http://schemas.android.com/apk/res-auto">

    <data>
        <variable name="error" type="Boolean"/>
        <variable name="loading" type="Boolean"/>
    </data>

    <LinearLayout
        android:orientation="vertical"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:gravity="center_horizontal"
        android:background="@drawable/nardini_dialog"
        android:padding="24dp"
        tools:context="com.hmdm.launcher.ui.MainActivity">

        <ImageView
            android:layout_width="60dp"
            android:layout_height="60dp"
            android:src="@mipmap/ic_launcher"
            android:contentDescription="@null"/>

        <TextView
            android:layout_width="280dp"
            android:layout_height="wrap_content"
            android:layout_marginTop="14dp"
            android:gravity="center_horizontal"
            android:textSize="20sp"
            android:textStyle="bold"
            android:textColor="@color/nardini_text"
            android:text="Área do administrador"/>

        <TextView
            android:layout_width="280dp"
            android:layout_height="wrap_content"
            android:layout_marginTop="6dp"
            android:gravity="center_horizontal"
            android:textSize="14sp"
            android:textColor="@color/nardini_danger"
            bind:boolToVisible="@{error}"
            android:text="Senha incorreta. Tente de novo."/>

        <TextView
            android:layout_width="280dp"
            android:layout_height="wrap_content"
            android:layout_marginTop="6dp"
            android:gravity="center_horizontal"
            android:textSize="14sp"
            android:textColor="@color/nardini_text_dim"
            bind:boolToVisible="@{!error}"
            android:text="Digite a senha para liberar o aparelho"/>

        <EditText
            android:id="@+id/password"
            android:layout_width="280dp"
            android:layout_height="54dp"
            android:layout_marginTop="20dp"
            android:paddingLeft="16dp"
            android:paddingRight="16dp"
            android:background="@drawable/nardini_input"
            android:textColor="@color/nardini_text"
            android:textColorHint="@color/nardini_text_dim"
            android:textSize="17sp"
            android:hint="Senha"
            android:inputType="textPassword"
            android:imeOptions="actionDone"
            android:singleLine="true"
            bind:boolToDisable="@{loading}"/>

        <LinearLayout
            android:layout_width="280dp"
            android:layout_height="wrap_content"
            android:layout_marginTop="20dp"
            android:orientation="horizontal">

            <Button
                style="?android:attr/borderlessButtonStyle"
                android:layout_width="0dp"
                android:layout_weight="1"
                android:layout_height="50dp"
                android:layout_marginRight="6dp"
                android:textAllCaps="false"
                android:textSize="16sp"
                android:textColor="@color/nardini_text_dim"
                android:text="Cancelar"
                android:onClick="closeEnterPasswordDialog"/>

            <Button
                android:layout_width="0dp"
                android:layout_weight="1"
                android:layout_height="50dp"
                android:layout_marginLeft="6dp"
                android:background="@drawable/nardini_btn"
                android:stateListAnimator="@null"
                android:textAllCaps="false"
                android:textSize="16sp"
                android:textStyle="bold"
                android:textColor="#00241D"
                android:text="Entrar"
                bind:boolToDisable="@{loading}"
                android:onClick="checkAdministratorPassword"/>

        </LinearLayout>

    </LinearLayout>

</layout>
''')

edit(J + '/ui/MainActivity.java',
     ('        enterPasswordDialog.setContentView( dialogEnterPasswordBinding.getRoot() );\n'
      '        dialogEnterPasswordBinding.setLoading( false );\n',
      '        enterPasswordDialog.setContentView( dialogEnterPasswordBinding.getRoot() );\n'
      '        dialogEnterPasswordBinding.setLoading( false );\n'
      '        // Nardini: rounded card, keyboard opens at once, "Done" on the keyboard logs in\n'
      '        if (enterPasswordDialog.getWindow() != null) {\n'
      '            enterPasswordDialog.getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(Color.TRANSPARENT));\n'
      '            enterPasswordDialog.getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE);\n'
      '        }\n'
      '        dialogEnterPasswordBinding.password.requestFocus();\n'
      '        dialogEnterPasswordBinding.password.setOnEditorActionListener((v, actionId, event) -> {\n'
      '            if (actionId == android.view.inputmethod.EditorInfo.IME_ACTION_DONE) {\n'
      '                checkAdministratorPassword(v);\n'
      '                return true;\n'
      '            }\n'
      '            return false;\n'
      '        });\n'))

# ---------- sair direto para o launcher do sistema ----------
edit(J + '/ui/BaseActivity.java',
     ('        startActivity(Intent.createChooser(intent, getString(R.string.select_system_launcher, getString(R.string.white_app_name))));\n',
      '        // Nardini: open the system launcher directly; the chooser only if none is found\n'
      '        try {\n'
      '            android.content.pm.ResolveInfo best = null;\n'
      '            for (android.content.pm.ResolveInfo ri : getPackageManager().queryIntentActivities(intent, 0)) {\n'
      '                if (ri.activityInfo == null) continue;\n'
      '                String p = ri.activityInfo.packageName;\n'
      '                if (p.equals(getPackageName()) || p.equals(Const.SETTINGS_PACKAGE_NAME)) continue;\n'
      '                boolean sys = (ri.activityInfo.applicationInfo.flags & android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0;\n'
      '                boolean bestSys = best != null && (best.activityInfo.applicationInfo.flags & android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0;\n'
      '                if (best == null || (sys && !bestSys)) best = ri;\n'
      '            }\n'
      '            if (best != null) {\n'
      '                Intent direct = new Intent(intent);\n'
      '                direct.setComponent(new android.content.ComponentName(best.activityInfo.packageName, best.activityInfo.name));\n'
      '                startActivity(direct);\n'
      '                return;\n'
      '            }\n'
      '        } catch (Exception e) {\n'
      '            Log.w(Const.LOG_TAG, "Failed to open the system launcher: " + e.getMessage());\n'
      '        }\n'
      '        startActivity(Intent.createChooser(intent, getString(R.string.select_system_launcher, getString(R.string.white_app_name))));\n'))

edit(R + '/values/strings.xml',
     ('<string name="app_name" translatable="false">Headwind MDM</string>',
      '<string name="app_name" translatable="false">MDM Nardini</string>'))
print('visual Nardini aplicado')
