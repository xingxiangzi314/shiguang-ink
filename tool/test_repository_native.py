from pathlib import Path
import subprocess
import os

project=Path(__file__).resolve().parent.parent
root=project/'build/repository-checks'
src=root/'src'
files={
'com/shiguang/focus/HeatmapWidget.java': 'package com.shiguang.focus; public class HeatmapWidget { public static int updates; public static void requestUpdate(android.content.Context context){updates++;} }',
'android/content/Context.java': '''package android.content;
public class Context {
 public static final int MODE_PRIVATE=0;
 private final SharedPreferences prefs=new SharedPreferences(), progress=new SharedPreferences();
 public Context getApplicationContext(){return this;}
 public SharedPreferences getSharedPreferences(String name,int mode){return "focus_progress".equals(name)?progress:prefs;}
 public Object getContentResolver(){return null;}
}''',
'android/content/SharedPreferences.java': '''package android.content;
public class SharedPreferences {
 private final java.util.Map<String,String> stored=new java.util.HashMap<>();
 public boolean failNextCommit;
 public java.util.Map<String,String> getAll(){return new java.util.HashMap<>(stored);}
 public String getString(String key,String fallback){return stored.getOrDefault(key,fallback);}
 public Editor edit(){return new Editor();}
 public class Editor { private String key,value; public Editor putString(String k,String v){key=k;value=v;return this;}public boolean commit(){if(failNextCommit){failNextCommit=false;return false;}stored.put(key,value);return true;} }
}''',
'android/os/SystemClock.java': '''package android.os;
public class SystemClock { public static long value=1000000; public static long elapsedRealtime(){return value;} }''',
'android/provider/Settings.java': '''package android.provider;
public class Settings {public static class Global {public static int boot=1;public static int getInt(Object resolver,String key,int fallback){return boot;}}}''',
'android/util/Log.java': '''package android.util;public class Log {public static int e(String t,String m,Throwable e){e.printStackTrace();return 0;}}''',
'com/shiguang/focus/TestClock.java': '''package com.shiguang.focus;
public class TestClock {public static long now=1792713600000L;public static long now(){return now;}public static void advance(long ms){now+=ms;android.os.SystemClock.value+=ms;}}''',
'com/shiguang/focus/RepositoryTest.java': r'''package com.shiguang.focus;
import org.json.*;import android.content.Context;
public class RepositoryTest {
 static int checks=0;
 static void ok(boolean b,String label){if(!b)throw new AssertionError(label);checks++;System.out.println("PASS "+label);}
 static JSONObject command(Repository r,String c,String p)throws Exception {JSONObject result=new JSONObject(r.command(c,new JSONObject(p)));if(result.has("error"))throw new AssertionError(result);return result;}
 static JSONObject snapshot(Repository r)throws Exception{return new JSONObject(r.snapshot());}
 static void fresh()throws Exception{java.lang.reflect.Field f=Repository.class.getDeclaredField("instance");f.setAccessible(true);f.set(null,null);}
 public static void main(String[]args)throws Exception {
  fresh();Context context=new Context();Repository r=Repository.get(context);
  ok(snapshot(r).getJSONArray("tasks").length()==3,"initial tasks; no fabricated records");
  JSONObject s=command(r,"saveTask","{\"title\":\"Algorithm <practice>\",\"color\":\"#087dff\",\"icon\":\"code\",\"mode\":\"down\",\"minutes\":1}");String id=s.getString("selectedTaskId");
  ok(s.getJSONArray("tasks").length()==4,"create task");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(20000);ok(r.elapsed()==20000,"countdown elapsed uses monotonic time");
  command(r,"pause","{}");TestClock.advance(10000);ok(r.elapsed()==20000,"pause excludes break");
  command(r,"resume","{}");TestClock.advance(45000);r.tick();s=snapshot(r);
  JSONObject record=s.getJSONArray("sessions").getJSONObject(0);
  ok(r.active()==null&&record.getLong("durationMs")==60000,"countdown auto completes and clamps overshoot");
  ok(record.getJSONArray("segments").length()==2&&record.getLong("endAt")-record.getLong("startAt")==70000,"two focus intervals preserve paused gap");
  ok(r.consumeCompletion()&&!r.consumeCompletion(),"completion event delivered once");
  command(r,"taskMode","{\"mode\":\"up\"}");command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(65000);command(r,"finish","{}");
  ok(snapshot(r).getJSONArray("sessions").getJSONObject(1).getLong("durationMs")==65000,"stopwatch manual finish");
  int count=snapshot(r).getJSONArray("sessions").length();command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(500);command(r,"finish","{}");ok(snapshot(r).getJSONArray("sessions").length()==count,"subsecond focus not counted");
  command(r,"start","{\"goal\":\"Practice\"}");String denied=r.command("start",new JSONObject("{\"id\":\"read\"}"));ok(new JSONObject(denied).has("error"),"simultaneous tasks rejected");
  denied=r.command("doneTask",new JSONObject().put("id",id));ok(new JSONObject(denied).has("error"),"active task cannot be completed");
  command(r,"discard","{}");String data=r.backup();JSONObject validated=Repository.validatedBackup(new JSONObject(data));
  ok(validated.getJSONArray("sessions").length()==2&&validated.isNull("active"),"backup round trip");
  JSONObject bad=new JSONObject(data);bad.getJSONArray("sessions").getJSONObject(0).put("durationMs",999999);
  denied=r.command("restore",new JSONObject().put("data",bad));ok(new JSONObject(denied).has("error")&&snapshot(r).getJSONArray("sessions").length()==2,"invalid backup cannot overwrite current data");
  command(r,"deleteTask",new JSONObject().put("id",id).toString());ok(snapshot(r).getJSONArray("sessions").length()==2,"deleting task retains historical sessions");
  command(r,"restore",new JSONObject().put("data",validated).toString());ok(snapshot(r).getJSONArray("tasks").length()==4,"valid restore replaces full data");
  command(r,"setting","{\"key\":\"goal\",\"value\":90}");fresh();r=Repository.get(context);ok(r.settings().getInt("goal")==90&&snapshot(r).getJSONArray("sessions").length()==2,"persistent settings and sessions survive process reload");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(40000);r.tick();android.provider.Settings.Global.boot++;
  fresh();r=Repository.get(context);ok(r.active()!=null&&!r.active().getBoolean("running")&&r.elapsed()==40000,"device reboot pauses at last checkpoint");
  command(r,"discard","{}");command(r,"select","{\"id\":\"read\"}");command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(86405000);r.tick();ok(r.active()==null&&snapshot(r).getJSONArray("sessions").getJSONObject(2).getLong("durationMs")==86400000,"stopwatch safety limit at 24 hours");
  command(r,"saveTask","{\"title\":\"=SUM(A1)\",\"color\":\"#087dff\",\"icon\":\"book\",\"mode\":\"up\",\"minutes\":25}");command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(60000);command(r,"finish","{}");ok(r.csv().contains("\"'=SUM(A1)\""),"CSV escapes spreadsheet formulas");
  command(r,"reset","{}");ok(snapshot(r).getJSONArray("sessions").length()==0&&snapshot(r).getJSONArray("tasks").length()==3,"reset to clean initial state");
  for(String mode:new String[]{"up","down"}) {
   command(r,"taskMode",new JSONObject().put("mode",mode).toString());
   for(long ms:new long[]{0,9999,10000,10001}) {
    int before=snapshot(r).getJSONArray("sessions").length();command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(ms);command(r,"finish","{}");
    ok(snapshot(r).getJSONArray("sessions").length()==before+(ms>10000?1:0),mode+" threshold at "+ms+"ms");
   }
  }
  int beforePause=snapshot(r).getJSONArray("sessions").length();
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(5000);command(r,"pause","{}");TestClock.advance(60000);command(r,"resume","{}");TestClock.advance(5000);command(r,"finish","{}");
  ok(snapshot(r).getJSONArray("sessions").length()==beforePause,"threshold excludes paused time: 10s focus plus 60s pause is not counted");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(10001);command(r,"pause","{}");TestClock.advance(60000);command(r,"finish","{}");
  ok(snapshot(r).getJSONArray("sessions").getJSONObject(beforePause).getLong("durationMs")==10001,"paused finish saves over-10s effective focus only");
  JSONObject legacy=snapshot(r);long begin=TestClock.now()-60000;
  legacy.getJSONArray("sessions").put(new JSONObject().put("id","legacy-short").put("taskId","learn").put("title","Legacy").put("color","#087dff").put("mode","up").put("startAt",begin).put("endAt",begin+5000).put("durationMs",5000).put("segments",new JSONArray().put(new JSONObject().put("start",begin).put("end",begin+5000))));
  ok(Repository.validatedBackup(legacy).getJSONArray("sessions").length()==legacy.getJSONArray("sessions").length(),"legacy short records remain importable");

  ok(r.settings().getBoolean("hapticsEnabled"),"new and reset settings enable haptics");
  ok(!r.settings().getBoolean("promptFocusGoal"),"ordinary goal prompt defaults to off");
  command(r,"setting","{\"key\":\"promptFocusGoal\",\"value\":true}");
  command(r,"setting","{\"key\":\"hapticsEnabled\",\"value\":false}");fresh();r=Repository.get(context);
  ok(!r.settings().getBoolean("hapticsEnabled"),"haptics preference survives process reload");
  ok(r.settings().getBoolean("promptFocusGoal"),"ordinary goal prompt survives process reload");
  JSONObject exported=snapshot(r);
  ok(Repository.validatedBackup(exported).getJSONObject("settings").getBoolean("promptFocusGoal"),"backup restores enabled ordinary goal prompt");
  ok(new JSONObject(r.command("setting",new JSONObject().put("key","promptFocusGoal").put("value","true"))).has("error")&&r.settings().getBoolean("promptFocusGoal"),"goal prompt rejects non-boolean settings");
  ok(!Repository.validatedBackup(exported).getJSONObject("settings").getBoolean("hapticsEnabled"),"backup round trip preserves haptics preference");
  JSONObject oldBackup=new JSONObject(exported.toString());oldBackup.getJSONObject("settings").remove("hapticsEnabled");oldBackup.getJSONObject("settings").remove("promptFocusGoal");
  ok(Repository.validatedBackup(oldBackup).getJSONObject("settings").getBoolean("hapticsEnabled"),"old backups default to enabled haptics");
  ok(!Repository.validatedBackup(oldBackup).getJSONObject("settings").getBoolean("promptFocusGoal"),"old backups default the goal prompt to off");
  for(Object invalid:new Object[]{0,101,35.5,"60"}){
   String failed=r.command("setting",new JSONObject().put("key","hapticsEnabled").put("value",invalid));
   ok(new JSONObject(failed).has("error")&&!r.settings().getBoolean("hapticsEnabled"),"invalid haptics setting rejected atomically: "+invalid);
   JSONObject badStrength=new JSONObject(exported.toString());badStrength.getJSONObject("settings").put("hapticStrength",invalid);
   ok(!Repository.validatedBackup(badStrength).getJSONObject("settings").has("hapticStrength"),"discard obsolete hapticStrength: "+invalid);
  }
  int oldCount=oldBackup.getJSONArray("sessions").length();
  context.getSharedPreferences("focus",0).edit().putString("state",oldBackup.toString()).commit();fresh();r=Repository.get(context);
  ok(r.settings().getBoolean("hapticsEnabled")&&snapshot(r).getJSONArray("sessions").length()==oldCount,"old installation migration preserves records");
  ok(!r.settings().getBoolean("promptFocusGoal"),"old installation gains an off goal prompt without losing records");
  command(r,"setting","{\"key\":\"promptFocusGoal\",\"value\":true}");
  command(r,"reset","{}");ok(r.settings().getBoolean("hapticsEnabled"),"reset enables haptics");
  ok(!r.settings().getBoolean("promptFocusGoal"),"reset turns the ordinary goal prompt off");

  HeatmapWidget.updates=0;
  long initialWidgetRevision=r.widgetDataRevision();
  command(r,"setting","{\"key\":\"theme\",\"value\":\"dark\"}");ok(HeatmapWidget.updates==1,"theme change refreshes widget");
  ok(r.widgetDataRevision()==initialWidgetRevision&&r.widgetTheme().equals("dark"),"theme-only update retains cached month data and exposes current theme");
  command(r,"setting","{\"key\":\"goal\",\"value\":60}");ok(HeatmapWidget.updates==1,"unrelated preference does not rebuild widget");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(1600000);
  JSONObject widget=new JSONObject(r.widgetSnapshot());
  ok(r.active()!=null&&widget.getJSONArray("sessions").length()==0&&!widget.has("tasks")&&widget.getString("theme").equals("dark"),"widget snapshot is passive and excludes task data");
  int widgetBefore=HeatmapWidget.updates;r.tick();ok(r.active()==null&&HeatmapWidget.updates==widgetBefore+1,"automatic countdown completion refreshes widget");
  ok(r.widgetDataRevision()>initialWidgetRevision&&new JSONObject(r.widgetSnapshot()).getJSONArray("sessions").length()==1,"automatic completion invalidates cached totals");
  long beforeWidgetData=r.widgetDataRevision();
  String widgetRecord=snapshot(r).getJSONArray("sessions").getJSONObject(0).getString("id");widgetBefore=HeatmapWidget.updates;
  command(r,"deleteSession",new JSONObject().put("id",widgetRecord).toString());ok(HeatmapWidget.updates==widgetBefore+1,"deleting record refreshes widget");
  ok(r.widgetDataRevision()>beforeWidgetData&&new JSONObject(r.widgetSnapshot()).getJSONArray("sessions").length()==0,"deletion invalidates cached totals");beforeWidgetData=r.widgetDataRevision();
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(20000);widgetBefore=HeatmapWidget.updates;command(r,"finish","{}");ok(HeatmapWidget.updates==widgetBefore+1,"manual finish refreshes widget");
  ok(r.widgetDataRevision()>beforeWidgetData,"manual completion invalidates cached totals");beforeWidgetData=r.widgetDataRevision();
  JSONObject widgetBackup=new JSONObject(r.backup());widgetBefore=HeatmapWidget.updates;command(r,"restore",new JSONObject().put("data",widgetBackup).toString());ok(HeatmapWidget.updates==widgetBefore+1,"restore refreshes widget");
  ok(r.widgetDataRevision()>beforeWidgetData,"restore invalidates cached totals");beforeWidgetData=r.widgetDataRevision();
  widgetBefore=HeatmapWidget.updates;command(r,"reset","{}");ok(HeatmapWidget.updates==widgetBefore+1,"reset refreshes widget");
  ok(r.widgetDataRevision()>beforeWidgetData,"reset invalidates cached totals");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(20000);command(r,"finish","{}");
  java.util.TimeZone previousZone=java.util.TimeZone.getDefault();
  try {
    java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone("UTC"));String utcCsv=r.csv();
    java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone("America/New_York"));String foreignCsv=r.csv();
    ok(utcCsv.equals(foreignCsv),"CSV timestamps ignore device timezone");
    java.text.SimpleDateFormat beijingFormat=new java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss",java.util.Locale.CHINA);beijingFormat.setTimeZone(java.util.TimeZone.getTimeZone("GMT+08:00"));
    ok(utcCsv.contains(beijingFormat.format(new java.util.Date(TestClock.now()-20000))),"CSV timestamps use fixed Beijing time");
  } finally {java.util.TimeZone.setDefault(previousZone);}
  command(r,"reset","{}");command(r,"taskMode","{\"mode\":\"up\"}");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(1200000);command(r,"pause","{}");TestClock.advance(600000);command(r,"resume","{}");TestClock.advance(1800000);command(r,"finish","{}");
  JSONObject originalRecord=snapshot(r).getJSONArray("sessions").getJSONObject(0);
  String editId=originalRecord.getString("id");long oldStart=originalRecord.getLong("startAt"),oldEnd=originalRecord.getLong("endAt");
  JSONObject editParams=new JSONObject().put("id",editId).put("taskId","read").put("startAt",oldStart).put("endAt",oldEnd);
  long editRevision=r.widgetDataRevision();int editUpdates=HeatmapWidget.updates;
  JSONObject edited=command(r,"editSession",editParams.toString()).getJSONArray("sessions").getJSONObject(0);
  ok(edited.getLong("durationMs")==3000000&&edited.getJSONArray("segments").toString().equals(originalRecord.getJSONArray("segments").toString()),"task-only editing preserves effective time and all paused segments");
  ok(edited.getString("taskId").equals("read")&&edited.getString("title").equals(snapshot(r).getJSONArray("tasks").getJSONObject(1).getString("title")),"reassigning a record takes the chosen task snapshot");
  ok(edited.getString("id").equals(editId)&&edited.getString("mode").equals("up")&&snapshot(r).getJSONArray("sessions").length()==1,"editing retains record identity, original timing mode and count");
  ok(r.widgetDataRevision()>editRevision&&HeatmapWidget.updates==editUpdates+1,"editing invalidates widget statistics and requests a refresh");
  long newStart=TestClock.now()-7200000,newEnd=TestClock.now()-1800000;
  editParams.put("startAt",newStart).put("endAt",newEnd);
  edited=command(r,"editSession",editParams.toString()).getJSONArray("sessions").getJSONObject(0);
  ok(edited.getLong("durationMs")==5400000&&edited.getJSONArray("segments").length()==1,"time editing rebuilds a consistent effective interval");
  JSONObject interval=edited.getJSONArray("segments").getJSONObject(0);
  ok(interval.getLong("start")==newStart&&interval.getLong("end")==newEnd&&edited.getLong("startAt")==newStart&&edited.getLong("endAt")==newEnd,"edited boundaries match the stored focus interval");
  ok(Repository.validatedBackup(new JSONObject(r.backup())).getJSONArray("sessions").getJSONObject(0).getLong("durationMs")==5400000,"edited record remains compatible with backup restore");
  for(long[] invalid:new long[][]{{newStart,newStart},{newStart,newStart-1},{newStart,newStart+10000},{newStart,newStart+86400001},{TestClock.now()-1000,TestClock.now()+60000}}){
    JSONObject invalidEdit=new JSONObject(editParams.toString()).put("startAt",invalid[0]).put("endAt",invalid[1]);
    String unchanged=r.backup();
    ok(new JSONObject(r.command("editSession",invalidEdit)).has("error")&&r.backup().equals(unchanged),"invalid edit leaves the original record untouched: "+invalid[1]);
  }
  JSONObject missingTask=new JSONObject(editParams.toString()).put("taskId","missing-task");String unchanged=r.backup();
  ok(new JSONObject(r.command("editSession",missingTask)).has("error")&&r.backup().equals(unchanged),"missing target task cannot overwrite a record");
  JSONObject fractional=new JSONObject(editParams.toString()).put("startAt",newStart+0.5);
  ok(new JSONObject(r.command("editSession",fractional)).has("error")&&r.backup().equals(unchanged),"fractional timestamps are rejected before mutation");
  command(r,"deleteTask","{\"id\":\"read\"}");
  edited=command(r,"editSession",editParams.toString()).getJSONArray("sessions").getJSONObject(0);
  ok(edited.getString("taskId").equals("read"),"an unchanged deleted task snapshot is retained while editing time");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(20000);
  command(r,"editSession",new JSONObject(editParams.toString()).put("taskId","learn").toString());
  ok(r.active()!=null&&r.elapsed()==20000,"editing history does not reset an active focus timer");command(r,"discard","{}");
  String persisted=r.backup();fresh();r=Repository.get(context);
  ok(r.backup().equals(persisted),"edited history survives process reload");
  ok(new JSONObject(r.command("editSession",new JSONObject(editParams.toString()).put("id","missing-record"))).has("error"),"missing record is rejected");
  command(r,"reset","{}");
  JSONObject manualParams=new JSONObject().put("taskId","read").put("startAt",TestClock.now()-7200000).put("endAt",TestClock.now()-3600000);
  long manualRevision=r.widgetDataRevision();int manualUpdates=HeatmapWidget.updates;
  JSONObject added=command(r,"addSession",manualParams.toString()).getJSONArray("sessions").getJSONObject(0);
  ok(added.getLong("durationMs")==3600000&&added.getJSONArray("segments").length()==1,"missed focus adds one complete effective interval");
  ok(added.getString("taskId").equals("read")&&added.getString("title").equals(snapshot(r).getJSONArray("tasks").getJSONObject(1).getString("title"))&&added.getString("mode").equals("up"),"missed focus stores selected task title, color and mode snapshot");
  ok(added.getJSONArray("segments").getJSONObject(0).getLong("start")==manualParams.getLong("startAt")&&added.getLong("endAt")==manualParams.getLong("endAt"),"missed focus preserves the supplied timestamps");
  ok(r.widgetDataRevision()==manualRevision+1&&HeatmapWidget.updates==manualUpdates+1,"missed focus invalidates month statistics and refreshes the widget");
  ok(Repository.validatedBackup(new JSONObject(r.backup())).getJSONArray("sessions").getJSONObject(0).getLong("durationMs")==3600000,"manually added focus round trips through existing backups");
  for(long[] invalid:new long[][]{{TestClock.now()-5000,TestClock.now()},{TestClock.now()-10000,TestClock.now()},{TestClock.now(),TestClock.now()-1},{TestClock.now()-86400001,TestClock.now()},{TestClock.now()-60000,TestClock.now()+60000}}){
    String unchangedManual=r.backup();long unchangedRevision=r.widgetDataRevision();int unchangedUpdates=HeatmapWidget.updates;
    JSONObject badManual=new JSONObject(manualParams.toString()).put("startAt",invalid[0]).put("endAt",invalid[1]);
    ok(new JSONObject(r.command("addSession",badManual)).has("error")&&r.backup().equals(unchangedManual)&&r.widgetDataRevision()==unchangedRevision&&HeatmapWidget.updates==unchangedUpdates,"invalid missed interval cannot mutate records or publish a widget update: "+invalid[1]);
  }
  for(Object invalid:new Object[]{-1,TestClock.now()-7200000+0.5,"123"}){
    String unchangedManual=r.backup();
    ok(new JSONObject(r.command("addSession",new JSONObject(manualParams.toString()).put("startAt",invalid))).has("error")&&r.backup().equals(unchangedManual),"invalid missed timestamp rejected: "+invalid);
  }
  String unchangedManual=r.backup();
  ok(new JSONObject(r.command("addSession",new JSONObject(manualParams.toString()).put("taskId","missing-task"))).has("error")&&r.backup().equals(unchangedManual),"missing manual task cannot create an orphan record");
  command(r,"doneTask","{\"id\":\"read\"}");
  JSONObject secondAdded=command(r,"addSession",manualParams.toString()).getJSONArray("sessions").getJSONObject(1);
  ok(!secondAdded.getString("id").equals(added.getString("id")),"missed focus can refer to completed tasks and receives a unique record id");
  command(r,"start","{\"goal\":\"Practice\"}");TestClock.advance(20000);String activeBefore=r.active().toString();
  command(r,"addSession",new JSONObject(manualParams.toString()).put("taskId","learn").toString());
  ok(r.active().toString().equals(activeBefore)&&r.elapsed()==20000,"adding historical focus leaves the active timer untouched");
  command(r,"discard","{}");String persistedManual=r.backup();fresh();r=Repository.get(context);
  ok(r.backup().equals(persistedManual)&&snapshot(r).getJSONArray("sessions").length()==3,"missed focus survives a process reload with existing history");
  command(r,"reset","{}");
  String idleBefore=r.backup();
  for(JSONObject invalidGoal:new JSONObject[]{new JSONObject().put("goal",42),new JSONObject().put("goal",JSONObject.NULL),new JSONObject().put("goal","x".repeat(201))}){
    ok(new JSONObject(r.command("start",invalidGoal)).has("error")&&r.active()==null&&r.backup().equals(idleBefore),"malformed start goal leaves timer idle: "+invalidGoal);
  }
  ok(new JSONObject(r.command("resume",new JSONObject())).has("error")&&r.active()==null,"stale notification Continue cannot create a goal-less round");
  command(r,"start",new JSONObject().put("id","learn").put("goal","  Finish chapter 3  ").toString());
  ok(r.active().getString("goal").equals("Finish chapter 3"),"new round trims and stores its specific goal");
  String activeWithGoal=r.active().toString();
  ok(new JSONObject(r.command("start",new JSONObject().put("goal","Replacement"))).has("error")&&r.active().toString().equals(activeWithGoal),"duplicate start cannot overwrite a running goal");
  TestClock.advance(15000);command(r,"pause","{}");fresh();r=Repository.get(context);
  ok(r.active().getString("goal").equals("Finish chapter 3")&&!r.active().getBoolean("running"),"goal survives process reload while paused");
  ok(new JSONObject(r.command("resume",new JSONObject().put("id","read"))).has("error")&&!r.active().getBoolean("running"),"resume rejects a different task");
  command(r,"resume","{}");TestClock.advance(12000);command(r,"finish","{}");
  JSONObject goalRecord=snapshot(r).getJSONArray("sessions").getJSONObject(0);
  ok(goalRecord.getString("goal").equals("Finish chapter 3")&&goalRecord.getLong("durationMs")==27000&&goalRecord.getJSONArray("segments").length()==2,"finished history preserves the goal and excludes the paused gap");
  command(r,"start","{}");ok(r.active().getString("goal").isEmpty(),"ordinary start may omit the goal without reusing the previous goal");
  command(r,"discard","{}");
  command(r,"start",new JSONObject().put("goal","Read ten pages").toString());TestClock.advance(1600000);r.tick();
  ok(snapshot(r).getJSONArray("sessions").getJSONObject(1).getString("goal").equals("Read ten pages"),"automatic countdown completion retains its new goal");
  JSONObject goalBackup=new JSONObject(r.backup());
  ok(Repository.validatedBackup(goalBackup).getJSONArray("sessions").getJSONObject(0).getString("goal").equals("Finish chapter 3"),"backup validation preserves goal metadata");
  JSONObject legacyGoals=new JSONObject(goalBackup.toString());
  for(int i=0;i<legacyGoals.getJSONArray("sessions").length();i++)legacyGoals.getJSONArray("sessions").getJSONObject(i).remove("goal");
  ok(Repository.validatedBackup(legacyGoals).getJSONArray("sessions").getJSONObject(0).getString("goal").isEmpty(),"legacy backups without goals remain importable");
  for(Object badGoal:new Object[]{42,JSONObject.NULL,"x".repeat(201)}){
    JSONObject malformed=new JSONObject(goalBackup.toString());malformed.getJSONArray("sessions").getJSONObject(0).put("goal",badGoal);String beforeBad=r.backup();
    ok(new JSONObject(r.command("restore",new JSONObject().put("data",malformed))).has("error")&&r.backup().equals(beforeBad),"malformed goal backup cannot overwrite history: "+badGoal);
  }
  JSONObject goalEdit=new JSONObject().put("id",goalRecord.getString("id")).put("taskId","read").put("goal","  Review mistakes  ").put("startAt",goalRecord.getLong("startAt")).put("endAt",goalRecord.getLong("endAt"));
  JSONObject goalEdited=command(r,"editSession",goalEdit.toString()).getJSONArray("sessions").getJSONObject(0);
  ok(goalEdited.getString("goal").equals("Review mistakes")&&goalEdited.getString("taskId").equals("read")&&goalEdited.getJSONArray("segments").toString().equals(goalRecord.getJSONArray("segments").toString()),"editing goal and category preserves effective intervals");
  JSONObject onlyTask=new JSONObject(goalEdit.toString());onlyTask.remove("goal");onlyTask.put("taskId","learn");
  ok(command(r,"editSession",onlyTask.toString()).getJSONArray("sessions").getJSONObject(0).getString("goal").equals("Review mistakes"),"older task/time editors do not erase an existing goal");
  String validGoalHistory=r.backup();
  ok(new JSONObject(r.command("editSession",new JSONObject(goalEdit.toString()).put("goal","x".repeat(201)))).has("error")&&r.backup().equals(validGoalHistory),"overlong edited goal is rejected before mutation");
  JSONObject goalManual=new JSONObject().put("taskId","read").put("goal","=SUM(A1)\nQuote: \"goal\"").put("startAt",TestClock.now()-60000).put("endAt",TestClock.now());
  command(r,"addSession",goalManual.toString());
  ok(snapshot(r).getJSONArray("sessions").getJSONObject(2).getString("goal").equals(goalManual.getString("goal")),"manual records retain their specific goal");
  ok(r.csv().startsWith("\uFEFF\u4efb\u52a1\u76ee\u6807,")&&r.csv().contains("\"'=SUM(A1)\nQuote: \"\"goal\"\"\""),"CSV exports goal first and escapes multiline formulas and quotes");
  String goalPersisted=r.backup();fresh();r=Repository.get(context);
  ok(r.backup().equals(goalPersisted),"saved goals survive a full repository reload");

  ok(new JSONObject(r.command("setting",new JSONObject().put("key","theme").put("value","light|dark"))).has("error")&&r.backup().equals(goalPersisted),"multiple theme values cannot mutate current settings");
  ok(new JSONObject(r.command("saveTask",new JSONObject().put("title","Invalid icon").put("color","#087dff").put("icon","book|read").put("mode","up").put("minutes",25))).has("error"),"multiple icon values cannot be stored as one icon");

  fresh();Context fullDisk=new Context();r=Repository.get(fullDisk);
  command(r,"start",new JSONObject().put("goal"," \t\u3000 ").toString());
  ok(r.active().getString("goal").isEmpty(),"ordinary start normalizes whitespace to no goal");
  TestClock.advance(1500000);
  fullDisk.getSharedPreferences("focus",0).failNextCommit=true;
  long revision=r.widgetDataRevision();
  r.tick();
  ok(r.active()!=null&&!r.consumeCompletion()&&r.widgetDataRevision()==revision&&new JSONObject(r.backup()).getJSONArray("sessions").length()==0,"failed automatic save keeps the timer and suppresses completion");
  r.tick();
  JSONArray saved=snapshot(r).getJSONArray("sessions");
  ok(r.active()==null&&saved.length()==1&&saved.getJSONObject(0).getString("goal").isEmpty()&&r.consumeCompletion()&&!r.consumeCompletion(),"retry saves the goal-less record and reports completion exactly once");
  fresh();Context restored=new Context();r=Repository.get(restored);
  command(r,"start","{}");
  long due=r.deadlineElapsed();
  TestClock.advance(12001);r.checkpoint();
  TestClock.advance(30001);fresh();r=Repository.get(restored);
  ok(r.elapsed()==42002 && r.deadlineElapsed()==due,"running countdown restores elapsed time and its original deadline after process death");
  command(r,"pause","{}");
  TestClock.advance(1800000);fresh();r=Repository.get(restored);r.tick();
  ok(r.elapsed()==42002 && r.deadlineElapsed()==0,"stale alarm and a long process outage cannot advance a paused timer");
  command(r,"resume","{}");
  ok(r.deadlineElapsed()==due+1800000,"resume moves deadline only by the pause duration");
  TestClock.advance(1900000);fresh();r=Repository.get(restored);r.tick();r.tick();
  JSONObject recovered=snapshot(r).getJSONArray("sessions").getJSONObject(0);
  ok(recovered.getLong("durationMs")==1500000 && recovered.getLong("endAt")-recovered.getLong("startAt")==3300000
    && recovered.getJSONArray("segments").length()==2 && r.deadlineElapsed()==0,
    "late delivery saves only time before deadline, preserving the paused gap");
  fresh();r=Repository.get(restored);r.tick();
  ok(snapshot(r).getJSONArray("sessions").length()==1,"replayed alarm after restart never duplicates the record");
  command(r,"select",new JSONObject().put("id","read").toString());command(r,"start","{}");
  TestClock.advance(71005);TestClock.now+=3600000;fresh();r=Repository.get(restored);
  ok(r.elapsed()==71005 && r.active().getBoolean("running"),"stopwatch survives process loss and wall clock changes");
  TestClock.now-=3600000;command(r,"discard","{}");
  android.provider.Settings.Global.boot=-1;
  command(r,"start","{}");TestClock.advance(4567);r.checkpoint();android.os.SystemClock.value=1500;
  fresh();r=Repository.get(restored);
  ok(r.elapsed()==4567 && !r.active().getBoolean("running"),"missing boot counter and reset uptime restore last background checkpoint paused");
  fresh();
  Context broken=new Context();
  android.content.SharedPreferences storage=broken.getSharedPreferences("focus",0);
  String recovery=Repository.get(new Context()).backup();
  for(String raw:new String[]{"{damaged", "{\"schemaVersion\":2}", "{\"schemaVersion\":1}"}) {
   storage.edit().putString("state",raw).commit();
   fresh();r=Repository.get(broken);
   ok(new JSONObject(r.command("snapshot",new JSONObject())).has("error"),"unreadable states open recovery");
   ok(new JSONObject(r.command("setting",new JSONObject().put("key","theme").put("value","dark"))).has("error")
     && raw.equals(storage.getString("state","")) && raw.equals(r.backup()),"raw data retained and exportable");
   command(r,"restore",new JSONObject().put("data",new JSONObject(recovery)).toString());
   ok(raw.equals(storage.getString("recovery","")),"explicit restore keeps recovery copy");
  }
  storage.edit().putString("state","broken").commit();
  fresh();r=Repository.get(broken);
  storage.edit().putString("state",recovery).commit();
  ok(new JSONObject(r.command("snapshot",new JSONObject())).has("tasks"),"retry reloads repaired storage without restarting");
  fresh();Context timing=new Context();r=Repository.get(timing);
  command(r,"start","{\"id\":\"read\"}");
  String originalRound=r.active().getString("roundId");
  String beforeProgress=timing.getSharedPreferences("focus",0).getString("state","");
  TestClock.advance(40000);r.checkpoint();
  ok(beforeProgress.equals(timing.getSharedPreferences("focus",0).getString("state","")),"checkpoint skips full history write");
  command(r,"pause","{}");
  TestClock.now-=300000;
  command(r,"resume","{}");TestClock.advance(20000);command(r,"finish","{}");
  JSONObject clockRecord=Repository.validatedBackup(new JSONObject(r.backup())).getJSONArray("sessions").getJSONObject(0);
  ok(clockRecord.getLong("durationMs")==60000 && clockRecord.getLong("endAt")<=TestClock.now(),"wall rollback preserves time and yields restorable intervals");
  command(r,"start","{\"id\":\"read\"}");
  for(String action:new String[]{"pause","finish","resume"}) {
   ok(new JSONObject(r.notificationCommand(action,originalRound)).has("error") && r.active().getBoolean("running"),"reject stale notification "+action);
  }
  ok(new JSONObject(r.notificationCommand("finish",null)).has("error"),"reject legacy action without round");
  String currentRound=r.active().getString("roundId");
  fresh();r=Repository.get(timing);
  ok(!new JSONObject(r.notificationCommand("pause",currentRound)).has("error") && !r.active().getBoolean("running"),"current notification survives process restart");
  JSONObject booking=new JSONObject().put("ctdp",Ctdp.defaults(TestClock.now()).put("enabled",true).put("reservationEnabled",true).put("reservationMinutes",15));
  Ctdp.reserve(booking,new JSONObject().put("id","learn").put("title","Audit"),TestClock.now(),86400000L,-1);
  ok(Ctdp.remaining(booking,TestClock.now()+1200000,1000,-1)==0,"unknown boot count never reuses stale uptime");
  ok(Ctdp.remaining(booking,TestClock.now()+60000,1000,-1)==840000,"unknown boot count preserves remaining wall time");
  System.out.println("ALL "+checks+" NATIVE REPOSITORY CHECKS PASSED");
 }
}'''
}
for name,code in files.items():
    p=src/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(code,encoding='utf-8')
repo=(project/'android/app/src/main/java/com/shiguang/focus/Repository.java').read_text(encoding='utf-8')
(src/'com/shiguang/focus/Ctdp.java').write_text((project/'android/app/src/main/java/com/shiguang/focus/Ctdp.java').read_text(encoding='utf-8'),encoding='utf-8')
# Instrument only the platform wall clock; all repository behavior is the actual app source.
(src/'com/shiguang/focus/Repository.java').write_text(repo.replace('System.currentTimeMillis()','TestClock.now()'),encoding='utf-8')
classes=root/'classes';classes.mkdir(parents=True,exist_ok=True)
java=Path(os.environ.get('JAVA_HOME','C:/Program Files/Java/jdk-17'))/'bin'
jar=Path(os.environ.get('JSON_JAR',str(project.parent.parent/'work/json.jar'))).resolve()
subprocess.run([str(java/'javac.exe'),'-encoding','UTF-8','-classpath',str(jar),'-d',str(classes),*[str(p) for p in src.rglob('*.java')]],check=True)
result=subprocess.run([str(java/'java.exe'),'-Dfile.encoding=UTF-8','-classpath',str(classes)+';'+str(jar),'com.shiguang.focus.RepositoryTest'],capture_output=True,text=True,encoding='utf-8')
print(result.stdout,result.stderr)
(root/'results.txt').write_text(result.stdout+result.stderr,encoding='utf-8')
raise SystemExit(result.returncode)
