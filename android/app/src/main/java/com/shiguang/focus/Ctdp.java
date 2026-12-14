package com.shiguang.focus;

import org.json.JSONArray;
import org.json.JSONObject;
import java.util.HashSet;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;

/** Protocol ledger. Repository owns synchronization, clocks and persistence. */
public final class Ctdp {
    private Ctdp() {}
    private static void require(boolean value, String message) {
        if (!value) throw new IllegalArgumentException(message);
    }
    private static String id() { return "c" + UUID.randomUUID(); }
    private static JSONObject copy(JSONObject value) throws Exception { return new JSONObject(value.toString()); }
    private static JSONObject chain(String kind, long now) throws Exception {
        return new JSONObject().put("id", id()).put("kind", kind).put("count", 0).put("startedAt", now);
    }
    public static JSONObject defaults(long now) throws Exception {
        return new JSONObject().put("enabled", false).put("testMode", false).put("reservationEnabled", true).put("focusMode", "down").put("focusMinutes", 45).put("reservationMinutes", 15)
            .put("main", chain("main", now)).put("aux", chain("aux", now)).put("mainBest", 0).put("auxBest", 0)
            .put("revision", 0).put("reservation", JSONObject.NULL).put("pending", JSONObject.NULL)
            .put("precedents", new JSONArray()).put("history", new JSONArray()).put("nodes", new JSONArray()).put("events", new JSONArray());
    }
    public static JSONObject data(JSONObject state) { return state.optJSONObject("ctdp"); }
    public static boolean enabled(JSONObject state) { JSONObject c = data(state); return c != null && c.optBoolean("enabled"); }
    private static String ruleAction(String kind, String action) {
        return "main".equals(kind) && ("pause".equals(action) || "finish".equals(action) || "completion".equals(action) || "focusInterruption".equals(action)) ? "focusInterruption" : action;
    }
    /** Merge legacy action buckets without deleting identifiers or changing conditions. */
    public static boolean normalizeRules(JSONObject state) throws Exception {
        JSONObject c=data(state); boolean changed=false;
        JSONArray lists=new JSONArray().put(c.getJSONArray("precedents"));
        JSONArray history=c.getJSONArray("history");
        for(int i=0;i<history.length();i++){JSONArray old=history.getJSONObject(i).optJSONArray("precedents");if(old!=null)lists.put(old);}
        for(int i=0;i<lists.length();i++){JSONArray rules=lists.getJSONArray(i);for(int j=0;j<rules.length();j++){
            JSONObject r=rules.getJSONObject(j);String before=r.optString("action"), after=ruleAction(r.optString("chainKind"),before);
            if(!before.equals(after)){r.put("action",after);changed=true;}
        }}
        if(changed)bump(c);return changed;
    }
    public static boolean active(JSONObject a) { return a != null && a.optJSONObject("ctdp") != null; }
    public static boolean waiting(JSONObject state) {
        JSONObject c = data(state), r = c == null ? null : c.optJSONObject("reservation");
        return r != null && "waiting".equals(r.optString("status"));
    }
    public static boolean obligation(JSONObject state) {
        JSONObject c = data(state);
        return c != null && (c.optJSONObject("reservation") != null || c.optJSONObject("pending") != null || active(state.optJSONObject("active")));
    }
    public static void settled(JSONObject state) { require(!obligation(state), "请先处理本轮专注、预约或待判定事项"); }
    private static void bump(JSONObject c) throws Exception { c.put("revision", c.optLong("revision") + 1); }
    private static String text(JSONObject p, String key, int max) {
        require(p.opt(key) instanceof String, "请填写" + ("reason".equals(key) ? "原因" : "判例名称与适用条件"));
        String result = p.optString(key).trim();
        require(!result.isEmpty() && result.length() <= max, "文字不能为空，且不能超过 " + max + " 字");
        return result;
    }
    private static void event(JSONObject c, String kind, String chainKind, long now, String detail, String recordId) throws Exception {
        JSONArray events = c.getJSONArray("events");
        require(events.length() < 100000, "协议历史已满，请先导出备份");
        events.put(new JSONObject().put("id", id()).put("kind", kind).put("chainKind", chainKind)
            .put("chainId", c.getJSONObject(chainKind).getString("id")).put("at", now).put("detail", detail).put("recordId", recordId));
    }
    private static void archive(JSONObject c, String kind, long now, String reason) throws Exception {
        JSONObject old = copy(c.getJSONObject(kind));
        JSONArray rules = new JSONArray(), all = c.getJSONArray("precedents");
        for (int i = 0; i < all.length(); i++) if (old.getString("id").equals(all.getJSONObject(i).optString("chainId"))) rules.put(all.getJSONObject(i));
        old.put("endedAt", now).put("reason", reason).put("precedents", rules);
        require(c.getJSONArray("history").length() < 10000, "链条历史已满，请先导出备份");
        c.getJSONArray("history").put(old);
        event(c, "broken", kind, now, reason, "");
        c.put(kind, chain(kind, now));
    }
    private static int node(JSONObject c, String kind, JSONObject info, long now) throws Exception {
        JSONObject chain = c.getJSONObject(kind);
        int index = chain.getInt("count") + 1;
        require(c.getJSONArray("nodes").length() < 100000, "协议节点已满，请先导出备份");
        chain.put("count", index);
        c.put(kind + "Best", Math.max(c.optInt(kind + "Best"), index));
        JSONObject item = copy(info).put("id", id()).put("chainId", chain.getString("id")).put("kind", kind).put("index", index).put("at", now);
        c.getJSONArray("nodes").put(item);
        return index;
    }
    public static long remaining(JSONObject state, long now, long elapsed, int boot) {
        JSONObject c = data(state), r = c == null ? null : c.optJSONObject("reservation");
        if (r == null || !"waiting".equals(r.optString("status"))) return 0;
        boolean sameBoot = boot >= 0 && r.optInt("bootCount", -1) == boot;
        long window = r.optLong("deadlineAt") - r.optLong("createdAt");
        long remaining = sameBoot ? r.optLong("deadlineElapsed") - elapsed : r.optLong("deadlineAt") - now;
        return Math.max(0, Math.min(window, remaining));
    }
    public static boolean tick(JSONObject state, long now, long elapsed, int boot) throws Exception {
        if (!waiting(state) || remaining(state, now, elapsed, boot) > 0) return false;
        JSONObject c = data(state), r = c.getJSONObject("reservation");
        r.put("status", "overdue");
        c.put("pending", new JSONObject().put("type", "reservationMissed").put("action", "reservationMissed")
            .put("chainKind", "aux").put("chainId", c.getJSONObject("aux").getString("id"))
            .put("goal", "在预约窗口内开始专注").put("title", r.getString("title")).put("at", now));
        bump(c);
        return true;
    }
    public static void configure(JSONObject state, JSONObject p, long now) throws Exception {
        require(state.optJSONObject("active") == null, "请先结束当前专注");
        settled(state);
        JSONObject c = data(state);
        if (p.has("enabled")) { require(p.opt("enabled") instanceof Boolean, "协议开关无效"); c.put("enabled", p.getBoolean("enabled")); }
        if (p.has("reservationEnabled")) {
            require(p.opt("reservationEnabled") instanceof Boolean, "预约链开关无效");
            c.put("reservationEnabled", p.getBoolean("reservationEnabled"));
        }
        if (p.has("focusMode")) {
            require(p.opt("focusMode") instanceof String && ("up".equals(p.optString("focusMode")) || "down".equals(p.optString("focusMode"))), "专注计时方式无效");
            String mode = p.getString("focusMode");
            if (!mode.equals(c.optString("focusMode", "down"))) {
                if (c.getJSONObject("main").getInt("count") > 0 || rules(c, "main").length() > 0) archive(c, "main", now, "调整计时方式，另起新链");
                c.put("focusMode", mode);
            }
        }
        for (String key : new String[]{"focusMinutes", "reservationMinutes"}) if (p.has(key)) {
            int max = "focusMinutes".equals(key) ? 720 : 60;
            double value = p.optDouble(key);
            require(p.opt(key) instanceof Number && value == Math.floor(value) && value >= 1 && value <= max, "约定时长无效");
            int minutes = (int) value;
            if (minutes != c.getInt(key)) {
                String kind = "focusMinutes".equals(key) ? "main" : "aux";
                if ("aux".equals(kind) && (c.getJSONObject(kind).getInt("count") > 0 || rules(c, kind).length() > 0)) archive(c, kind, now, "调整时长约定，另起新链");
                c.put(key, minutes);
            }
        }
        bump(c);
    }
    public static void restart(JSONObject state, String kind, long now) throws Exception {
        require(validKind(kind), "请选择专注链或预约链");
        require(state.optJSONObject("active") == null, "请先结束当前专注");
        settled(state);
        archive(data(state), kind, now, "主动另起新链"); bump(data(state));
    }
    public static void testMode(JSONObject state, JSONObject params) throws Exception {
        require(params.opt("enabled") instanceof Boolean, "测试开关无效");
        data(state).put("testMode", params.getBoolean("enabled")); bump(data(state));
    }
    private static int testNumber(JSONObject p, String key, int max) {
        double value = p.optDouble(key);
        require(p.opt(key) instanceof Number && value == Math.floor(value) && value >= 0 && value <= max, "测试数值超出范围");
        return (int) value;
    }
    private static void testAudit(JSONObject c, String type, String kind, String chainId, long now, String detail) throws Exception {
        event(c, type, kind, now, detail, "");
        JSONArray events = c.getJSONArray("events");
        events.getJSONObject(events.length()-1).put("chainId", chainId).put("testOnly", true);
    }
    private static void removeChainRows(JSONArray rows, String chainId) throws Exception {
        for (int i = rows.length()-1; i >= 0; i--) if (chainId.equals(rows.getJSONObject(i).optString("chainId"))) rows.remove(i);
    }
    private static int maxCount(JSONObject c, String kind) throws Exception {
        int max = c.getJSONObject(kind).getInt("count"); JSONArray history = c.getJSONArray("history");
        for (int i = 0; i < history.length(); i++) if (kind.equals(history.getJSONObject(i).optString("kind"))) max = Math.max(max, history.getJSONObject(i).getInt("count"));
        return max;
    }
    private static void clearRecordMarkers(JSONObject state, String chainId, int retained, boolean all) throws Exception {
        JSONArray records = state.getJSONArray("sessions");
        for (int i=0;i<records.length();i++) {
            JSONObject r=records.getJSONObject(i), meta=r.optJSONObject("ctdp");
            if (meta != null && chainId.equals(meta.optString("chainId")) && (all || ("success".equals(meta.optString("outcome")) && meta.optInt("node") > retained))) r.remove("ctdp");
        }
    }
    /** Owner-only test edits. All callers run inside Repository's rollback transaction. */
    public static void testEdit(JSONObject state, String operation, JSONObject params, long now) throws Exception {
        JSONObject c=data(state);
        require(c.optBoolean("testMode"), "请先开启隐藏测试开关");
        require(state.optJSONObject("active") == null, "请先结束当前计时，再编辑测试数据"); settled(state);
        String targetId=params.optString("id"); require(!targetId.isEmpty(), "请选择要编辑的数据");
        if (operation.startsWith("node")) {
            JSONArray nodes=c.getJSONArray("nodes");JSONObject target=null;int position=-1;
            for(int i=0;i<nodes.length();i++)if(targetId.equals(nodes.getJSONObject(i).optString("id"))){target=nodes.getJSONObject(i);position=i;break;}
            require(target!=null,"节点已不存在");
            String owner=target.getString("chainId"), recordId=target.optString("recordId"),kind=target.getString("kind");
            JSONObject ownerChain=null;
            if(owner.equals(c.getJSONObject(kind).optString("id")))ownerChain=c.getJSONObject(kind);
            else for(int i=0;i<c.getJSONArray("history").length();i++)if(owner.equals(c.getJSONArray("history").getJSONObject(i).optString("id"))){ownerChain=c.getJSONArray("history").getJSONObject(i);break;}
            require(ownerChain!=null,"节点所属链条已不存在");
            int oldIndex=target.getInt("index");
            boolean deleting="nodeDelete".equals(operation);
            if(deleting) {
                nodes.remove(position);ownerChain.put("count",ownerChain.getInt("count")-1);
                for(int i=0;i<nodes.length();i++){JSONObject n=nodes.getJSONObject(i);if(owner.equals(n.optString("chainId"))&&n.getInt("index")>oldIndex)n.put("index",n.getInt("index")-1);}
            } else {
                require("nodeSave".equals(operation),"未知测试操作");double at=params.optDouble("at");
                require(params.opt("at") instanceof Number&&Double.isFinite(at)&&at==Math.floor(at)&&at>=0&&at<=now,"请选择有效的历史时刻");
                target.put("at",(long)at).put("goal",text(params,"goal",200));
                if(target.has("taskResult"))target.getJSONObject("taskResult").put("completedWork",target.getString("goal"));
            }
            JSONArray records=state.getJSONArray("sessions");
            for(int i=0;i<records.length();i++){
                JSONObject r=records.getJSONObject(i),meta=r.optJSONObject("ctdp");
                if(!recordId.isEmpty()&&recordId.equals(r.optString("id"))) {
                    if(deleting)r.remove("ctdp");
                    else {r.put("goal",target.getString("goal"));if(r.has("taskResult"))r.getJSONObject("taskResult").put("completedWork",target.getString("goal"));}
                } else if(deleting&&meta!=null&&owner.equals(meta.optString("chainId"))&&"success".equals(meta.optString("outcome"))&&meta.optInt("node")>oldIndex)meta.put("node",meta.getInt("node")-1);
            }
            if(!recordId.isEmpty())for(int i=c.getJSONArray("events").length()-1;i>=0;i--){
                JSONObject e=c.getJSONArray("events").getJSONObject(i);
                if("success".equals(e.optString("kind"))&&recordId.equals(e.optString("recordId"))){if(deleting)c.getJSONArray("events").remove(i);else e.put("at",target.getLong("at")).put("detail",target.getString("goal"));}
            }
            // Keep cleanup out of the display log. Validated below as one transaction.
        } else if (operation.startsWith("event")) {
            JSONArray events=c.getJSONArray("events"); JSONObject target=null; int index=-1;
            for(int i=0;i<events.length();i++)if(targetId.equals(events.getJSONObject(i).optString("id"))){target=events.getJSONObject(i);index=i;break;}
            require(target!=null,"时间线记录已不存在");
            String type=target.optString("kind");
            require(!"success".equals(type)&&!"startedOnTime".equals(type)&&!"broken".equals(type),"请通过链条管理调整成功节点或归档");
            if("eventDelete".equals(operation))events.remove(index);
            else {
                require("eventSave".equals(operation),"未知测试操作");
                double at=params.optDouble("at");
                require(params.opt("at") instanceof Number&&Double.isFinite(at)&&at==Math.floor(at)&&at>=0&&at<=now,"请选择有效的历史时刻");
                target.put("at",(long)at).put("detail",text(params,"detail",240));
            }
            // Editing the display log must not append another cleanup log.
            // Proof nodes, counts, precedents and study records remain untouched.
        } else if (operation.startsWith("rule")) {
            JSONArray all=c.getJSONArray("precedents"); JSONObject rule=null; int at=-1;
            for(int i=0;i<all.length();i++) if(targetId.equals(all.getJSONObject(i).optString("id"))){rule=all.getJSONObject(i);at=i;break;}
            require(rule!=null,"判例已不存在"); String kind=rule.getString("chainKind"), owner=rule.getString("chainId");
            boolean deleting="ruleDelete".equals(operation); require(deleting || "ruleSave".equals(operation),"未知测试操作");
            String label=rule.getString("label");
            if(deleting) all.remove(at);
            else {
                String action=ruleAction(kind,params.optString("action"));
                require(("main".equals(kind) && "focusInterruption".equals(action)) || ("aux".equals(kind)&&("reservationMissed".equals(action)||"reservationCancel".equals(action))),"适用操作与链条不匹配");
                rule.put("label",text(params,"label",40)).put("scope",text(params,"scope",160)).put("action",action);label=rule.getString("label");
            }
            JSONArray history=c.getJSONArray("history");
            for(int i=0;i<history.length();i++){
                JSONArray snapshot=history.getJSONObject(i).optJSONArray("precedents");if(snapshot==null)continue;
                for(int j=snapshot.length()-1;j>=0;j--)if(targetId.equals(snapshot.getJSONObject(j).optString("id"))){if(deleting)snapshot.remove(j);else snapshot.put(j,copy(rule));}
            }
            testAudit(c,deleting?"testDeleted":"testEdited",kind,owner,now,(deleting?"测试删除判例 · ":"测试编辑判例 · ")+label);
        } else {
            JSONObject target=null; String kind=""; boolean current=false; int historyIndex=-1;
            for(String k:new String[]{"main","aux"})if(targetId.equals(c.getJSONObject(k).optString("id"))){target=c.getJSONObject(k);kind=k;current=true;}
            JSONArray history=c.getJSONArray("history");
            if(target==null)for(int i=0;i<history.length();i++)if(targetId.equals(history.getJSONObject(i).optString("id"))){target=history.getJSONObject(i);kind=target.getString("kind");historyIndex=i;break;}
            require(target!=null,"链条已不存在"); int oldCount=target.getInt("count");
            if("chainDelete".equals(operation)) {
                for(String key:new String[]{"nodes","precedents","events"})removeChainRows(c.getJSONArray(key),targetId);
                clearRecordMarkers(state,targetId,0,true);
                if(current)c.put(kind,chain(kind,now));else history.remove(historyIndex);
                c.put(kind+"Best",maxCount(c,kind));
                testAudit(c,"testDeleted",kind,c.getJSONObject(kind).getString("id"),now,"测试删除"+("main".equals(kind)?"专注链":"预约链")+" #"+oldCount+"；学习时长保留");
            } else {
                require("chainSave".equals(operation),"未知测试操作"); int count=testNumber(params,"count",10000);
                JSONArray nodes=c.getJSONArray("nodes");require(nodes.length()+Math.max(0,count-oldCount)<=100000,"协议节点已满");
                if(count<oldCount){for(int i=nodes.length()-1;i>=0;i--){JSONObject n=nodes.getJSONObject(i);if(targetId.equals(n.optString("chainId"))&&n.optInt("index")>count)nodes.remove(i);}clearRecordMarkers(state,targetId,count,false);}
                else for(int i=oldCount+1;i<=count;i++)nodes.put(new JSONObject().put("id",id()).put("chainId",targetId).put("kind",kind).put("index",i).put("at",Math.max(target.getLong("startedAt"),current?now:target.getLong("endedAt"))).put("goal","测试调整 · 节点 #"+i).put("durationMs",0).put("testOnly",true));
                target.put("count",count);
                if(!current && params.has("reason")){require(params.opt("reason") instanceof String&&params.getString("reason").length()<=160,"归档说明最多 160 字");target.put("reason",params.getString("reason").trim());}
                int best=current&&params.has("best")?testNumber(params,"best",1000000):Math.max(c.getInt(kind+"Best"),count);
                require(best>=maxCount(c,kind),"历史最长不能小于保留的链条长度");c.put(kind+"Best",best);
                testAudit(c,"testEdited",kind,targetId,now,"测试调整"+("main".equals(kind)?"专注链":"预约链")+" #"+oldCount+" → #"+count);
            }
        }
        bump(c); validated(c,now); validateRecords(state.getJSONArray("sessions"),c);
    }
    public static JSONArray rules(JSONObject c, String kind) throws Exception {
        JSONArray result = new JSONArray(), all = c.getJSONArray("precedents");
        String chainId = c.getJSONObject(kind).getString("id");
        for (int i = 0; i < all.length(); i++) if (chainId.equals(all.getJSONObject(i).optString("chainId"))) result.put(all.getJSONObject(i));
        return result;
    }
    public static void reserve(JSONObject state, JSONObject task, long now, long elapsed, int boot) throws Exception {
        require(enabled(state), "请先开启 CTDP 模式"); settled(state);
        require(state.optJSONObject("active") == null, "请先结束当前专注");
        require(task != null && !task.optBoolean("done"), "请先选择或添加一个任务");
        JSONObject c = data(state);
        require(c.optBoolean("reservationEnabled", true), "预约链未开启，请在规则中开启后预约");
        long window = c.getLong("reservationMinutes") * 60000;
        c.put("reservation", new JSONObject().put("id", id()).put("taskId", task.getString("id")).put("title", task.getString("title"))
            .put("status", "waiting").put("createdAt", now).put("deadlineAt", now + window).put("deadlineElapsed", elapsed + window).put("bootCount", boot));
        event(c, "reserved", "aux", now, task.getString("title") + " · " + c.getInt("reservationMinutes") + " 分钟内开始", "");
        bump(c);
    }
    public static void validateStart(JSONObject state, String taskId) throws Exception {
        JSONObject c = data(state);
        require(c.optJSONObject("pending") == null, "请先处理待判定事项");
        JSONObject r = c.optJSONObject("reservation");
        require(r == null || taskId.equals(r.optString("taskId")), "请先处理当前预约，再切换任务");
    }
    public static void start(JSONObject state, JSONObject a, long now) throws Exception {
        if (!enabled(state)) return;
        JSONObject c = data(state); validateStart(state, a.getString("taskId"));
        JSONObject r = c.optJSONObject("reservation");
        if (r != null) {
            node(c, "aux", new JSONObject().put("goal", "按约开始 · " + a.getString("goal")).put("taskId", a.getString("taskId"))
                .put("title", a.getString("title")).put("reservationId", r.getString("id")).put("byPrecedent", r.optString("precedentId")), now);
            event(c, "startedOnTime", "aux", now, a.getString("goal"), "");
            c.put("reservation", JSONObject.NULL);
        }
        long target = c.getLong("focusMinutes") * 60000;
        a.put("mode", c.optString("focusMode", "down")).put("targetMs", target).put("ctdp", new JSONObject().put("chainId", c.getJSONObject("main").getString("id"))
            .put("promisedMs", target).put("outcome", "active").put("interruptions", 0));
        bump(c);
    }
    public static void interrupt(JSONObject state, String action, long now) throws Exception {
        interrupt(state, action, now, true);
    }
    public static void interrupt(JSONObject state, String action, long now, boolean withdrawable) throws Exception {
        JSONObject c = data(state), pending = c.optJSONObject("pending"), a = state.optJSONObject("active");
        if (pending != null) {
            if ("completion".equals(pending.optString("type"))) { pending.put("type", "interruption"); bump(c); }
            return;
        }
        if ("reservationCancel".equals(action)) {
            require(c.optJSONObject("reservation") != null, "当前没有预约");
            c.getJSONObject("reservation").put("status", "cancelPending");
            c.put("pending", new JSONObject().put("type", action).put("action", action).put("chainKind", "aux")
                .put("chainId", c.getJSONObject("aux").getString("id")).put("goal", "取消本次预约").put("at", now));
        } else {
            require(active(a) && !a.optBoolean("running"), "请先暂停本轮专注");
            require("pause".equals(action) || "finish".equals(action), "中断操作无效");
            c.put("pending", new JSONObject().put("type", "interruption").put("action", action).put("chainKind", "main")
                .put("chainId", a.getJSONObject("ctdp").getString("chainId")).put("goal", a.getString("goal")).put("at", now).put("canWithdraw", withdrawable));
        }
        bump(c);
    }
    public static boolean canWithdraw(JSONObject state) {
        JSONObject c = data(state), a = state.optJSONObject("active");
        JSONObject p = c == null ? null : c.optJSONObject("pending");
        if (p == null || !active(a) || a.optBoolean("running")) return false;
        JSONObject meta = a.optJSONObject("ctdp");
        String action = p.optString("action");
        return "interruption".equals(p.optString("type")) && "main".equals(p.optString("chainKind"))
            && ("pause".equals(action) || "finish".equals(action)) && !p.has("recordId") && p.optBoolean("canWithdraw", true)
            && "active".equals(meta.optString("outcome")) && p.optString("chainId").equals(meta.optString("chainId"))
            && p.optString("chainId").equals(c.optJSONObject("main").optString("id"));
    }
    public static void withdraw(JSONObject state, long now) throws Exception {
        require(canWithdraw(state), "当前事项不能反悔继续，请先处理判定");
        JSONObject c = data(state), p = c.getJSONObject("pending"), a = state.getJSONObject("active");
        event(c, "withdrawn", "main", now, ("pause".equals(p.optString("action")) ? "撤回暂停" : "撤回提前结束") + " · " + a.optString("goal"), "");
        c.put("pending", JSONObject.NULL);
        bump(c);
    }
    public static void finished(JSONObject state, JSONObject a, JSONObject record, long now) throws Exception {
        if (!active(a) || record == null) return;
        JSONObject meta = copy(a.getJSONObject("ctdp"));
        if(a.has("taskResult")) {
            JSONObject result=validatedTaskResult(a.getJSONObject("taskResult"));
            record.put("taskResult",result).put("goal",result.getString("completedWork"));
        }
        String outcome = meta.optString("outcome");
        if ("active".equals(outcome)) {
            meta.put("outcome", "pending");
            JSONObject c = data(state);
            c.put("pending", new JSONObject().put("type", "completion").put("action", "completion").put("chainKind", "main")
                .put("chainId", meta.getString("chainId")).put("recordId", record.getString("id")).put("goal", record.getString("goal"))
                .put("durationMs", record.getLong("durationMs")).put("promisedMs", meta.getLong("promisedMs")).put("at", now));
            bump(c);
        }
        record.put("ctdp", meta);
    }
    private static JSONObject record(JSONObject state, String id) throws Exception {
        JSONArray sessions = state.getJSONArray("sessions");
        for (int i = 0; i < sessions.length(); i++) if (id.equals(sessions.getJSONObject(i).optString("id"))) return sessions.getJSONObject(i);
        throw new IllegalArgumentException("待判定专注记录不存在");
    }
    public static JSONObject validatedTaskResult(JSONObject raw) throws Exception {
        require(raw.opt("completed") instanceof Boolean,"请选择预设任务是否完成");
        boolean completed=raw.getBoolean("completed");
        return new JSONObject().put("completed",completed).put("plannedGoal",text(raw,"plannedGoal",200))
            .put("completedWork",text(raw,"completedWork",200))
            .put("incompleteReason",completed?"":text(raw,"incompleteReason",240));
    }
    static String taskThread(JSONObject record) {
        return record.optString("taskThreadId", record.optString("id"));
    }
    static void copyTaskThread(JSONObject from, JSONObject to) throws Exception {
        if (!from.has("taskThreadId")) return;
        Object value = from.get("taskThreadId");
        require(value instanceof String && !((String)value).isEmpty() && ((String)value).length() <= 200,
            "续做任务编号无效");
        to.put("taskThreadId", value);
        if (from.has("taskThreadGoal")) to.put("taskThreadGoal", text(from, "taskThreadGoal", 200));
    }
    private static JSONObject taskResult(String planned, JSONObject params) throws Exception {
        require(params.opt("taskCompleted") instanceof Boolean,"请选择预设任务是否完成");
        boolean completed=params.getBoolean("taskCompleted");
        return validatedTaskResult(new JSONObject().put("completed",completed).put("plannedGoal",planned)
            .put("completedWork",completed?planned:text(params,"completedWork",200))
            .put("incompleteReason",completed?"":text(params,"incompleteReason",240)));
    }
    private static void reportTask(JSONObject state, JSONObject pending, JSONObject params) throws Exception {
        JSONObject r=record(state,pending.getString("recordId"));
        String planned=r.optJSONObject("taskResult")==null?r.getString("goal"):r.getJSONObject("taskResult").getString("plannedGoal");
        JSONObject result=taskResult(planned,params);
        r.put("taskResult",result).put("goal",result.getString("completedWork"));
    }
    public static void confirm(JSONObject state, JSONObject params, long now) throws Exception {
        JSONObject c = data(state), p = c.optJSONObject("pending");
        require(p != null && "completion".equals(p.optString("type")), "当前没有待确认的完成记录");
        reportTask(state,p,params);
        award(state, p, now, "");
        c.put("pending", JSONObject.NULL); bump(c);
    }
    private static void award(JSONObject state, JSONObject p, long now, String precedentId) throws Exception {
        JSONObject c = data(state), r = record(state, p.getString("recordId")), meta = r.getJSONObject("ctdp");
        require(meta.getString("chainId").equals(c.getJSONObject("main").getString("id")) && "pending".equals(meta.optString("outcome")), "本轮已判定，不能重复入链");
        require(r.getLong("durationMs") >= meta.getLong("promisedMs"), "未达到约定的有效专注时长");
        JSONObject proof=new JSONObject().put("recordId", r.getString("id")).put("goal", r.getString("goal"))
            .put("taskId", r.getString("taskId")).put("title", r.getString("title")).put("durationMs", r.getLong("durationMs")).put("byPrecedent", precedentId);
        if(r.has("taskResult"))proof.put("taskResult",copy(r.getJSONObject("taskResult")));
        copyTaskThread(r, proof);
        int index = node(c, "main", proof, now);
        meta.put("outcome", "success").put("node", index);
        event(c, "success", "main", now, r.getString("goal"), r.getString("id"));
    }
    private static JSONObject precedent(JSONObject c, JSONObject pending, JSONObject params, long now) throws Exception {
        JSONArray all = c.getJSONArray("precedents"); String selected = params.optString("precedentId");
        if (!selected.isEmpty()) {
            for (int i = 0; i < all.length(); i++) {
                JSONObject rule = all.getJSONObject(i);
                if (selected.equals(rule.optString("id"))) {
                    require(rule.getString("chainId").equals(pending.getString("chainId")) && ruleAction(rule.getString("chainKind"),rule.getString("action")).equals(ruleAction(pending.getString("chainKind"),pending.getString("action"))), "判例不适用于本次中断");
                    return rule;
                }
            }
            throw new IllegalArgumentException("判例不存在");
        }
        String label = text(params, "label", 40), scope = text(params, "scope", 160);
        require(all.length() < 10000, "判例已满，请先导出备份");
        JSONObject rule = new JSONObject().put("id", id()).put("chainId", pending.getString("chainId")).put("chainKind", pending.getString("chainKind"))
            .put("action", ruleAction(pending.getString("chainKind"),pending.getString("action"))).put("label", label).put("scope", scope).put("createdAt", now);
        all.put(rule);
        return rule;
    }
    /** Returns true when Repository must save and end the paused active timer. */
    public static boolean resolve(JSONObject state, JSONObject params, long now) throws Exception {
        JSONObject c = data(state), p = c.optJSONObject("pending");
        require(p != null && !"completion".equals(p.optString("type")), "请先选择需要判定的中断");
        String decision = params.optString("decision"), kind = p.getString("chainKind"), action = p.getString("action");
        require("break".equals(decision) || "allow".equals(decision), "请选择断链或形成判例");
        boolean breaking = "break".equals(decision);
        String reason = breaking ? text(params, "reason", 160) : "";
        JSONObject rule = breaking ? null : precedent(c, p, params, now);
        String ruleId = rule == null ? "" : rule.getString("id");
        boolean finish = false;
        if ("aux".equals(kind)) {
            if (breaking || "reservationCancel".equals(action)) c.put("reservation", JSONObject.NULL);
            else c.getJSONObject("reservation").put("status", "exceptionAllowed").put("precedentId", ruleId);
        } else if (p.has("recordId")) {
            reportTask(state,p,params);
            if (breaking) record(state, p.getString("recordId")).getJSONObject("ctdp").put("outcome", "broken");
            else award(state, p, now, ruleId);
        } else {
            JSONObject a = state.optJSONObject("active"); require(active(a), "本轮计时已不存在");
            JSONObject meta = a.getJSONObject("ctdp");
            meta.put("interruptions", meta.optInt("interruptions") + 1);
            if (breaking || "finish".equals(action)) {
                a.put("taskResult",taskResult(a.getString("goal"),params));
                meta.put("outcome", breaking ? "broken" : "exception"); finish = true;
            }
        }
        if (breaking) archive(c, kind, now, reason);
        else event(c, "precedentApplied", kind, now, rule.getString("label") + "：" + rule.getString("scope"), p.optString("recordId"));
        c.put("pending", JSONObject.NULL); bump(c);
        return finish;
    }
    public static void recordChanged(JSONObject state, JSONObject record, String operation, long now) throws Exception {
        if (record.optJSONObject("ctdp") == null) return;
        JSONObject c = data(state), pending = c.optJSONObject("pending");
        require(pending == null || !record.getString("id").equals(pending.optString("recordId")), "请先完成这条记录的协议判定");
        // Ledger snapshots deliberately remain unchanged when the time ledger is edited.
        event(c, "recordChanged", "main", now, operation + " · " + record.optString("goal") + "；链条结果保留", record.getString("id"));
        c.getJSONArray("events").getJSONObject(c.getJSONArray("events").length() - 1).put("chainId", record.getJSONObject("ctdp").getString("chainId"));
        bump(c);
    }
    public static JSONObject validated(JSONObject raw, long now) throws Exception {
        if (raw == null) return defaults(now);
        require(raw.opt("enabled") instanceof Boolean, "CTDP 开关格式无效");
        JSONObject clean = defaults(now);
        clean.put("enabled", raw.getBoolean("enabled"));
        if (raw.has("reservationEnabled")) {
            require(raw.opt("reservationEnabled") instanceof Boolean, "预约链开关格式无效");
            clean.put("reservationEnabled", raw.getBoolean("reservationEnabled"));
        }
        if (raw.has("focusMode")) {
            require(raw.opt("focusMode") instanceof String && ("up".equals(raw.optString("focusMode")) || "down".equals(raw.optString("focusMode"))), "专注计时方式格式无效");
            clean.put("focusMode", raw.getString("focusMode"));
        }
        for (String key : new String[]{"focusMinutes", "reservationMinutes", "mainBest", "auxBest", "revision"}) {
            double value = raw.optDouble(key); int max = "focusMinutes".equals(key) ? 720 : "reservationMinutes".equals(key) ? 60 : 1000000;
            require(raw.opt(key) instanceof Number && value == Math.floor(value) && value >= (key.endsWith("Minutes") ? 1 : 0) && value <= max, "CTDP 数值无效");
            clean.put(key, (long) value);
        }
        require(raw.optJSONObject("reservation") == null && raw.optJSONObject("pending") == null, "请在结束预约与判定后导出 CTDP 备份");
        HashSet<String> chainIds = new HashSet<>(), ids = new HashSet<>();
        for (String kind : new String[]{"main", "aux"}) {
            JSONObject item = validateChain(raw.getJSONObject(kind), kind);
            require(chainIds.add(item.getString("id")) && item.getInt("count") <= clean.getInt(kind + "Best"), "链条计数无效");
            clean.put(kind, item);
        }
        JSONArray history = raw.getJSONArray("history"); require(history.length() <= 10000, "链条历史过多");
        for (int i = 0; i < history.length(); i++) {
            JSONObject h = history.getJSONObject(i); String kind = h.optString("kind");
            JSONObject item = validateChain(h, kind);
            require(chainIds.add(item.getString("id")) && h.optLong("endedAt", -1) >= item.getLong("startedAt") && h.optString("reason").length() <= 160, "链条历史无效");
            clean.getJSONArray("history").put(item.put("endedAt", h.getLong("endedAt")).put("reason", h.getString("reason")));
        }
        JSONArray rules = raw.getJSONArray("precedents"); require(rules.length() <= 10000, "协议判例过多");
        for (int i = 0; i < rules.length(); i++) {
            JSONObject r = rules.getJSONObject(i);
            require(ids.add(r.getString("id")) && chainIds.contains(r.optString("chainId")) && validKind(r.optString("chainKind")) && validAction(r.optString("action")) && r.optLong("createdAt", -1) >= 0, "协议判例无效");
            String normalizedAction=ruleAction(r.getString("chainKind"),r.getString("action"));
            require("main".equals(r.getString("chainKind")) ? "focusInterruption".equals(normalizedAction) : "reservationMissed".equals(normalizedAction)||"reservationCancel".equals(normalizedAction), "判例适用范围与链条不匹配");
            clean.getJSONArray("precedents").put(new JSONObject().put("id", r.getString("id")).put("chainId", r.getString("chainId"))
                .put("chainKind", r.getString("chainKind")).put("action", ruleAction(r.getString("chainKind"),r.getString("action"))).put("label", text(r, "label", 40)).put("scope", text(r, "scope", 160)).put("createdAt", r.getLong("createdAt")));
        }
        for (String key : new String[]{"nodes", "events"}) {
            JSONArray array = raw.getJSONArray(key); require(array.length() <= 100000, "协议记录过多");
            for (int i = 0; i < array.length(); i++) {
                JSONObject item = array.getJSONObject(i);
                require(ids.add(item.getString("id")) && chainIds.contains(item.optString("chainId")) && item.optLong("at", -1) >= 0 && item.toString().length() <= 4096, "协议记录无效");
                if ("nodes".equals(key)) require(validKind(item.optString("kind")) && item.optInt("index") > 0 && item.optString("goal").length() <= 240, "协议节点无效");
                if(item.has("taskResult"))validatedTaskResult(item.getJSONObject("taskResult"));
                if(item.has("taskThreadId"))copyTaskThread(item, item);
                clean.getJSONArray(key).put(copy(item));
            }
        }
        // Validate current AND archived counts against proof snapshots in one pass.
        Map<String, JSONObject> chains = new HashMap<>();
        Map<String, Integer> counts = new HashMap<>();
        for (String kind : new String[]{"main", "aux"}) chains.put(clean.getJSONObject(kind).getString("id"), clean.getJSONObject(kind));
        JSONArray oldChains = clean.getJSONArray("history"), nodes = clean.getJSONArray("nodes"), events = clean.getJSONArray("events");
        for (int i = 0; i < oldChains.length(); i++) chains.put(oldChains.getJSONObject(i).getString("id"), oldChains.getJSONObject(i));
        for (int i = 0; i < nodes.length(); i++) {
            JSONObject n = nodes.getJSONObject(i); String chainId = n.getString("chainId");
            require(chains.get(chainId).getString("kind").equals(n.getString("kind")), "协议节点归属无效");
            int index = counts.getOrDefault(chainId, 0) + 1; double supplied = n.optDouble("index");
            require(n.opt("index") instanceof Number && supplied == index, "协议节点顺序无效");
            counts.put(chainId, index);
        }
        for (JSONObject item : chains.values()) require(counts.getOrDefault(item.getString("id"), 0) == item.getInt("count") && item.getInt("count") <= clean.getInt(item.getString("kind") + "Best"), "协议节点与计数不一致");
        for (int i = 0; i < events.length(); i++) require(chains.get(events.getJSONObject(i).getString("chainId")).getString("kind").equals(events.getJSONObject(i).optString("chainKind")), "协议日志归属无效");
        for (int i = 0; i < clean.getJSONArray("precedents").length(); i++) {
            JSONObject r = clean.getJSONArray("precedents").getJSONObject(i);
            require(chains.get(r.getString("chainId")).getString("kind").equals(r.getString("chainKind")), "协议判例归属无效");
        }
        return clean;
    }
    private static boolean validKind(String kind) { return "main".equals(kind) || "aux".equals(kind); }
    public static void validateRecords(JSONArray records, JSONObject c) throws Exception {
        HashSet<String> mainChains = new HashSet<>();
        mainChains.add(c.getJSONObject("main").getString("id"));
        JSONArray old = c.getJSONArray("history"), nodes = c.getJSONArray("nodes");
        for (int i = 0; i < old.length(); i++) if ("main".equals(old.getJSONObject(i).optString("kind"))) mainChains.add(old.getJSONObject(i).getString("id"));
        Map<String, JSONObject> proofs = new HashMap<>();
        for (int i = 0; i < nodes.length(); i++) if ("main".equals(nodes.getJSONObject(i).optString("kind"))) proofs.put(nodes.getJSONObject(i).optString("recordId"), nodes.getJSONObject(i));
        for (int i = 0; i < records.length(); i++) {
            JSONObject record = records.getJSONObject(i), meta = record.optJSONObject("ctdp");
            if (meta == null) continue;
            require(mainChains.contains(meta.optString("chainId")), "专注记录引用了不存在的主链");
            if ("success".equals(meta.optString("outcome"))) {
                JSONObject proof = proofs.get(record.getString("id"));
                require(proof != null && proof.getString("chainId").equals(meta.getString("chainId")) && proof.getInt("index") == meta.getInt("node") && proof.optLong("durationMs") >= meta.getLong("promisedMs"), "成功记录与链条凭据不一致");
            }
        }
    }
    private static boolean validAction(String action) { return "focusInterruption".equals(action) || "pause".equals(action) || "finish".equals(action) || "completion".equals(action) || "reservationMissed".equals(action) || "reservationCancel".equals(action); }
    private static JSONObject validateChain(JSONObject item, String kind) throws Exception {
        require(validKind(kind) && kind.equals(item.optString("kind")) && !item.optString("id").isEmpty() && item.optString("id").length() <= 100, "链条编号无效");
        double count = item.optDouble("count");
        require(item.opt("count") instanceof Number && count == Math.floor(count) && count >= 0 && count <= 100000 && item.optLong("startedAt", -1) >= 0, "链条数据无效");
        return new JSONObject().put("id", item.getString("id")).put("kind", kind).put("count", (int) count).put("startedAt", item.getLong("startedAt"));
    }
}
