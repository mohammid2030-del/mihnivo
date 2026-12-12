"""يعدّل ملفات أندرويد المولّدة: الإشعارات، desugaring، minSdk، الاسم، النسخ الاحتياطي."""
import pathlib, re

m = pathlib.Path('android/app/src/main/AndroidManifest.xml')
x = m.read_text(encoding='utf-8')
perms = ('<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n'
         '    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>\n'
         '    <uses-permission android:name="android.permission.VIBRATE"/>\n    ')
x = x.replace('<application', perms + '<application', 1)
x = x.replace('<application', '<application android:allowBackup="false" android:fullBackupContent="false"', 1)
x = re.sub(r'android:label="[^"]*"', 'android:label="مهنيفو"', x, count=1)
receivers = '''
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
    </application>'''
x = x.replace('</application>', receivers, 1)
m.write_text(x, encoding='utf-8')

kts = pathlib.Path('android/app/build.gradle.kts')
groovy = pathlib.Path('android/app/build.gradle')
if kts.exists():
    g = kts.read_text(encoding='utf-8')
    g = g.replace('minSdk = flutter.minSdkVersion', 'minSdk = 23')
    g = re.sub(r'compileOptions\s*\{', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', g, count=1)
    g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    kts.write_text(g, encoding='utf-8')
else:
    g = groovy.read_text(encoding='utf-8')
    g = g.replace('minSdkVersion flutter.minSdkVersion', 'minSdkVersion 23').replace('minSdk = flutter.minSdkVersion', 'minSdk = 23')
    g = re.sub(r'compileOptions\s*\{', 'compileOptions {\n        coreLibraryDesugaringEnabled true', g, count=1)
    g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    groovy.write_text(g, encoding='utf-8')
print(m.read_text(encoding='utf-8'))
print((kts if kts.exists() else groovy).read_text(encoding='utf-8'))
