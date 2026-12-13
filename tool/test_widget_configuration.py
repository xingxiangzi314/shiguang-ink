"""Exercise the actual Application callbacks with minimal Android platform fakes.

This verifies registration and background callback behavior without an Activity.
It does not emulate delivery or cached-process freezing on a vendor launcher.
"""
from pathlib import Path
import os
import subprocess

project = Path(__file__).resolve().parent.parent
root = project / 'build/widget-configuration-checks'
src = root / 'src'
files = {
    'android/content/Context.java': '''package android.content;
public class Context { public static final int RECEIVER_NOT_EXPORTED=4; }
''',
    'android/content/Intent.java': '''package android.content;
public class Intent {public static final String ACTION_CONFIGURATION_CHANGED="android.intent.action.CONFIGURATION_CHANGED";}
''',
    'android/content/IntentFilter.java': '''package android.content;
public class IntentFilter {public final String action;public IntentFilter(String action){this.action=action;}}
''',
    'android/content/BroadcastReceiver.java': '''package android.content;
public abstract class BroadcastReceiver {public abstract void onReceive(Context context,Intent intent);}
''',
    'android/content/res/Configuration.java': '''package android.content.res;
public class Configuration {public static final int UI_MODE_NIGHT_MASK=48;public int uiMode;}
''',
    'android/content/res/Resources.java': '''package android.content.res;
public class Resources {public final Configuration config=new Configuration();public Configuration getConfiguration(){return config;}}
''',
    'android/os/Build.java': '''package android.os;
public class Build {public static class VERSION {public static int SDK_INT;}}
''',
    'android/app/Application.java': '''package android.app;
import android.content.*;import android.content.res.*;
public class Application extends Context {
 public final Resources resources=new Resources();public BroadcastReceiver receiver;public String action;public int flags,registrations;
 public Resources getResources(){return resources;}
 public void onCreate(){}
 public void onConfigurationChanged(Configuration config){resources.config.uiMode=config.uiMode;}
 public Intent registerReceiver(BroadcastReceiver receiver,IntentFilter filter){this.receiver=receiver;action=filter.action;registrations++;return null;}
 public Intent registerReceiver(BroadcastReceiver receiver,IntentFilter filter,int flags){this.flags=flags;return registerReceiver(receiver,filter);}
}
''',
    'com/shiguang/focus/HeatmapWidget.java': '''package com.shiguang.focus;
public class HeatmapWidget {public static int updates;public static void requestUpdate(android.content.Context context){updates++;}}
''',
    'com/shiguang/focus/ConfigurationTest.java': '''package com.shiguang.focus;
import android.content.*;import android.content.res.*;
public class ConfigurationTest {
 static int checks;
 static void ok(boolean value,String label){if(!value)throw new AssertionError(label);checks++;System.out.println("PASS "+label);}
 public static void main(String[] args){
  for(int sdk:new int[]{26,30,33,36}){
   android.os.Build.VERSION.SDK_INT=sdk;HeatmapWidget.updates=0;
   FocusApplication app=new FocusApplication();app.getResources().config.uiMode=16;app.onCreate();
   ok(app.registrations==1&&Intent.ACTION_CONFIGURATION_CHANGED.equals(app.action),"runtime system configuration registration SDK "+sdk);
   ok(app.flags==(sdk>=33?Context.RECEIVER_NOT_EXPORTED:0),"receiver export compatibility SDK "+sdk);
   Configuration dark=new Configuration();dark.uiMode=32;app.onConfigurationChanged(dark);
   ok(HeatmapWidget.updates==1,"Application night callback refreshes without an Activity SDK "+sdk);
   app.receiver.onReceive(app,new Intent());
   ok(HeatmapWidget.updates==1,"duplicate configuration sources are coalesced SDK "+sdk);
   app.getResources().config.uiMode=16;app.receiver.onReceive(app,new Intent());
   ok(HeatmapWidget.updates==2,"runtime receiver handles the return to day mode SDK "+sdk);
   Configuration sameNight=new Configuration();sameNight.uiMode=17;app.onConfigurationChanged(sameNight);
   ok(HeatmapWidget.updates==2,"unrelated configuration does not rebuild widget SDK "+sdk);
  }
  System.out.println("ALL "+checks+" WIDGET CONFIGURATION CHECKS PASSED");
 }
}
''',
}
for name, code in files.items():
    path = src / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(code, encoding='utf-8')
actual = project / 'android/app/src/main/java/com/shiguang/focus/FocusApplication.java'
(src / 'com/shiguang/focus/FocusApplication.java').write_bytes(actual.read_bytes())
classes = root / 'classes'
classes.mkdir(exist_ok=True)
java = Path(os.environ.get('JAVA_HOME', 'C:/Program Files/Java/jdk-17')) / 'bin'
subprocess.run([str(java / 'javac.exe'), '-encoding', 'UTF-8', '-d', str(classes), *map(str, src.rglob('*.java'))], check=True)
subprocess.run([str(java / 'java.exe'), '-classpath', str(classes), 'com.shiguang.focus.ConfigurationTest'], check=True, timeout=30)
