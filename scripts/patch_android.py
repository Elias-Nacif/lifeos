"""Ajusta o projeto Android gerado por `flutter create` para o LifeOS.

Roda no GitHub Actions depois de `flutter create --platforms=android .`:
* nome do app "LifeOS";
* permissões e receptores das notificações agendadas (flutter_local_notifications);
* desugaring de Java (exigido pelo plugin de notificações);
* assinatura estável (android/key.properties), para que atualizações
  instalem por cima sem apagar os dados.
"""
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
manifest = root / 'android/app/src/main/AndroidManifest.xml'
m = manifest.read_text(encoding='utf-8')

m = re.sub(r'android:label="[^"]*"', 'android:label="LifeOS"', m, count=1)
perms = '''    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.USE_EXACT_ALARM"/>
'''
if 'POST_NOTIFICATIONS' not in m:
    m = m.replace('<application', perms + '    <application', 1)
receivers = '''        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
'''
if 'ScheduledNotificationReceiver' not in m:
    m = m.replace('</application>', receivers + '    </application>', 1)
manifest.write_text(m, encoding='utf-8')

kts = root / 'android/app/build.gradle.kts'
groovy = root / 'android/app/build.gradle'
if kts.exists():
    g = kts.read_text(encoding='utf-8')
    if 'keystoreProperties' not in g:
        g = ('import java.io.FileInputStream\nimport java.util.Properties\n\n' + g)
        g = g.replace('android {', '''val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {''', 1)
        g = re.sub(r'compileOptions \{', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', g, count=1)
        g = g.replace('    buildTypes {', '''    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {''', 1)
        g = g.replace('signingConfig = signingConfigs.getByName("debug")',
                      'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")', 1)
        g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    kts.write_text(g, encoding='utf-8')
elif groovy.exists():
    g = groovy.read_text(encoding='utf-8')
    if 'keystoreProperties' not in g:
        g = g.replace('android {', '''def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

android {''', 1)
        g = re.sub(r'compileOptions \{', 'compileOptions {\n        coreLibraryDesugaringEnabled true', g, count=1)
        g = g.replace('    buildTypes {', '''    signingConfigs {
        release {
            if (keystorePropertiesFile.exists()) {
                keyAlias keystoreProperties['keyAlias']
                keyPassword keystoreProperties['keyPassword']
                storeFile file(keystoreProperties['storeFile'])
                storePassword keystoreProperties['storePassword']
            }
        }
    }

    buildTypes {''', 1)
        g = g.replace('signingConfig = signingConfigs.debug',
                      'signingConfig = keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug', 1)
        g = g.replace('signingConfig signingConfigs.debug',
                      'signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug', 1)
        g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    groovy.write_text(g, encoding='utf-8')
else:
    sys.exit('build.gradle do app não encontrado')
print('Projeto Android ajustado.')
