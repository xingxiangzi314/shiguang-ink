"""Exercise production Repository/CTDP and export isolated demonstration snapshots."""
from pathlib import Path
import ast
import os
import subprocess

project = Path(__file__).resolve().parent.parent
root = project / 'build/ctdp-checks'
src, classes, fixtures = root/'src', root/'classes', root/'fixtures'
tree = ast.parse((project/'tool/test_repository_native.py').read_text(encoding='utf-8'))
assignment = next(n for n in tree.body if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'files' for t in n.targets))
files = ast.literal_eval(assignment.value)
files.pop('com/shiguang/focus/RepositoryTest.java')
files['com/shiguang/focus/CtdpTest.java'] = r'''package com.shiguang.focus;
import org.json.*;import android.content.Context;import java.nio.file.*;
public class CtdpTest {
 static int checks=0; static Path fixtures;
 static void ok(boolean value,String label){if(!value)throw new AssertionError(label);checks++;System.out.println("PASS "+label);}
 static JSONObject state(Repository r)throws Exception{return new JSONObject(r.snapshot());}
 static JSONObject c(Repository r)throws Exception{return state(r).getJSONObject("ctdp");}
 static JSONObject command(Repository r,String name,JSONObject params)throws Exception{
  JSONObject pending=c(r).optJSONObject("pending");
  if(!params.has("taskCompleted") && ("ctdpConfirm".equals(name) || ("ctdpResolve".equals(name)&&pending!=null&&"main".equals(pending.optString("chainKind"))&&(pending.has("recordId")||"break".equals(params.optString("decision"))||"finish".equals(pending.optString("action"))))))params.put("taskCompleted",true);
  JSONObject result=new JSONObject(r.command(name,params));if(result.has("error"))throw new AssertionError(name+": "+result);return result;
 }
 static JSONObject command(Repository r,String name)throws Exception{return command(r,name,new JSONObject());}
 static void denied(Repository r,String name,JSONObject params,String label)throws Exception{String before=r.snapshot();ok(new JSONObject(r.command(name,params)).has("error")&&r.snapshot().equals(before),label);}
 static void start(Repository r,String goal)throws Exception{command(r,"start",new JSONObject().put("goal",goal));}
 static void fresh()throws Exception{java.lang.reflect.Field f=Repository.class.getDeclaredField("instance");f.setAccessible(true);f.set(null,null);}
 static void snapshot(Repository r,String name)throws Exception{Files.writeString(fixtures.resolve(name+".json"),r.snapshot(),java.nio.charset.StandardCharsets.UTF_8);}
 static JSONObject rule(String label,String scope)throws Exception{return new JSONObject().put("decision","allow").put("label",label).put("scope",scope);}
 public static void main(String[] args)throws Exception{
  fixtures=Path.of(args[0]);Files.createDirectories(fixtures);
  fresh();Context context=new Context();Repository r=Repository.get(context);
  ok(!c(r).getBoolean("enabled")&&c(r).getJSONObject("main").getInt("count")==0,"old installation migrates to disabled protocol with empty chains");
  denied(r,"ctdpWithdraw",new JSONObject(),"withdrawal requires an outstanding user interruption");
  JSONObject old=state(r);old.remove("ctdp");
  ok(!Repository.validatedBackup(old).getJSONObject("ctdp").getBoolean("enabled"),"old backup imports without protocol metadata");
  denied(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",0),"invalid configuration rolls back every field atomically");
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",1).put("reservationMinutes",1));
  command(r,"ctdpReserve");
  ok(r.reservationWaiting()&&r.reservationRemaining()==60000&&c(r).getJSONObject("aux").getInt("count")==0,"reservation opens one window without awarding a node");
  command(r,"saveTask",new JSONObject().put("id","read").put("title","阅读").put("color","#8b70e8").put("icon","read").put("mode","up").put("minutes",25));
  ok(state(r).getString("selectedTaskId").equals("learn"),"editing another task cannot replace the reserved task selection");
  String reserved=c(r).getJSONObject("reservation").toString();fresh();r=Repository.get(context);
  ok(c(r).getJSONObject("reservation").toString().equals(reserved)&&r.hasServiceWork(),"reservation persists across a process reload and needs native service work");
  TestClock.now+=86400000;
  ok(r.reservationRemaining()==60000,"same-boot reservation countdown ignores wall-clock changes");TestClock.now-=86400000;
  denied(r,"ctdpReserve",new JSONObject(),"second reservation cannot replace an existing promise");
  denied(r,"start",new JSONObject().put("id","read").put("goal","Read"),"different task cannot steal the pending reservation");
  denied(r,"start",new JSONObject(),"blank goal cannot fulfill a reservation");
  TestClock.advance(59999);start(r,"完成第三章练习");
  ok(c(r).getJSONObject("aux").getInt("count")==1&&c(r).getJSONObject("main").getInt("count")==0&&r.active().getLong("targetMs")==60000,"formal start awards auxiliary node and freezes promised duration");
  denied(r,"start",new JSONObject().put("goal","Duplicate"),"duplicate start cannot double-count reservation fulfillment");
  TestClock.advance(20000);command(r,"pause");
  ok(!r.active().getBoolean("running")&&c(r).getJSONObject("pending").getString("action").equals("pause"),"pause becomes a persisted judgment and excludes pause time");
  denied(r,"resume",new JSONObject(),"notification Continue cannot bypass a pending judgment");
  denied(r,"ctdpConfigure",new JSONObject().put("enabled",false),"disabling protocol cannot escape an active commitment");
  denied(r,"reset",new JSONObject(),"reset cannot silently erase an active protocol obligation");
  boolean blocked=false;try{r.backup();}catch(IllegalArgumentException expected){blocked=true;}ok(blocked,"unsettled protocol must be resolved before durable backup export");
  denied(r,"ctdpResolve",rule("", "scope"),"empty precedent is rejected atomically");
  denied(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId","missing"),"unknown precedent cannot authorize interruption");
  command(r,"ctdpResolve",rule("必要来电","仅限必须即时接听的工作或家人来电，处理后继续本轮"));
  String pauseRule=c(r).getJSONArray("precedents").getJSONObject(0).getString("id");
  ok(c(r).isNull("pending")&&!r.active().getBoolean("running")&&c(r).getJSONArray("precedents").length()==1,"allow creates a scoped permanent precedent and leaves timer paused");
  String approved=c(r).toString();command(r,"pause");
  ok(c(r).toString().equals(approved)&&!r.active().getBoolean("running"),"duplicate pause after approval cannot recreate an already resolved judgment");
  fresh();r=Repository.get(context);command(r,"pause");
  ok(c(r).isNull("pending")&&!r.active().getBoolean("running"),"approved pause survives process reload and another duplicate pause");
  command(r,"resume");command(r,"resume");
  ok(c(r).isNull("pending")&&r.active().getBoolean("running"),"resuming an approved pause never creates another judgment");
  TestClock.advance(40000);r.tick();
  JSONObject first=state(r).getJSONArray("sessions").getJSONObject(0);
  ok(r.active()==null&&first.getLong("durationMs")==60000&&first.getJSONArray("segments").length()==2&&c(r).getJSONObject("main").getInt("count")==0,"countdown saves real time before success confirmation");
  ok(c(r).getJSONObject("pending").getString("type").equals("completion"),"completed timer waits for personal confirmation");
  denied(r,"ctdpWithdraw",new JSONObject(),"completed saved record cannot be withdrawn as an active pause");
  denied(r,"start",new JSONObject().put("goal","Next"),"pending completion blocks a new round");
  denied(r,"deleteSession",new JSONObject().put("id",first.getString("id")),"pending record cannot be deleted to avoid judgment");
  command(r,"ctdpConfirm");
  ok(c(r).getJSONObject("main").getInt("count")==1&&state(r).getJSONArray("sessions").getJSONObject(0).getJSONObject("ctdp").getInt("node")==1,"confirmation awards exactly one main node");
  denied(r,"ctdpConfirm",new JSONObject(),"duplicate confirmation cannot double-count success");
  TestClock.advance(7L*86400000);ok(c(r).getJSONObject("main").getInt("count")==1,"days without study never break a chain");
  start(r,"复习错题");TestClock.advance(15000);command(r,"pause");
  command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",pauseRule));
  ok(c(r).getJSONArray("precedents").length()==1,"matching future interruption reuses the existing precedent");
  command(r,"resume");TestClock.advance(45000);r.tick();command(r,"ctdpInterrupt",new JSONObject().put("action","completion"));
  ok(c(r).getJSONObject("pending").getString("type").equals("interruption"),"completed session can report a missed interruption instead of blindly confirming");
  command(r,"ctdpResolve",rule("必要查证","仅为当前学习目标查阅资料，查证后返回任务"));
  ok(c(r).getJSONObject("main").getInt("count")==2,"completed duration plus accepted precedent awards a main node");
  start(r,"整理笔记");TestClock.advance(15000);command(r,"finish");
  int sharedRuleCount=c(r).getJSONArray("precedents").length();
  command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",pauseRule));
  ok(c(r).getJSONArray("precedents").length()==sharedRuleCount,"a pause precedent also handles early finish without creating another rule");
  ok(r.active()==null&&c(r).getJSONObject("main").getInt("count")==2&&state(r).getJSONArray("sessions").getJSONObject(2).getJSONObject("ctdp").getString("outcome").equals("exception"),"allowed early ending preserves chain without awarding unfinished work");
  start(r,"准备下节内容");TestClock.advance(20000);command(r,"pause");command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","与任务无关地刷了视频"));
  ok(r.active()==null&&c(r).getJSONObject("main").getInt("count")==0&&c(r).getInt("mainBest")==2&&c(r).getJSONObject("aux").getInt("count")==1,"main break archives only the main chain and preserves auxiliary progress");
  ok(state(r).getJSONArray("sessions").length()==4&&c(r).getJSONArray("history").getJSONObject(0).getInt("count")==2&&Ctdp.rules(c(r),"main").length()==0,"breaking retains all real focus and scopes old precedents to the archived chain");
  JSONObject edit=new JSONObject().put("id",first.getString("id")).put("taskId","learn").put("goal","修正记录目标").put("startAt",first.getLong("startAt")).put("endAt",first.getLong("endAt"));
  command(r,"editSession",edit);command(r,"deleteSession",new JSONObject().put("id",first.getString("id")));
  ok(c(r).getJSONArray("nodes").getJSONObject(1).getString("goal").equals("完成第三章练习")&&c(r).getJSONArray("events").toString().contains("recordChanged"),"time-record edits/deletions preserve node proof snapshots and append audit events");
  JSONObject roundTrip=Repository.validatedBackup(new JSONObject(r.backup()));
  ok(roundTrip.getJSONObject("ctdp").getJSONArray("nodes").length()==3,"settled protocol backup preserves independent chain history");
  command(r,"restore",new JSONObject().put("data",roundTrip));
  command(r,"ctdpReserve");TestClock.advance(60000);
  context.getSharedPreferences("focus",0).failNextCommit=true;
  r.tick();
  ok(r.reservationWaiting()&&r.protocol().isNull("pending"),"failed reservation save leaves the expiration available for retry");
  r.tick();
  ok(c(r).getJSONObject("pending").getString("type").equals("reservationMissed")&&c(r).getJSONObject("aux").getInt("count")==1,"expired reservation becomes a pending auxiliary judgment");
  snapshot(r,"reservation-missed");
  denied(r,"ctdpWithdraw",new JSONObject(),"withdrawal cannot dismiss an overdue reservation");
  fresh();r=Repository.get(context);ok(c(r).getJSONObject("pending").getString("type").equals("reservationMissed"),"expired judgment survives process reload");
  denied(r,"ctdpConfigure",new JSONObject().put("enabled",false),"overdue reservation cannot be escaped by toggling mode");
  command(r,"ctdpResolve",rule("必要通话延迟","预约窗口内出现必须即时处理的来电，结束通话后开始"));
  TestClock.advance(600000);r.tick();ok(c(r).isNull("pending")&&c(r).getJSONObject("aux").getInt("count")==1,"accepted lateness keeps one reservation without auto-start or auto-award");
  start(r,"完成迟到后的约定");ok(c(r).getJSONObject("aux").getInt("count")==2,"actually starting fulfills the accepted late reservation once");
  TestClock.advance(30001);r.tick();android.provider.Settings.Global.boot++;fresh();r=Repository.get(context);
  ok(!r.active().getBoolean("running")&&c(r).getJSONObject("pending").getString("type").equals("interruption"),"device reboot checkpoints focus and asks for interruption judgment");
  ok(!Ctdp.canWithdraw(state(r)),"device recovery is distinguished from an unconfirmed user pause");
  snapshot(r,"recovery-interruption");
  denied(r,"ctdpWithdraw",new JSONObject(),"withdrawal cannot bypass a device-recovery judgment");
  command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","设备重启后本轮无法继续"));
  command(r,"ctdpReserve");TestClock.advance(60000);r.tick();command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","未在窗口内开始"));
  ok(c(r).getJSONObject("aux").getInt("count")==0&&c(r).getInt("auxBest")==2,"reservation break archives only the auxiliary chain");
  command(r,"ctdpReserve");command(r,"ctdpCancelReservation");
  ok(c(r).getJSONObject("pending").getString("action").equals("reservationCancel"),"canceling before deadline also requires a judgment");
  TestClock.advance(60001);r.tick();ok(c(r).getJSONObject("pending").getString("action").equals("reservationCancel"),"timer expiry never overwrites a pending cancellation judgment");
  command(r,"ctdpResolve",rule("临时会议","在预约后收到必须参加的会议通知，取消本次预约"));
  ok(c(r).isNull("reservation")&&c(r).getJSONObject("aux").getInt("count")==0,"allowed cancellation preserves chain without fabricating a node");
  start(r,"完成一分钟");TestClock.advance(60000);r.tick();command(r,"ctdpConfirm");
  int histories=c(r).getJSONArray("history").length(), retainedCount=c(r).getJSONObject("main").getInt("count");String retainedId=c(r).getJSONObject("main").getString("id");
  String retainedNodes=c(r).getJSONArray("nodes").toString(),retainedRules=c(r).getJSONArray("precedents").toString();
  command(r,"ctdpConfigure",new JSONObject().put("focusMinutes",2));
  ok(c(r).getJSONObject("main").getInt("count")==retainedCount&&c(r).getJSONArray("history").length()==histories&&c(r).getJSONObject("main").getString("id").equals(retainedId),"changing the minimum focus time preserves the established chain identity count and archives");
  ok(c(r).getJSONArray("nodes").toString().equals(retainedNodes)&&c(r).getJSONArray("precedents").toString().equals(retainedRules),"changing the minimum leaves existing proofs and precedents intact");
  JSONObject stable=Repository.validatedBackup(new JSONObject(r.backup()));
  JSONObject malformed=new JSONObject(stable.toString());malformed.getJSONObject("ctdp").getJSONObject("main").put("count",9);
  denied(r,"restore",new JSONObject().put("data",malformed),"import cannot invent a chain count unsupported by nodes");
  malformed=new JSONObject(stable.toString());malformed.put("ctdp","invalid");denied(r,"restore",new JSONObject().put("data",malformed),"malformed protocol object cannot erase saved chains");
  malformed=new JSONObject(stable.toString());malformed.getJSONArray("sessions").getJSONObject(0).getJSONObject("ctdp").put("chainId","missing");denied(r,"restore",new JSONObject().put("data",malformed),"record cannot refer to a missing chain");
  malformed=new JSONObject(stable.toString());malformed.getJSONArray("sessions").getJSONObject(0).getJSONObject("ctdp").put("node",99);denied(r,"restore",new JSONObject().put("data",malformed),"record cannot claim a different success proof");
  malformed=new JSONObject(stable.toString());malformed.getJSONObject("ctdp").getJSONArray("history").getJSONObject(0).put("count",99);denied(r,"restore",new JSONObject().put("data",malformed),"archived chain counts must match their proof snapshots");
  int beforeRestart=c(r).getJSONArray("history").length();command(r,"ctdpRestart",new JSONObject().put("kind","aux"));
  ok(c(r).getJSONArray("history").length()==beforeRestart+1&&Ctdp.rules(c(r),"aux").length()==0,"explicit new chain archives precedents without deleting their history");
  command(r,"ctdpConfigure",new JSONObject().put("enabled",false));ok(!c(r).getBoolean("enabled"),"settled protocol can be switched off without changing time records");
  command(r,"reset");
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("reservationMinutes",1));command(r,"ctdpReserve");
  TestClock.advance(30000);android.provider.Settings.Global.boot++;android.os.SystemClock.value=1000;TestClock.now+=31000;fresh();r=Repository.get(context);
  ok(c(r).getJSONObject("pending").getString("type").equals("reservationMissed"),"reservation deadline survives a device reboot using the saved absolute instant");
  denied(r,"ctdpRestart",new JSONObject().put("kind","aux"),"new-chain action cannot bypass an unresolved promise");
  command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","重启期间预约已过期"));command(r,"reset");
  JSONObject legacy=new JSONObject(stable.toString());legacy.getJSONObject("ctdp").remove("reservationEnabled");legacy.getJSONObject("ctdp").remove("focusMode");
  JSONObject migrated=Repository.validatedBackup(legacy).getJSONObject("ctdp");
  ok(migrated.getBoolean("reservationEnabled")&&migrated.getString("focusMode").equals("down"),"older CTDP backups retain reservations and receive a default countdown rule");
  denied(r,"ctdpConfigure",new JSONObject().put("reservationEnabled","false"),"reservation switch rejects malformed values atomically");
  denied(r,"ctdpConfigure",new JSONObject().put("reservationEnabled",false).put("focusMode","sideways"),"invalid timer mode rolls back reservation changes too");
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("reservationEnabled",false).put("focusMode","up").put("focusMinutes",1));
  fresh();r=Repository.get(context);
  ok(!c(r).getBoolean("reservationEnabled")&&c(r).getString("focusMode").equals("up"),"optional rules persist after a process reload");
  denied(r,"ctdpReserve",new JSONObject(),"disabled reservation chain cannot be entered through native commands");
  start(r,"正计时完成一轮");
  ok(r.active().getString("mode").equals("up")&&r.active().getLong("targetMs")==60000,"protocol count-up overrides countdown task while freezing the commitment duration");
  denied(r,"ctdpConfigure",new JSONObject().put("focusMode","down"),"running commitment cannot change its timer rule");
  TestClock.advance(70000);r.tick();
  ok(r.active()!=null&&r.active().getBoolean("running")&&c(r).isNull("pending"),"count-up continues beyond promised duration without auto-confirming");
  command(r,"finish");
  denied(r,"ctdpConfigure",new JSONObject().put("reservationEnabled",true),"pending completion cannot change optional rules");
  command(r,"ctdpConfirm");
  ok(c(r).getJSONObject("main").getInt("count")==1&&c(r).getJSONObject("aux").getInt("count")==0,"direct count-up completion awards only one focus node");
  int modeHistory=c(r).getJSONArray("history").length();command(r,"ctdpConfigure",new JSONObject().put("focusMode","down"));
  ok(c(r).getJSONArray("history").length()==modeHistory+1&&c(r).getJSONObject("main").getInt("count")==0,"changing an established timer mode archives its chain and proof");
  command(r,"saveTask",new JSONObject().put("id","read").put("title","阅读").put("color","#8b70e8").put("icon","read").put("mode","up").put("minutes",25));
  start(r,"倒计时完成一轮");
  ok(r.active().getString("mode").equals("down"),"protocol countdown overrides a count-up task");
  TestClock.advance(60000);r.tick();
  ok(r.active()==null&&c(r).getJSONObject("pending").getString("type").equals("completion"),"countdown ends at the commitment and awaits confirmation");
  command(r,"ctdpConfirm");command(r,"ctdpConfigure",new JSONObject().put("reservationEnabled",true));command(r,"ctdpReserve");
  denied(r,"ctdpConfigure",new JSONObject().put("reservationEnabled",false),"reservation toggle cannot erase an outstanding promise");
  start(r,"履行预约");TestClock.advance(60000);r.tick();command(r,"ctdpConfirm");
  String auxId=c(r).getJSONObject("aux").getString("id");command(r,"ctdpConfigure",new JSONObject().put("reservationEnabled",false));
  ok(c(r).getJSONObject("aux").getInt("count")==1&&c(r).getJSONObject("aux").getString("id").equals(auxId),"disabling reservations preserves the previous auxiliary chain and history");
  JSONObject optional=Repository.validatedBackup(new JSONObject(r.backup()));
  ok(!optional.getJSONObject("ctdp").getBoolean("reservationEnabled")&&optional.getJSONObject("ctdp").getString("focusMode").equals("down"),"backup round trip preserves optional rules");
  malformed=new JSONObject(optional.toString());malformed.getJSONObject("ctdp").put("focusMode","bad");denied(r,"restore",new JSONObject().put("data",malformed),"backup rejects unknown timer modes");
  malformed=new JSONObject(optional.toString());malformed.getJSONObject("ctdp").put("reservationEnabled",0);denied(r,"restore",new JSONObject().put("data",malformed),"backup rejects malformed reservation switches");
  command(r,"ctdpConfigure",new JSONObject().put("reservationEnabled",true));
  ok(c(r).getJSONObject("aux").getInt("count")==1,"re-enabling reservations resumes the preserved auxiliary chain");
  command(r,"reset");
  for(String timerMode:new String[]{"up","down"}) {
   command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMode",timerMode).put("focusMinutes",2));
   start(r,"验证暂停恢复");TestClock.advance(20000);command(r,"pause");
   String originalPending=c(r).getJSONObject("pending").toString();command(r,"pause");
   ok(c(r).getJSONObject("pending").toString().equals(originalPending),timerMode+" duplicate unhandled pause preserves the original pending decision");
   command(r,"ctdpResolve",rule("必要通话","必须接听的来电，处理后继续本轮"));
   String approvedMeta=c(r).toString();command(r,"pause");
   ok(c(r).toString().equals(approvedMeta)&&r.elapsed()==20000,timerMode+" approved paused timer ignores duplicate commands without adding time or events");
   command(r,"resume");TestClock.advance(10000);command(r,"pause");
   ok(c(r).getJSONObject("pending").getString("action").equals("pause"),timerMode+" a genuinely new pause still requires a decision");
   command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","结束验证"));command(r,"reset");
  }
  for(String timerMode:new String[]{"up","down"}) {
   command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMode",timerMode).put("focusMinutes",2).put("reservationEnabled",false));
   start(r,"撤回后继续原目标");TestClock.advance(20000);command(r,"pause");
   ok(Ctdp.canWithdraw(state(r)),timerMode+" unconfirmed user pause offers withdrawal");
   if("up".equals(timerMode)) {
    JSONObject legacyPause=state(r);legacyPause.getJSONObject("ctdp").getJSONObject("pending").remove("canWithdraw");
    context.getSharedPreferences("focus",0).edit().putString("state",legacyPause.toString()).commit();fresh();r=Repository.get(context);
    ok(Ctdp.canWithdraw(state(r)),"older saved user interruptions remain withdrawable after upgrade");
   }
   TestClock.advance(30000);command(r,"ctdpWithdraw");
   ok(c(r).isNull("pending")&&r.active().getBoolean("running")&&r.elapsed()==20000&&r.active().getString("goal").equals("撤回后继续原目标"),timerMode+" withdrawing pause restores original round and excludes decision time");
   ok(c(r).getJSONArray("precedents").length()==0&&c(r).getJSONObject("main").getInt("count")==0&&state(r).getJSONArray("sessions").length()==0,timerMode+" withdrawal creates no precedent, record, or success node");
   denied(r,"ctdpWithdraw",new JSONObject(),timerMode+" duplicate withdrawal cannot reset a running timer");
   TestClock.advance(10000);command(r,"finish");
   ok(c(r).getJSONObject("pending").getString("action").equals("finish")&&Ctdp.canWithdraw(state(r)),timerMode+" early finish remains withdrawable before a decision");
   TestClock.advance(10000);command(r,"ctdpWithdraw");fresh();r=Repository.get(context);
   ok(c(r).isNull("pending")&&r.active().getBoolean("running")&&r.elapsed()==30000,timerMode+" withdrawn early finish remains resumed after process reload");
   TestClock.advance(90000);r.tick();if(r.active()!=null)command(r,"finish");command(r,"ctdpConfirm");
   ok(state(r).getJSONArray("sessions").getJSONObject(0).getLong("durationMs")==120000&&c(r).getJSONObject("main").getInt("count")==1,timerMode+" eventual completion counts only real focus time and awards once");
   JSONObject audit=Repository.validatedBackup(new JSONObject(r.backup())).getJSONObject("ctdp");
   ok(audit.getJSONArray("events").toString().contains("withdrawn")&&audit.getJSONArray("precedents").length()==0,timerMode+" backup retains withdrawal audit without fabricating a precedent");
   command(r,"reset");
  }
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMode","up").put("focusMinutes",2).put("reservationEnabled",false));
  start(r,"建立统一判例");TestClock.advance(20000);command(r,"finish");command(r,"ctdpResolve",rule("共同事务","仅限确实需要中断当前学习的共同事务"));
  String commonRule=c(r).getJSONArray("precedents").getJSONObject(0).getString("id");
  ok(c(r).getJSONArray("precedents").getJSONObject(0).getString("action").equals("focusInterruption"),"new early-finish precedent is stored in the shared focus rule group");
  start(r,"用同一判例暂停");TestClock.advance(20000);command(r,"pause");command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",commonRule));
  ok(c(r).getJSONArray("precedents").length()==1&&!r.active().getBoolean("running"),"early-finish precedent is also reusable for pausing the same chain");
  command(r,"resume");TestClock.advance(100000);command(r,"finish");command(r,"ctdpInterrupt",new JSONObject().put("action","completion"));command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",commonRule));
  ok(c(r).getJSONObject("main").getInt("count")==1&&c(r).getJSONArray("precedents").length()==1,"reporting an interruption after completion uses the same rule and still checks the commitment duration");
  JSONObject legacyShared=state(r);JSONArray legacyRules=legacyShared.getJSONObject("ctdp").getJSONArray("precedents");legacyRules.getJSONObject(0).put("action","pause");
  JSONObject finishLegacy=new JSONObject(legacyRules.getJSONObject(0).toString()).put("id","legacy-finish-rule").put("action","finish").put("label","结束来源判例");legacyRules.put(finishLegacy);
  JSONObject importedShared=Repository.validatedBackup(legacyShared).getJSONObject("ctdp");
  ok(importedShared.getJSONArray("precedents").getJSONObject(0).getString("action").equals("focusInterruption")&&importedShared.getJSONArray("precedents").getJSONObject(1).getString("action").equals("focusInterruption"),"older backup pause and finish rules normalize into one common group");
  context.getSharedPreferences("focus",0).edit().putString("state",legacyShared.toString()).commit();fresh();r=Repository.get(context);
  ok(c(r).getJSONArray("precedents").length()==2&&c(r).getJSONArray("precedents").getJSONObject(0).getString("id").equals(commonRule)&&c(r).getJSONArray("precedents").getJSONObject(1).getString("id").equals("legacy-finish-rule"),"upgrade migration preserves both legacy rule identifiers and conditions");
  ok(c(r).getJSONArray("precedents").getJSONObject(0).getString("action").equals("focusInterruption")&&c(r).getJSONObject("main").getInt("count")==1,"upgrade persists shared rules without changing chain progress");
  command(r,"ctdpRestart",new JSONObject().put("kind","main"));
  JSONObject oldArchive=state(r);oldArchive.getJSONObject("ctdp").getJSONArray("history").getJSONObject(0).getJSONArray("precedents").getJSONObject(0).put("action","pause");
  context.getSharedPreferences("focus",0).edit().putString("state",oldArchive.toString()).commit();fresh();r=Repository.get(context);
  ok(c(r).getJSONArray("history").getJSONObject(0).getJSONArray("precedents").getJSONObject(0).getString("action").equals("focusInterruption"),"archived legacy rule snapshots migrate to the common group too");
  start(r,"新链不继承旧判例");TestClock.advance(20000);command(r,"pause");
  denied(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",commonRule),"shared focus rules remain scoped to their original chain");
  command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","结束验证"));
  command(r,"ctdpConfigure",new JSONObject().put("reservationEnabled",true).put("reservationMinutes",1));command(r,"ctdpReserve");TestClock.advance(60001);r.tick();command(r,"ctdpResolve",rule("预约延误","仅限预约窗口中的必要延误"));
  String auxRule=c(r).getJSONArray("precedents").getJSONObject(c(r).getJSONArray("precedents").length()-1).getString("id");
  start(r,"完成预约后停止验证");TestClock.advance(20000);command(r,"pause");command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","结束验证"));command(r,"ctdpReserve");command(r,"ctdpCancelReservation");
  denied(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",auxRule),"reservation cancellation does not silently inherit an overdue-reservation rule");
  command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","结束验证"));command(r,"reset");
  // Generate honest, production-ledger snapshots for actual Flutter rendering.
  TestClock.now=java.time.LocalDate.now(java.time.ZoneOffset.ofHours(8)).atTime(0,30).toInstant(java.time.ZoneOffset.ofHours(8)).toEpochMilli();
  command(r,"saveTask",new JSONObject().put("id","learn").put("title","数学").put("color","#087dff").put("icon","book").put("mode","down").put("minutes",25));
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",45).put("reservationMinutes",15));
  for(int i=0;i<12;i++){
   if(i<8)command(r,"ctdpReserve");start(r,"复习第 "+(i+1)+" 组错题并整理笔记");TestClock.advance(2700000);r.tick();command(r,"ctdpConfirm");
  }
  snapshot(r,"idle");command(r,"ctdpReserve");TestClock.advance(138000);snapshot(r,"reservation");
  start(r,"整理第三章错题并完成复盘");TestClock.advance(1200000);snapshot(r,"active");command(r,"pause");snapshot(r,"interruption");
  command(r,"ctdpResolve",rule("必要来电","仅限必须即时接听的工作或家人来电，处理后继续本轮"));snapshot(r,"precedents");command(r,"resume");snapshot(r,"resumed");TestClock.advance(1500000);r.tick();snapshot(r,"completion");command(r,"ctdpConfirm");snapshot(r,"confirmed");
  start(r,"完成今天的学习复盘");TestClock.advance(900000);command(r,"finish");command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","切去刷视频，未遵守本轮约定"));snapshot(r,"history");
  ok(c(r).getJSONArray("history").getJSONObject(0).getInt("count")==13,"preview snapshots use real protocol transitions and archived proof");
  String testRule=c(r).getJSONArray("precedents").getJSONObject(0).getString("id");
  String archivedMain=c(r).getJSONArray("history").getJSONObject(0).getString("id");
  String currentMain=c(r).getJSONObject("main").getString("id"), currentAux=c(r).getJSONObject("aux").getString("id");
  denied(r,"ctdpTestDeleteRule",new JSONObject().put("id",testRule),"test edits are rejected by native code while hidden switch is off");
  denied(r,"ctdpTestSaveChain",new JSONObject().put("id",currentAux).put("count",12).put("best",12),"hidden test gate also guards chain edits");
  denied(r,"ctdpTestMode",new JSONObject().put("enabled","true"),"hidden switch rejects non-boolean values");
  command(r,"ctdpTestMode",new JSONObject().put("enabled",true));fresh();r=Repository.get(context);
  ok(c(r).getBoolean("testMode"),"test switch persists after process reload");snapshot(r,"test-tools");
  JSONObject testBase=new JSONObject(r.backup());
  JSONObject logItem=null,proofEvent=null;
  for(int i=0;i<c(r).getJSONArray("events").length();i++){JSONObject e=c(r).getJSONArray("events").getJSONObject(i);if("precedentApplied".equals(e.optString("kind")))logItem=e;if("success".equals(e.optString("kind")))proofEvent=e;}
  String logId=logItem.getString("id"), immutableId=proofEvent.getString("id");
  String beforeRecords=state(r).getJSONArray("sessions").toString(),beforeNodes=c(r).getJSONArray("nodes").toString(),beforeRules=c(r).getJSONArray("precedents").toString(),beforeHistory=c(r).getJSONArray("history").toString();
  int beforeLogs=c(r).getJSONArray("events").length();
  long revisedAt=TestClock.now()-60000;
  command(r,"ctdpTestSaveEvent",new JSONObject().put("id",logId).put("at",revisedAt).put("detail","已核对：必要来电"));
  JSONObject revisedLog=null;for(int i=0;i<c(r).getJSONArray("events").length();i++)if(logId.equals(c(r).getJSONArray("events").getJSONObject(i).getString("id")))revisedLog=c(r).getJSONArray("events").getJSONObject(i);
  ok(revisedLog.getLong("at")==revisedAt&&revisedLog.getString("detail").equals("已核对：必要来电")&&c(r).getJSONArray("events").length()==beforeLogs,"timeline editor changes an existing log's date time and text without adding another log");
  ok(state(r).getJSONArray("sessions").toString().equals(beforeRecords)&&c(r).getJSONArray("nodes").toString().equals(beforeNodes)&&c(r).getJSONArray("precedents").toString().equals(beforeRules)&&c(r).getJSONArray("history").toString().equals(beforeHistory),"editing an archived-chain log preserves study records proofs rules and archives");
  denied(r,"ctdpTestSaveEvent",new JSONObject().put("id",logId).put("at",TestClock.now()+1).put("detail","future"),"future timeline timestamps are rejected atomically");
  denied(r,"ctdpTestSaveEvent",new JSONObject().put("id",logId).put("at",revisedAt+0.5).put("detail","fraction"),"fractional timeline timestamps are rejected");
  denied(r,"ctdpTestSaveEvent",new JSONObject().put("id",logId).put("at",revisedAt).put("detail"," "),"empty timeline contents are rejected");
  denied(r,"ctdpTestDeleteEvent",new JSONObject().put("id",immutableId),"proof-linked success events cannot be deleted as display logs");
  command(r,"ctdpTestDeleteEvent",new JSONObject().put("id",logId));
  ok(c(r).getJSONArray("events").length()==beforeLogs-1&&state(r).getJSONArray("sessions").toString().equals(beforeRecords)&&c(r).getJSONArray("nodes").toString().equals(beforeNodes)&&c(r).getJSONArray("precedents").toString().equals(beforeRules),"deleting one log leaves no replacement audit row and preserves learning and chain progress");
  denied(r,"ctdpTestDeleteEvent",new JSONObject().put("id",logId),"stale timeline identifiers fail without deleting a different row");
  Repository.validatedBackup(new JSONObject(r.backup()));
  context.getSharedPreferences("focus",0).edit().putString("state",testBase.toString()).commit();fresh();r=Repository.get(context);
  long realTime=0;int recordCount=state(r).getJSONArray("sessions").length();for(int i=0;i<recordCount;i++)realTime+=state(r).getJSONArray("sessions").getJSONObject(i).getLong("durationMs");
  command(r,"ctdpTestSaveRule",new JSONObject().put("id",testRule).put("label","临时事务").put("scope","仅限必须立即处理的临时事务，处理完后继续专注").put("action","pause"));
  ok(c(r).getJSONArray("precedents").getJSONObject(0).getString("label").equals("临时事务")&&c(r).getJSONArray("history").getJSONObject(0).getJSONArray("precedents").getJSONObject(0).getString("label").equals("临时事务"),"test rule edits update both live rule and archived snapshot");snapshot(r,"test-rule-edited");
  denied(r,"ctdpTestSaveRule",new JSONObject().put("id",testRule).put("label","bad").put("scope","").put("action","pause"),"invalid test rule edit rolls back every changed field");
  denied(r,"ctdpTestSaveRule",new JSONObject().put("id",testRule).put("label","bad").put("scope","scope").put("action","reservationCancel"),"test rule action must match its chain kind");
  denied(r,"ctdpTestSaveChain",new JSONObject().put("id",currentAux).put("count",10001).put("best",10001),"test chain length is bounded");
  denied(r,"ctdpTestSaveChain",new JSONObject().put("id",currentAux).put("count",8.5).put("best",12),"test chain length must be an integer");
  command(r,"ctdpTestSaveChain",new JSONObject().put("id",currentAux).put("count",12).put("best",12));
  int testNodes=0;for(int i=0;i<c(r).getJSONArray("nodes").length();i++)if(c(r).getJSONArray("nodes").getJSONObject(i).optBoolean("testOnly"))testNodes++;
  ok(c(r).getJSONObject("aux").getInt("count")==12&&testNodes==3&&state(r).getJSONArray("sessions").length()==recordCount,"raising a test chain creates marked nodes without adding study records");snapshot(r,"test-chain-raised");
  command(r,"ctdpTestSaveChain",new JSONObject().put("id",currentAux).put("count",5).put("best",12));
  ok(c(r).getJSONObject("aux").getInt("count")==5&&c(r).getInt("auxBest")==12,"test current chain length and best can be adjusted independently");
  command(r,"ctdpTestSaveChain",new JSONObject().put("id",archivedMain).put("count",3).put("reason","测试缩短归档链"));
  int successes=0;for(int i=0;i<recordCount;i++){JSONObject m=state(r).getJSONArray("sessions").getJSONObject(i).optJSONObject("ctdp");if(m!=null&&"success".equals(m.optString("outcome")))successes++;}
  ok(c(r).getJSONArray("history").getJSONObject(0).getInt("count")==3&&successes==3,"lowering an archived chain clears dangling success markers and preserves remaining proofs");
  denied(r,"ctdpTestSaveChain",new JSONObject().put("id",currentMain).put("count",0).put("best",2),"best cannot fall below a retained archived chain");
  command(r,"ctdpTestSaveChain",new JSONObject().put("id",currentMain).put("count",7).put("best",7));
  ok(c(r).getJSONObject("main").getInt("count")==7&&c(r).getInt("mainBest")==7,"test current main count and longest value can be edited");
  JSONObject editedBackup=Repository.validatedBackup(new JSONObject(r.backup()));
  ok(!editedBackup.getJSONObject("ctdp").getBoolean("testMode"),"backup validation keeps test data coherent but never enables the hidden switch on import");
  start(r,"测试编辑后完成真实专注");
  denied(r,"ctdpTestDeleteEvent",new JSONObject().put("id",logId),"timeline editing is blocked while a timer is active");
  denied(r,"ctdpTestDeleteChain",new JSONObject().put("id",currentMain),"test chain deletion cannot detach an active timer");
  TestClock.advance(2700000);r.tick();
  denied(r,"ctdpTestDeleteEvent",new JSONObject().put("id",logId),"timeline editing is blocked during unresolved completion");
  denied(r,"ctdpTestDeleteRule",new JSONObject().put("id",testRule),"test edits wait for pending completion to be resolved");command(r,"ctdpConfirm");
  ok(c(r).getJSONObject("main").getInt("count")==8,"normal completion continues after marked synthetic test nodes");
  command(r,"ctdpTestDeleteRule",new JSONObject().put("id",testRule));
  ok(c(r).getJSONArray("precedents").length()==0&&c(r).getJSONArray("history").getJSONObject(0).getJSONArray("precedents").length()==0,"test rule deletion removes both primary rule and archive copy");
  command(r,"ctdpTestDeleteChain",new JSONObject().put("id",archivedMain));
  ok(c(r).getJSONArray("history").length()==0,"test archived chain deletion removes the archive and its dependent ledger rows");
  command(r,"ctdpTestDeleteChain",new JSONObject().put("id",currentMain));
  ok(c(r).getJSONObject("main").getInt("count")==0&&!c(r).getJSONObject("main").getString("id").equals(currentMain)&&c(r).getJSONObject("aux").getInt("count")==5,"test current chain deletion resets only that chain and issues a fresh identity");
  long remainingTime=0;for(int i=0;i<state(r).getJSONArray("sessions").length();i++)remainingTime+=state(r).getJSONArray("sessions").getJSONObject(i).getLong("durationMs");
  ok(remainingTime==realTime+2700000&&state(r).getJSONArray("sessions").length()==recordCount+1,"all test edits preserve actual learning durations and record count");
  Repository.validatedBackup(new JSONObject(r.backup()));
  command(r,"ctdpTestDeleteChain",new JSONObject().put("id",currentAux));
  ok(c(r).getJSONObject("aux").getInt("count")==0&&c(r).getInt("auxBest")==0,"deleting the current auxiliary chain clears its test history consistently");
  denied(r,"ctdpTestDeleteRule",new JSONObject().put("id",testRule),"deleted test items cannot be edited through stale identifiers");
  command(r,"restore",new JSONObject().put("data",testBase));
  ok(!c(r).getBoolean("testMode")&&c(r).getJSONArray("history").getJSONObject(0).getInt("count")==13,"restoring a valid test backup retains ledger while turning off test editing");
  command(r,"ctdpTestMode",new JSONObject().put("enabled",true));command(r,"ctdpTestDeleteRule",new JSONObject().put("id",testRule));snapshot(r,"test-rule-deleted");
  command(r,"ctdpTestMode",new JSONObject().put("enabled",false));
  denied(r,"ctdpTestDeleteChain",new JSONObject().put("id",currentAux),"turning hidden switch off immediately disables native test mutations");
  snapshot(r,"test-off");
  denied(r,"ctdpTestDeleteEvent",new JSONObject().put("id",logId),"timeline native commands require the hidden test switch");
  command(r,"reset");command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMode","up").put("reservationEnabled",false));snapshot(r,"optional-up");
  start(r,"阅读并整理章节笔记");TestClock.advance(750000);snapshot(r,"active-up");command(r,"finish");command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","预览结束"));
  command(r,"reset");command(r,"ctdpConfigure",new JSONObject().put("enabled",true));snapshot(r,"empty");
  command(r,"ctdpReserve");command(r,"ctdpCancelReservation");command(r,"ctdpResolve",rule("临时安排","收到必须参加的会议通知，取消预约"));snapshot(r,"history-events");
  command(r,"reset");command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",45).put("reservationEnabled",false));
  start(r,"整理第三章错题并完成复盘");TestClock.advance(1200000);command(r,"pause");snapshot(r,"undo-pause");command(r,"ctdpWithdraw");snapshot(r,"undo-resumed");
  TestClock.advance(300000);command(r,"finish");snapshot(r,"undo-finish");command(r,"ctdpWithdraw");snapshot(r,"undo-finish-resumed");
  command(r,"pause");command(r,"ctdpResolve",rule("必要来电","必须即时接听的来电，可用于暂停或提前结束本轮"));command(r,"resume");
  String sharedPreview=c(r).getJSONArray("precedents").getJSONObject(0).getString("id");
  command(r,"pause");snapshot(r,"shared-pause");command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",sharedPreview));snapshot(r,"shared-paused-allowed");command(r,"resume");
  command(r,"finish");snapshot(r,"shared-finish");command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",sharedPreview));snapshot(r,"shared-ended");
  TestClock.now=java.time.LocalDate.now(java.time.ZoneOffset.ofHours(8)).minusDays(1).atTime(22,30).toInstant(java.time.ZoneOffset.ofHours(8)).toEpochMilli();
  command(r,"reset");command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("reservationEnabled",false));
  start(r,"整理第三章错题");
  for(int i=0;i<3;i++){TestClock.advance(60000);command(r,"pause");command(r,"ctdpWithdraw");}
  TestClock.advance(60000);command(r,"finish");command(r,"ctdpWithdraw");
  command(r,"pause");command(r,"ctdpResolve",rule("必要来电","必须即时接听的家人来电"));command(r,"resume");
  command(r,"finish");command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("precedentId",c(r).getJSONArray("precedents").getJSONObject(0).getString("id")));
  command(r,"ctdpTestMode",new JSONObject().put("enabled",true));snapshot(r,"test-timeline");
  JSONArray timelineLogs=c(r).getJSONArray("events");String timelineId=timelineLogs.getJSONObject(timelineLogs.length()-1).getString("id");
  command(r,"ctdpTestSaveEvent",new JSONObject().put("id",timelineId).put("at",TestClock.now()-60000).put("detail","必要来电 · 已核对说明"));snapshot(r,"test-timeline-edited");
  command(r,"ctdpTestDeleteEvent",new JSONObject().put("id",timelineId));snapshot(r,"test-timeline-deleted");
  command(r,"reset");command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",45).put("reservationEnabled",false));
  start(r,"背完 Unit 6 的 30 个单词");TestClock.advance(2700000);r.tick();snapshot(r,"task-result-pending");
  denied(r,"ctdpConfirm",new JSONObject(),"task outcome must be explicitly selected even without interruption");
  denied(r,"ctdpConfirm",new JSONObject().put("taskCompleted","false"),"task completion flags must be boolean");
  denied(r,"ctdpConfirm",new JSONObject().put("taskCompleted",false).put("completedWork","背完 20 个单词"),"partial task progress requires an incomplete reason");
  denied(r,"ctdpConfirm",new JSONObject().put("taskCompleted",false).put("incompleteReason","复习用时超出预估"),"partial task progress requires actual completed work");
  JSONObject partial=new JSONObject().put("taskCompleted",false).put("completedWork","背完 Unit 6 的前 20 个单词").put("incompleteReason","生词比预期多，复习和默写用时较长");
  command(r,"ctdpConfirm",partial);snapshot(r,"task-result-partial");
  JSONObject reportRecord=state(r).getJSONArray("sessions").getJSONObject(0), reportNode=c(r).getJSONArray("nodes").getJSONObject(0);
  ok(c(r).getJSONObject("main").getInt("count")==1&&reportRecord.getJSONObject("ctdp").getString("outcome").equals("success"),"an uninterrupted partial task earns a focus node when the time commitment was met");
  ok(reportRecord.getString("goal").equals(partial.getString("completedWork"))&&reportNode.getString("goal").equals(reportRecord.getString("goal")),"actual completed work becomes both record title and timeline node title");
  ok(reportRecord.getJSONObject("taskResult").getString("plannedGoal").equals("背完 Unit 6 的 30 个单词")&&!reportNode.getJSONObject("taskResult").getBoolean("completed"),"original goal and incomplete outcome are retained in record and proof");
  ok(reportRecord.getLong("durationMs")==2700000&&c(r).getJSONArray("history").length()==0,"task shortfall does not change valid focus duration or break the chain");
  fresh();r=Repository.get(context);
  ok(state(r).getJSONArray("sessions").getJSONObject(0).getJSONObject("taskResult").getString("incompleteReason").equals(partial.getString("incompleteReason")),"partial task report survives a process reload");
  JSONObject reportedBackup=Repository.validatedBackup(new JSONObject(r.backup()));
  ok(reportedBackup.getJSONArray("sessions").getJSONObject(0).getJSONObject("taskResult").getString("completedWork").equals(partial.getString("completedWork"))&&reportedBackup.getJSONObject("ctdp").getJSONArray("nodes").getJSONObject(0).has("taskResult"),"backup validation preserves both task reports and matching proof snapshots");
  JSONObject invalidReport=new JSONObject(r.backup());invalidReport.getJSONArray("sessions").getJSONObject(0).getJSONObject("taskResult").put("incompleteReason","");
  denied(r,"restore",new JSONObject().put("data",invalidReport),"malformed partial reports are rejected on backup import");
  denied(r,"ctdpConfirm",partial,"a settled task report cannot be submitted twice");
  start(r,"完成剩余 10 个单词");TestClock.advance(2700000);r.tick();command(r,"ctdpConfirm",new JSONObject().put("taskCompleted",true));
  ok(state(r).getJSONArray("sessions").getJSONObject(1).getString("goal").equals("完成剩余 10 个单词")&&state(r).getJSONArray("sessions").getJSONObject(1).getJSONObject("taskResult").getBoolean("completed"),"fully completed tasks retain the original target as their record title");
  start(r,"整理第二组错题");TestClock.advance(2700000);r.tick();command(r,"ctdpInterrupt",new JSONObject().put("action","completion"));
  command(r,"ctdpResolve",new JSONObject().put("decision","allow").put("label","必要来电").put("scope","必须即时接听的来电").put("taskCompleted",false).put("completedWork","整理完前 3 道错题").put("incompleteReason","步骤复盘比预估更耗时"));
  ok(c(r).getJSONObject("main").getInt("count")==3&&state(r).getJSONArray("sessions").getJSONObject(2).getString("goal").equals("整理完前 3 道错题"),"task outcomes remain independent when an actual interruption is allowed by precedent");
  start(r,"预习第四章");TestClock.advance(20000);command(r,"finish");
  denied(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","主动结束"),"early-ending judgments also require a task report");
  command(r,"ctdpResolve",new JSONObject().put("decision","break").put("reason","主动结束").put("taskCompleted",false).put("completedWork","读完第四章导读").put("incompleteReason","未进入正文学习"));
  ok(state(r).getJSONArray("sessions").getJSONObject(3).getString("goal").equals("读完第四章导读")&&c(r).getJSONObject("main").getInt("count")==0,"early interrupted rounds save actual work but retain their original chain judgment");
  Repository.validatedBackup(new JSONObject(r.backup()));
  TestClock.now=java.time.LocalDate.now(java.time.ZoneOffset.ofHours(8)).minusDays(1).atTime(8,0).toInstant(java.time.ZoneOffset.ofHours(8)).toEpochMilli();
  command(r,"reset");command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",1).put("reservationEnabled",false));
  start(r,"复习第一组单词");TestClock.advance(60000);r.tick();command(r,"ctdpConfirm");
  start(r,"整理第三章错题");TestClock.advance(20000);command(r,"pause");command(r,"ctdpResolve",rule("必要来电","必须即时接听的来电，处理后继续本轮"));command(r,"resume");TestClock.advance(40000);r.tick();command(r,"ctdpConfirm");
  String sameChain=c(r).getJSONObject("main").getString("id"),sameProofs=c(r).getJSONArray("nodes").toString(),sameRules=c(r).getJSONArray("precedents").toString(),sameRecords=state(r).getJSONArray("sessions").toString();
  command(r,"ctdpConfigure",new JSONObject().put("focusMinutes",60));snapshot(r,"minimum-before");
  ok(c(r).getJSONObject("main").getString("id").equals(sameChain)&&c(r).getJSONObject("main").getInt("count")==2&&c(r).getJSONArray("history").length()==0,"raising the minimum retains the same chain and its two existing nodes");
  command(r,"ctdpConfigure",new JSONObject().put("focusMinutes",1));snapshot(r,"minimum-after");
  ok(c(r).getJSONObject("main").getString("id").equals(sameChain)&&c(r).getJSONObject("main").getInt("count")==2&&c(r).getJSONArray("history").length()==0,"lowering the minimum from an hour to a minute does not archive or reset the chain");
  ok(c(r).getJSONArray("nodes").toString().equals(sameProofs)&&c(r).getJSONArray("precedents").toString().equals(sameRules)&&state(r).getJSONArray("sessions").toString().equals(sameRecords),"minimum changes preserve precedents proof snapshots and actual study records");
  command(r,"ctdpConfigure",new JSONObject().put("focusMinutes",5));
  start(r,"完成下一轮复盘");
  ok(r.active().getLong("targetMs")==300000&&r.active().getJSONObject("ctdp").getLong("promisedMs")==300000,"the next round freezes the newly selected minimum");
  denied(r,"ctdpConfigure",new JSONObject().put("focusMinutes",1),"an active round's frozen commitment cannot be shortened mid-round");
  TestClock.advance(300000);r.tick();command(r,"ctdpConfirm");
  ok(c(r).getJSONObject("main").getInt("count")==3&&state(r).getJSONArray("sessions").getJSONObject(0).getJSONObject("ctdp").getLong("promisedMs")==60000,"mixed minimum durations can accumulate in one chain without rewriting earlier commitments");
  Repository.validatedBackup(new JSONObject(r.backup()));
  fresh();r=Repository.get(context);
  ok(c(r).getJSONObject("main").getString("id").equals(sameChain)&&c(r).getJSONObject("main").getInt("count")==3&&c(r).getJSONArray("precedents").length()==1,"minimum changes preserve chain and precedents through backup validation and process reload");
  TestClock.now=java.time.LocalDate.now(java.time.ZoneOffset.ofHours(8)).atTime(18,0).toInstant(java.time.ZoneOffset.ofHours(8)).toEpochMilli();
  command(r,"restore",new JSONObject().put("data",testBase));command(r,"ctdpTestMode",new JSONObject().put("enabled",true));snapshot(r,"all-edit-base");
  command(r,"ctdpTestSaveChain",new JSONObject().put("id",c(r).getJSONArray("history").getJSONObject(0).getString("id")).put("count",13).put("reason","测试阶段归档说明已修正"));snapshot(r,"all-edit-archive-saved");
  command(r,"restore",new JSONObject().put("data",testBase));command(r,"ctdpTestMode",new JSONObject().put("enabled",true));
  JSONObject firstProof=null,firstAux=null;
  for(int i=0;i<c(r).getJSONArray("nodes").length();i++){JSONObject n=c(r).getJSONArray("nodes").getJSONObject(i);if(firstProof==null&&"main".equals(n.getString("kind")))firstProof=n;if(firstAux==null&&"aux".equals(n.getString("kind")))firstAux=n;}
  String proofId=firstProof.getString("id"),proofRecord=firstProof.getString("recordId"),auxNodeId=firstAux.getString("id"),archivedOwner=firstProof.getString("chainId");
  long realTotal=0;for(int i=0;i<state(r).getJSONArray("sessions").length();i++)realTotal+=state(r).getJSONArray("sessions").getJSONObject(i).getLong("durationMs");
  int actualRecords=state(r).getJSONArray("sessions").length(), originalNodes=c(r).getJSONArray("nodes").length();
  long proofTime=firstProof.getLong("at");
  command(r,"ctdpTestSaveNode",new JSONObject().put("id",proofId).put("goal","修正任务：完成第一组错题复盘").put("at",proofTime));snapshot(r,"all-edit-node-saved");
  ok(state(r).getJSONArray("sessions").getJSONObject(0).getString("goal").equals("修正任务：完成第一组错题复盘")&&state(r).getJSONArray("sessions").getJSONObject(0).getJSONObject("taskResult").getString("completedWork").equals("修正任务：完成第一组错题复盘"),"editing an archived success node synchronizes the record title and task result");
  ok(c(r).getJSONArray("nodes").length()==originalNodes&&c(r).getJSONArray("history").getJSONObject(0).getInt("count")==13,"editing a node keeps proof count and archived chain length unchanged");
  denied(r,"ctdpTestSaveNode",new JSONObject().put("id",proofId).put("goal","").put("at",proofTime),"empty node titles roll back atomically");
  denied(r,"ctdpTestSaveNode",new JSONObject().put("id",proofId).put("goal","future").put("at",TestClock.now()+1),"future node display times are rejected");
  command(r,"ctdpTestDeleteNode",new JSONObject().put("id",proofId));snapshot(r,"all-edit-node-deleted");
  ok(c(r).getJSONArray("history").getJSONObject(0).getInt("count")==12&&c(r).getJSONArray("nodes").length()==originalNodes-1&&!state(r).getJSONArray("sessions").getJSONObject(0).has("ctdp"),"deleting an archived node reduces only its chain and detaches its record marker");
  ok(state(r).getJSONArray("sessions").getJSONObject(1).getJSONObject("ctdp").getInt("node")==1,"deleting an interior proof renumbers successor record markers consistently");
  int proofIndex=0;for(int i=0;i<c(r).getJSONArray("nodes").length();i++){JSONObject n=c(r).getJSONArray("nodes").getJSONObject(i);if(archivedOwner.equals(n.getString("chainId")))ok(n.getInt("index")==++proofIndex,"remaining archived proof sequence stays contiguous");}
  long totalAfterNode=0;for(int i=0;i<state(r).getJSONArray("sessions").length();i++)totalAfterNode+=state(r).getJSONArray("sessions").getJSONObject(i).getLong("durationMs");
  ok(totalAfterNode==realTotal&&state(r).getJSONArray("sessions").length()==actualRecords,"node cleanup preserves every actual learning record and millisecond");
  Repository.validatedBackup(new JSONObject(r.backup()));
  denied(r,"ctdpTestDeleteNode",new JSONObject().put("id",proofId),"stale node ids cannot delete a different node");
  int priorAux=c(r).getJSONObject("aux").getInt("count");
  command(r,"ctdpTestDeleteNode",new JSONObject().put("id",auxNodeId));
  ok(c(r).getJSONObject("aux").getInt("count")==priorAux-1&&c(r).getJSONArray("history").getJSONObject(0).getInt("count")==12,"current auxiliary node deletion is supported without modifying the main archive");
  String currentOwner=c(r).getJSONObject("main").getString("id");
  command(r,"ctdpTestSaveChain",new JSONObject().put("id",currentOwner).put("count",2).put("best",13));
  String synthetic="";for(int i=0;i<c(r).getJSONArray("nodes").length();i++){JSONObject n=c(r).getJSONArray("nodes").getJSONObject(i);if(currentOwner.equals(n.getString("chainId"))&&n.getInt("index")==1)synthetic=n.getString("id");}
  command(r,"ctdpTestDeleteNode",new JSONObject().put("id",synthetic));
  ok(c(r).getJSONObject("main").getInt("count")==1&&state(r).getJSONArray("sessions").length()==actualRecords,"test-only nodes can be individually deleted without adding or removing study records");
  start(r,"验证调整后的链继续计时");
  denied(r,"ctdpTestDeleteNode",new JSONObject().put("id",auxNodeId),"node changes are locked during active focus");
  TestClock.advance(2700000);r.tick();
  denied(r,"ctdpTestDeleteNode",new JSONObject().put("id",auxNodeId),"node changes are locked while completion is pending");
  command(r,"ctdpConfirm");
  ok(c(r).getJSONObject("main").getInt("count")==2,"real focus can append correctly after individual test-node cleanup");
  Repository.validatedBackup(new JSONObject(r.backup()));fresh();r=Repository.get(context);
  ok(c(r).getJSONObject("main").getInt("count")==2&&c(r).getJSONArray("history").getJSONObject(0).getInt("count")==12,"edited current and archived ledgers survive reload and backup validation");
  command(r,"ctdpTestMode",new JSONObject().put("enabled",false));
  denied(r,"ctdpTestDeleteNode",new JSONObject().put("id",synthetic),"individual node edits require the hidden test switch");
  fresh();r=Repository.get(new Context());
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",1).put("reservationEnabled",false));
  String originalGoal="整理并复习第三章的 20 道错题";
  start(r,originalGoal);TestClock.advance(60000);r.tick();
  command(r,"ctdpConfirm",new JSONObject().put("taskCompleted",false)
      .put("completedWork","整理了前 8 道错题").put("incompleteReason","余下题目还未订正"));
  String root=state(r).getJSONArray("sessions").getJSONObject(0).getString("id");
  TestClock.advance(86400000);
  start(r,"复习英语笔记");TestClock.advance(60000);r.tick();command(r,"ctdpConfirm");
  JSONObject follow=new JSONObject().put("continueFrom",root);
  command(r,"start",follow);
  ok(root.equals(r.active().getString("taskThreadId"))&&originalGoal.equals(r.active().getString("goal")),"follow-up preserves original goal and starts on the originating task");
  denied(r,"start",follow,"active continuation rejects a duplicate launch");
  TestClock.advance(60000);r.tick();
  command(r,"ctdpConfirm",new JSONObject().put("taskCompleted",false)
      .put("completedWork","累计订正了 15 道错题").put("incompleteReason","还有 5 道要复习"));
  String second=state(r).getJSONArray("sessions").getJSONObject(2).getString("id");
  denied(r,"start",follow,"only the newest unfinished round can be continued");
  snapshot(r,"task-continuation-open");
  JSONObject backup=Repository.validatedBackup(new JSONObject(r.backup()));
  ok(root.equals(backup.getJSONArray("sessions").getJSONObject(2).getString("taskThreadId")),"backup preserves the task link");
  command(r,"restore",new JSONObject().put("data",backup));
  TestClock.advance(86400000);
  command(r,"start",new JSONObject().put("continueFrom",second));
  TestClock.advance(60000);r.tick();command(r,"ctdpConfirm");
  JSONObject completedRound=state(r).getJSONArray("sessions").getJSONObject(3);
  ok(root.equals(completedRound.getString("taskThreadId"))&&completedRound.getJSONObject("taskResult").getBoolean("completed"),"completion closes the same task across multiple rounds");
  denied(r,"start",new JSONObject().put("continueFrom",second),"completed thread cannot restart from an older record");
  snapshot(r,"task-continuation-closed");
  command(r,"deleteSession",new JSONObject().put("id",completedRound.getString("id")));
  denied(r,"start",new JSONObject().put("continueFrom",second),"immutable completion proof keeps a task closed after deleting its time record");

  fresh();r=Repository.get(new Context());
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",1).put("reservationEnabled",false));
  String paper="写完一张卷子";
  start(r,paper);TestClock.advance(60000);r.tick();
  command(r,"ctdpConfirm",new JSONObject().put("taskCompleted",false)
      .put("completedWork","写完前 6 道题").put("incompleteReason","剩余题目留到下一轮"));
  TestClock.advance(86400000);
  start(r,"写完剩余题目");TestClock.advance(60000);r.tick();command(r,"ctdpConfirm");
  JSONArray independent=state(r).getJSONArray("sessions");
  String firstRound=independent.getJSONObject(0).getString("id"), lastRound=independent.getJSONObject(1).getString("id");
  JSONObject link=new JSONObject().put("id",lastRound).put("previousId",firstRound);
  snapshot(r,"task-progress-independent");
  denied(r,"linkTaskRound",new JSONObject().put("id",lastRound).put("previousId",lastRound),"must link to an earlier unfinished round");
  command(r,"linkTaskRound",link);
  JSONObject saved=state(r).getJSONArray("sessions").getJSONObject(1);
  JSONObject annotated=c(r).getJSONArray("nodes").getJSONObject(1);
  ok(firstRound.equals(saved.optString("taskThreadId"))&&paper.equals(saved.optString("taskThreadGoal"))
      &&firstRound.equals(annotated.optString("taskThreadId"))&&paper.equals(annotated.optString("taskThreadGoal")),
      "manual linking annotates the saved round and its proof");
  ok(saved.getLong("durationMs")==60000&&"写完剩余题目".equals(saved.getString("goal"))
      &&c(r).getJSONObject("main").getInt("count")==2,"linked rounds retain their duration, original result and chain count");
  denied(r,"linkTaskRound",link,"a completed group cannot be linked a second time");
  JSONObject linkedBackup=Repository.validatedBackup(new JSONObject(r.backup()));
  ok(paper.equals(linkedBackup.getJSONArray("sessions").getJSONObject(1).optString("taskThreadGoal"))
      &&firstRound.equals(linkedBackup.getJSONArray("sessions").getJSONObject(1).optString("taskThreadId")),
      "backup preserves manual goal links");
  snapshot(r,"task-progress-linked");

  fresh();r=Repository.get(new Context());
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",1).put("reservationEnabled",false));
  start(r,paper);TestClock.advance(60000);r.tick();
  command(r,"ctdpConfirm",new JSONObject().put("taskCompleted",false)
      .put("completedWork","写完前 6 道题").put("incompleteReason","下一轮继续"));
  start(r,"完成后半张卷子");TestClock.advance(60000);r.tick();
  command(r,"ctdpConfirm",new JSONObject().put("taskCompleted",false)
      .put("completedWork","又完成 2 道题").put("incompleteReason","最后一题还没完成"));
  JSONArray unfinished=state(r).getJSONArray("sessions");
  String paperId=unfinished.getJSONObject(0).getString("id"), partId=unfinished.getJSONObject(1).getString("id");
  command(r,"linkTaskRound",new JSONObject().put("id",partId).put("previousId",paperId));
  denied(r,"start",new JSONObject().put("continueFrom",paperId),"old rounds cannot resume after a manual link");
  command(r,"start",new JSONObject().put("continueFrom",partId));
  ok(paperId.equals(r.active().getString("taskThreadId"))&&paper.equals(r.active().getString("goal")),
      "continuing an unfinished manual link keeps the original target");
  fresh();Context coldStart=new Context();r=Repository.get(coldStart);
  command(r,"ctdpConfigure",new JSONObject().put("enabled",true).put("focusMinutes",1).put("reservationMinutes",1));
  command(r,"ctdpReserve");
  ok(r.deadlineElapsed()==android.os.SystemClock.value+60000,"reservation sets a recoverable alarm deadline");
  TestClock.advance(5000);
  command(r,"start",new JSONObject().put("goal","After process restart"));
  long expectedEnd=TestClock.now+60000;
  TestClock.advance(90000);fresh();r=Repository.get(coldStart);r.tick();
  JSONObject recoveredPending=c(r).getJSONObject("pending");
  ok("completion".equals(recoveredPending.getString("type"))&&recoveredPending.getLong("at")==expectedEnd,
    "late CTDP countdown recovery uses actual deadline and requires confirmation");
  fresh();r=Repository.get(coldStart);r.tick();
  ok(state(r).getJSONArray("sessions").length()==1&&c(r).getJSONObject("main").getInt("count")==0,
    "recovery does not add duplicate records or grant an unconfirmed node");
  System.out.println("ALL "+checks+" CTDP CHECKS PASSED; preview snapshots exported");
 }
}'''
for name, code in files.items():
    target=src/name;target.parent.mkdir(parents=True,exist_ok=True);target.write_text(code,encoding='utf-8')
for name in ['Repository.java','Ctdp.java']:
    code=(project/'android/app/src/main/java/com/shiguang/focus'/name).read_text(encoding='utf-8')
    if name=='Repository.java': code=code.replace('System.currentTimeMillis()','TestClock.now()')
    (src/'com/shiguang/focus'/name).write_text(code,encoding='utf-8')
classes.mkdir(parents=True,exist_ok=True)
java=Path(os.environ.get('JAVA_HOME','C:/Program Files/Java/jdk-17'))/'bin'
jar=Path(os.environ.get('JSON_JAR',str(project.parent.parent/'work/json.jar'))).resolve()
subprocess.run([str(java/'javac.exe'),'-encoding','UTF-8','-classpath',str(jar),'-d',str(classes),*[str(p) for p in src.rglob('*.java')]],check=True)
result=subprocess.run([str(java/'java.exe'),'-Dfile.encoding=UTF-8','-classpath',str(classes)+';'+str(jar),'com.shiguang.focus.CtdpTest',str(fixtures)],capture_output=True,text=True,encoding='utf-8')
print(result.stdout,result.stderr)
(root/'results.txt').write_text(result.stdout+result.stderr,encoding='utf-8')
raise SystemExit(result.returncode)
