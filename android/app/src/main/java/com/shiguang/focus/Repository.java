package com.shiguang.focus;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.SystemClock;
import android.provider.Settings;
import org.json.JSONArray;
import org.json.JSONObject;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.UUID;

/** Single synchronized owner of tasks, focus intervals, and timer state. */
public final class Repository {
    private static Repository instance;
    public static synchronized Repository get(Context ctx) {
        if (instance == null) instance = new Repository(ctx.getApplicationContext());
        return instance;
    }
    private final Context ctx;
    private final SharedPreferences prefs;
    private final SharedPreferences timerProgress;
    private String unreadableState;
    private static final String READ_ERROR = "无法读取本机数据，原始内容已保留。请导出原始数据或恢复有效备份。";
    private JSONObject state;
    private boolean completed, reviewDue;
    private long widgetDataRevision;
    private static final long MAX_UP = 24L * 60 * 60 * 1000;
    private static final List<String> TASK_ICONS = Arrays.asList("book", "read", "language", "code", "pen", "coffee");
    private static final List<String> DIALS = Arrays.asList("digits", "rain", "flip", "sand", "breath", "minimal", "plant");
    private static final List<String> THEMES = Arrays.asList("light", "dark", "system");

    private Repository(Context c) {
        ctx = c; prefs = c.getSharedPreferences("focus", Context.MODE_PRIVATE);
        timerProgress = c.getSharedPreferences("focus_progress", Context.MODE_PRIVATE);
        loadState();
    }

    private void loadState() {
        Object stored = prefs.getAll().get("state");
        if (stored == null) {
            if (unreadableState == null) state = defaults();
            return;
        }
        String raw = String.valueOf(stored);
        try {
            state = new JSONObject(raw);
            require(state.getInt("schemaVersion") == 1, READ_ERROR);
            state.getJSONArray("tasks");
            state.getJSONArray("sessions");
            state.getJSONObject("settings");
            boolean migrate = !state.has("ctdp");
            if (migrate) state.put("ctdp", Ctdp.defaults(System.currentTimeMillis()));
            state.getJSONObject("ctdp");
            if (!state.isNull("active")) state.getJSONObject("active");
            if (Ctdp.normalizeRules(state)) migrate = true;
            JSONObject preferences = settings();
            boolean needsSettingsMigration = !preferences.has("dial") || !preferences.has("oled") || !preferences.has("hapticsEnabled") || preferences.has("haptics") || preferences.has("hapticStrength") || !preferences.has("promptFocusGoal");
            if (needsSettingsMigration) {
                if (!preferences.has("dial")) preferences.put("dial", "rain");
                if (!preferences.has("oled")) preferences.put("oled", false);
                preferences.put("hapticsEnabled", feedbackEnabled(preferences));
                preferences.remove("haptics");
                preferences.remove("hapticStrength");
                if (!preferences.has("promptFocusGoal")) preferences.put("promptFocusGoal", false);
                migrate = true;
            }
            JSONObject a = active();
            if (a != null) {
                if (a.optString("roundId").isEmpty()) {
                    a.put("roundId", UUID.randomUUID().toString());
                    migrate = true;
                }
                restoreProgress(a);
            }
            // A powered-off device is not study time. Recover only the last checkpoint.
            if (a != null && a.optBoolean("running") && lostClock(a)) {
                long elapsed = Math.max(a.optLong("baseMs"), a.optLong("checkpointMs"));
                append(a, Math.max(0, elapsed - a.optLong("baseMs")));
                a.put("baseMs", elapsed); a.put("running", false);
                if (Ctdp.active(a)) Ctdp.interrupt(state, "pause", System.currentTimeMillis(), false);
                migrate = true;
            }
            if (migrate) save();
            unreadableState = null;
        } catch (Exception ex) {
            unreadableState = raw;
            state = defaults();
            android.util.Log.e("Focus", "Cannot load saved state", ex);
        }
    }

    private void restoreProgress(JSONObject active) throws Exception {
        String raw = timerProgress.getString("checkpoint", null);
        if (raw == null || !active.optBoolean("running")) return;
        try {
            JSONObject progress = new JSONObject(raw);
            if (active.getString("roundId").equals(progress.getString("roundId"))
                    && active.getLong("startedElapsed") == progress.getLong("startedElapsed")) {
                long value = progress.getLong("checkpointMs");
                if (value > active.optLong("checkpointMs") && value <= limit(active))
                    active.put("checkpointMs", value);
            }
        } catch (org.json.JSONException ex) {
            android.util.Log.e("Focus", "Invalid timer checkpoint", ex);
        }
    }

    private void saveProgress(JSONObject active, long elapsed) throws Exception {
        JSONObject progress = new JSONObject().put("roundId", active.getString("roundId"))
            .put("startedElapsed", active.getLong("startedElapsed")).put("checkpointMs", elapsed);
        if (!timerProgress.edit().putString("checkpoint", progress.toString()).commit())
            throw new IllegalStateException("计时进度保存失败");
        active.put("checkpointMs", elapsed);
    }
    private int bootCount() {
        try { return Settings.Global.getInt(ctx.getContentResolver(), "boot_count", -1); }
        catch (SecurityException ignored) { return -1; }
    }
    private boolean lostClock(JSONObject a) {
        int before = a.optInt("bootCount", -1), current = bootCount();
        if (before >= 0 && current >= 0) return before != current;
        // Some ROMs omit boot_count. A fresh uptime must not erase the saved progress.
        long last = a.optLong("startedElapsed") + Math.max(0, a.optLong("checkpointMs") - a.optLong("baseMs"));
        long now = SystemClock.elapsedRealtime();
        return now < last || Math.abs((System.currentTimeMillis() - a.optLong("startedAt"))
            - (now - a.optLong("startedElapsed"))) > 120000L;
    }
    // Absolute monotonic deadline is unchanged by a process restart or a wall-clock adjustment.
    public synchronized long deadlineElapsed() {
        JSONObject a = active();
        if (a != null && a.optBoolean("running"))
            return a.optLong("startedElapsed") + Math.max(0, limit(a) - a.optLong("baseMs"));
        if (!reservationWaiting()) return 0;
        long now = SystemClock.elapsedRealtime();
        return now + Ctdp.remaining(state, System.currentTimeMillis(), now, bootCount());
    }
    private static JSONObject object(String value) { try {return new JSONObject(value);}catch(Exception e){throw new IllegalStateException(e);} }
    private static JSONObject defaultsBase() {
        return object("{\"schemaVersion\":1,\"selectedTaskId\":\"learn\",\"active\":null,\"sessions\":[],\"settings\":{\"goal\":120,\"dial\":\"rain\",\"oled\":false,\"theme\":\"system\",\"sound\":true,\"hapticsEnabled\":true,\"keepAwake\":false,\"promptFocusGoal\":false},\"tasks\":[{\"id\":\"learn\",\"title\":\"深度学习\",\"color\":\"#087dff\",\"icon\":\"book\",\"mode\":\"down\",\"minutes\":25,\"done\":false},{\"id\":\"read\",\"title\":\"阅读与思考\",\"color\":\"#8b70e8\",\"icon\":\"read\",\"mode\":\"up\",\"minutes\":25,\"done\":false},{\"id\":\"english\",\"title\":\"英语练习\",\"color\":\"#ed9b45\",\"icon\":\"language\",\"mode\":\"down\",\"minutes\":30,\"done\":false}]}");
    }
    private static JSONObject defaults() {
        try { return defaultsBase().put("ctdp", Ctdp.defaults(System.currentTimeMillis())); }
        catch (Exception ex) { throw new IllegalStateException(ex); }
    }
    private void save() { if (!prefs.edit().putString("state", state.toString()).commit()) throw new IllegalStateException("本机存储失败，请检查可用空间"); }
    public synchronized String widgetSnapshot() {return "{\"theme\":" + JSONObject.quote(settings().optString("theme","system")) + ",\"sessions\":" + sessions().toString() + "}";}
    public synchronized long widgetDataRevision() {return widgetDataRevision;}
    public synchronized String widgetTheme() {return settings().optString("theme","system");}
    public synchronized JSONObject active() { return state.optJSONObject("active"); }
    public synchronized JSONObject protocol() { return Ctdp.data(state); }
    public synchronized boolean reservationWaiting() { return Ctdp.waiting(state); }
    public synchronized boolean hasServiceWork() { return active() != null || reservationWaiting(); }
    public synchronized long reservationRemaining() { return Ctdp.remaining(state, System.currentTimeMillis(), SystemClock.elapsedRealtime(), bootCount()); }
    public synchronized JSONObject settings() { return state.optJSONObject("settings"); }
    private JSONArray tasks() { return state.optJSONArray("tasks"); }
    private JSONArray sessions() { return state.optJSONArray("sessions"); }
    private JSONObject findTask(String id) {
        for (int i = 0; i < tasks().length(); i++) { JSONObject t = tasks().optJSONObject(i); if (id.equals(t.optString("id"))) return t; }
        return null;
    }
    private long limit(JSONObject a) { return "down".equals(a.optString("mode")) ? a.optLong("targetMs") : MAX_UP; }
    public synchronized long elapsed() {
        JSONObject a = active(); if (a == null) return 0;
        long delta = a.optBoolean("running") ? Math.max(0, SystemClock.elapsedRealtime() - a.optLong("startedElapsed")) : 0;
        return Math.min(limit(a), a.optLong("baseMs") + delta);
    }
    private void append(JSONObject a, long duration) throws Exception {
        JSONArray segments = a.getJSONArray("segments");
        if (duration > 0) {
            long start = a.getLong("startedAt");
            segments.put(new JSONObject().put("start", start).put("end", start + duration));
        }
    }

    // Reconcile a wall-clock rollback without changing measured durations or counting a pause.
    private static void reconcileSegments(JSONArray segments, long latestEnd) throws Exception {
        for (int i = segments.length() - 1; i >= 0; i--) {
            JSONObject segment = segments.getJSONObject(i);
            long end = segment.getLong("end");
            if (end > latestEnd) {
                long start = segment.getLong("start") - (end - latestEnd);
                require(start >= 0, "系统时间异常，请校准后重试");
                segment.put("start", start).put("end", latestEnd);
            }
            latestEnd = segment.getLong("start");
        }
    }
    private void finish() throws Exception {
        JSONObject a = active(); if (a == null) return; long ms = elapsed();
        if (a.optBoolean("running")) append(a, Math.max(0, ms - a.optLong("baseMs")));
        JSONArray segments = a.getJSONArray("segments");
        if (ms > 10000 && segments.length() > 0) {
            reconcileSegments(segments, System.currentTimeMillis());
            JSONObject record = new JSONObject().put("id", "s" + UUID.randomUUID()).put("taskId", a.getString("taskId")).put("title", a.getString("title")).put("goal", a.optString("goal", "")).put("color", a.getString("color")).put("mode", a.getString("mode")).put("startAt", segments.getJSONObject(0).getLong("start")).put("endAt", segments.getJSONObject(segments.length() - 1).getLong("end")).put("durationMs", ms).put("segments", segments);
            Ctdp.copyTaskThread(a, record);
            sessions().put(record);
            Ctdp.finished(state, a, record, ms == limit(a) ? record.getLong("endAt") : System.currentTimeMillis());
        }
        state.put("active", JSONObject.NULL);
        widgetDataRevision++;
    }
    public synchronized void checkpoint() { tick(true); }
    public synchronized void tick() { tick(false); }
    private void tick(boolean leaving) {
        try {
            long now = System.currentTimeMillis(), realtime = SystemClock.elapsedRealtime();
            boolean waiting = Ctdp.waiting(state);
            int boot = waiting ? bootCount() : -1;
            boolean reservationExpired = waiting && Ctdp.remaining(state, now, realtime, boot) == 0;
            JSONObject a = active();
            boolean running = a != null && a.optBoolean("running");
            long effective = running ? elapsed() : 0;
            boolean timerFinished = running && effective >= limit(a);
            if (reservationExpired || timerFinished) {
                String checkpoint = state.toString();
                long revisionBefore = widgetDataRevision;
                try {
                    if (reservationExpired) Ctdp.tick(state, now, realtime, boot);
                    if (timerFinished) finish();
                    save();
                } catch (Exception ex) {
                    state = object(checkpoint);
                    widgetDataRevision = revisionBefore;
                    throw ex;
                }
                completed = timerFinished;
                reviewDue = reservationExpired || protocol().optJSONObject("pending") != null;
                if (timerFinished) HeatmapWidget.requestUpdate(ctx);
            } else if (running && effective - a.optLong("checkpointMs") >= (leaving ? 1 : 30000)) {
                saveProgress(a, effective);
            }
        } catch (Exception ex) { android.util.Log.e("Focus", "Timer checkpoint failed", ex); }
    }
    public synchronized boolean consumeCompletion() { boolean c = completed; completed = false; return c; }
    public synchronized boolean consumeReview() { boolean due = reviewDue; reviewDue = false; return due; }
    public synchronized String snapshot() throws Exception {
        tick();
        String stored = state.toString();
        return new JSONObject(stored).put("elapsedMs", elapsed())
            .put("dataBytes", stored.getBytes(java.nio.charset.StandardCharsets.UTF_8).length)
            .put("reservationRemainingMs", reservationRemaining()).toString();
    }
    public synchronized String timerSnapshot() throws Exception {
        tick();
        return new JSONObject().put("active", active() == null ? JSONObject.NULL : active())
            .put("elapsedMs", elapsed()).put("sessionCount", sessions().length())
            .put("selectedTaskId", state.optString("selectedTaskId")).put("ctdpRevision", protocol().optLong("revision"))
            .put("reservationRemainingMs", reservationRemaining()).toString();
    }
    public synchronized String backup() throws Exception {
        if (unreadableState != null) return unreadableState;
        Ctdp.settled(state);
        return new JSONObject(state.toString()).put("active", JSONObject.NULL).toString(2);
    }
    private void ensureIdle() { if (active() != null) throw new IllegalArgumentException("请先结束当前专注"); }
    private void taskEditable(String id) {
        if (active() != null && id.equals(active().optString("taskId"))) throw new IllegalArgumentException("请先结束该任务的专注");
        JSONObject reserved = protocol().optJSONObject("reservation");
        if (reserved != null && id.equals(reserved.optString("taskId"))) throw new IllegalArgumentException("请先处理该任务的预约");
    }
    private void pauseTimer() throws Exception {
        JSONObject a = active();
        if (a != null && a.optBoolean("running")) { long ms = elapsed(); append(a, ms - a.optLong("baseMs")); a.put("baseMs", ms).put("running", false).put("checkpointMs", ms); }
    }
    private void selectFirst() throws Exception {
        state.put("selectedTaskId", "");
        for (int i = 0; i < tasks().length(); i++) if (!tasks().getJSONObject(i).optBoolean("done")) { state.put("selectedTaskId", tasks().getJSONObject(i).getString("id")); break; }
    }
    private static void require(boolean ok, String msg) { if (!ok) throw new IllegalArgumentException(msg); }
    private static String focusGoal(JSONObject data, boolean required) {
        require(!data.has("goal") || data.opt("goal") instanceof String, "任务目标格式无效");
        String goal = data.optString("goal", "").replaceAll("^[\\s\\p{Z}]+|[\\s\\p{Z}]+$", "");
        require(!required || !goal.isEmpty(), "请填写本次任务目标");
        require(goal.length() <= 200, "任务目标最多 200 字");
        return goal;
    }
    private static boolean validColor(String c) { return c.matches("#[a-fA-F0-9]{6}"); }
    private JSONObject continuationSource(JSONObject params) throws Exception {
        if (!params.has("continueFrom")) return null;
        require(Ctdp.enabled(state), "请先开启 CTDP 专注");
        return unfinishedTask(params.getString("continueFrom"));
    }
    private JSONObject unfinishedTask(String id) throws Exception {
        JSONObject source = null;
        for (int i = sessions().length() - 1; i >= 0; i--) {
            JSONObject entry = sessions().getJSONObject(i);
            if (id.equals(entry.optString("id"))) { source = entry; break; }
        }
        require(source != null && source.optJSONObject("ctdp") != null, "这条专注记录已不可续做");
        JSONObject result = source.optJSONObject("taskResult");
        require(result != null && Boolean.FALSE.equals(result.opt("completed")), "只有未完成的任务可以续做");
        String thread = Ctdp.taskThread(source);
        require(thread.length() <= 200, "续做任务编号无效");
        for (int i = sessions().length() - 1; i >= 0; i--) {
            JSONObject entry = sessions().getJSONObject(i);
            if (!thread.equals(Ctdp.taskThread(entry))) continue;
            require(id.equals(entry.getString("id")), "请从这项任务的最新记录续做");
            break;
        }
        JSONArray nodes = protocol().getJSONArray("nodes");
        for (int i = 0; i < nodes.length(); i++) {
            JSONObject node = nodes.getJSONObject(i);
            JSONObject outcome = node.optJSONObject("taskResult");
            require(!thread.equals(node.optString("taskThreadId")) || outcome == null ||
                !outcome.optBoolean("completed"), "这项任务已完成");
        }
        return source;
    }
    private void linkTaskRound(JSONObject params) throws Exception {
        ensureIdle();
        Ctdp.settled(state);
        String id = params.getString("id");
        JSONObject source = unfinishedTask(params.getString("previousId"));
        require(!id.equals(source.getString("id")), "请选择更早的未完成目标");
        JSONArray entries = sessions();
        JSONObject target = null;
        boolean afterSource = false;
        for (int i = 0; i < entries.length(); i++) {
            JSONObject entry = entries.getJSONObject(i);
            if (entry == source) afterSource = true;
            if (id.equals(entry.optString("id"))) {
                require(afterSource && entry.getLong("startAt") >= source.getLong("endAt"),
                    "只能关联到本轮开始前的目标");
                target = entry;
            }
            require(!id.equals(entry.optString("taskThreadId")), "这条记录已属于一个任务");
        }
        require(target != null && target.optJSONObject("ctdp") != null &&
            target.optJSONObject("taskResult") != null && !target.has("taskThreadId"),
            "请选择尚未关联且已确认结果的 CTDP 记录");
        String thread = Ctdp.taskThread(source);
        JSONArray nodes = protocol().getJSONArray("nodes");
        String goal = source.optString("taskThreadGoal",
            Ctdp.validatedTaskResult(source.getJSONObject("taskResult")).getString("plannedGoal"));
        target.put("taskThreadId", thread).put("taskThreadGoal", goal);
        for (int i = 0; i < nodes.length(); i++) {
            JSONObject node = nodes.getJSONObject(i);
            require(!id.equals(node.optString("taskThreadId")), "这条记录已属于一个任务");
            if ("main".equals(node.optString("kind")) && id.equals(node.optString("recordId")))
                Ctdp.copyTaskThread(target, node);
        }
        Ctdp.recordChanged(state, target, "关联到目标：" + goal, System.currentTimeMillis());
    }
    private static boolean validIcon(String i) { return TASK_ICONS.contains(i); }
    private static void validateTask(JSONObject t) {
        require(!t.optString("title").trim().isEmpty() && t.optString("title").length() <= 40, "请输入 1–40 字的任务名称");
        require(validColor(t.optString("color")) && validIcon(t.optString("icon")), "任务颜色或图标无效");
        require("up".equals(t.optString("mode")) || "down".equals(t.optString("mode")), "计时模式无效");
        double m = t.optDouble("minutes", 0); require(m == Math.floor(m) && m >= 1 && m <= 720, "倒计时时长为 1–720 分钟");
    }
    private void editSession(JSONObject params) throws Exception {
        String id = params.getString("id");
        int index = -1;
        for (int i = 0; i < sessions().length(); i++) if (id.equals(sessions().getJSONObject(i).optString("id"))) {index = i;break;}
        require(index >= 0, "记录不存在或已删除");
        JSONObject original = sessions().getJSONObject(index);
        JSONObject edited = new JSONObject(original.toString());
        if (params.has("goal")) edited.put("goal", focusGoal(params, false));
        String taskId = params.getString("taskId");
        if (!taskId.equals(original.getString("taskId"))) {
            JSONObject task = findTask(taskId);
            require(task != null, "所选任务已不存在，请重新选择");
            edited.put("taskId", taskId).put("title", task.getString("title")).put("color", task.getString("color"));
        }
        for (String key : new String[]{"startAt", "endAt"}) {
            double value = params.getDouble(key);
            require(params.get(key) instanceof Number && Double.isFinite(value) && value == Math.floor(value) && value >= 0 && value <= 9007199254740991d, "时间格式无效");
        }
        long start = params.getLong("startAt"), end = params.getLong("endAt");
        boolean timeChanged = start != original.getLong("startAt") || end != original.getLong("endAt");
        if (timeChanged) {
            require(end > start, "结束时间必须晚于开始时间");
            require(end <= System.currentTimeMillis(), "结束时间不能晚于当前时间");
            long duration = end - start;
            require(duration > 10000 && duration <= MAX_UP, "专注时长需超过 10 秒，且不超过 24 小时");
            edited.put("startAt", start).put("endAt", end).put("durationMs", duration)
                .put("segments", new JSONArray().put(new JSONObject().put("start", start).put("end", end)));
        }
        Ctdp.recordChanged(state, original, "编辑记录", System.currentTimeMillis());
        sessions().put(index, edited);
        widgetDataRevision++;
    }
    private void addSession(JSONObject params) throws Exception {
        String goal = focusGoal(params, false);
        JSONObject task = findTask(params.getString("taskId"));
        require(task != null, "所选任务已不存在，请重新选择");
        for (String key : new String[]{"startAt", "endAt"}) {
            double value = params.getDouble(key);
            require(params.get(key) instanceof Number && Double.isFinite(value) && value == Math.floor(value) && value >= 0 && value <= 9007199254740991d, "时间格式无效");
        }
        long start = params.getLong("startAt"), end = params.getLong("endAt");
        require(end > start, "结束时间必须晚于开始时间");
        require(end <= System.currentTimeMillis(), "结束时间不能晚于当前时间");
        long duration = end - start;
        require(duration > 10000 && duration <= MAX_UP, "专注时长需超过 10 秒，且不超过 24 小时");
        JSONObject added = new JSONObject().put("id", "s" + UUID.randomUUID()).put("taskId", task.getString("id"))
            .put("title", task.getString("title")).put("goal", goal).put("color", task.getString("color")).put("mode", task.getString("mode"))
            .put("startAt", start).put("endAt", end).put("durationMs", duration)
            .put("segments", new JSONArray().put(new JSONObject().put("start", start).put("end", end)));
        sessions().put(added);
        widgetDataRevision++;
    }
    public synchronized String notificationCommand(String action, String roundId) {
        JSONObject current = active();
        if (current == null || roundId == null || !roundId.equals(current.optString("roundId")))
            return new JSONObjectBuilder().error("此轮专注已结束");
        return command(action, new JSONObject());
    }

    public synchronized String command(String cmd, JSONObject p) {
        if (unreadableState != null && "snapshot".equals(cmd)) loadState();
        if (unreadableState != null && !"restore".equals(cmd))
            return new JSONObjectBuilder().error(READ_ERROR);
        String checkpoint = null;
        long revisionBefore = widgetDataRevision;
        try {
            if ("snapshot".equals(cmd)) return snapshot();
            tick(); JSONObject a = active(); String id = p.optString("id");
            checkpoint = state.toString(); revisionBefore = widgetDataRevision;
            switch (cmd) {
                case "savePlan":
                case "deletePlan": {
                    JSONArray plans = state.optJSONArray("plans");
                    if (plans == null) plans = new JSONArray();
                    int index = -1;
                    for (int i = 0; i < plans.length(); i++) {
                        if (id.equals(plans.getJSONObject(i).getString("id"))) { index = i; break; }
                    }
                    if ("deletePlan".equals(cmd)) {
                        require(index >= 0, "计划已删除");
                        plans.remove(index);
                    } else {
                        require(id.isEmpty() || index >= 0, "计划已删除");
                        if (index < 0) {
                            require(plans.length() < 500, "最多创建 500 个计划");
                            p.put("id", UUID.randomUUID().toString());
                            index = plans.length();
                        }
                        plans.put(index, cleanPlan(p));
                    }
                    state.put("plans", plans);
                    break;
                }
                case "sortTasks": {
                    JSONArray ids = p.getJSONArray("ids");
                    JSONArray sorted = new JSONArray();
                    HashSet<String> seen = new HashSet<>();
                    for (int i = 0; i < ids.length(); i++) {
                        String taskId = ids.getString(i);
                        JSONObject task = findTask(taskId);
                        require(task != null && !task.optBoolean("done") && seen.add(taskId), "待办列表已变更");
                        sorted.put(task);
                    }
                    for (int i = 0; i < tasks().length(); i++) {
                        JSONObject task = tasks().getJSONObject(i);
                        if (task.optBoolean("done")) sorted.put(task);
                    }
                    require(sorted.length() == tasks().length(), "待办列表已变更");
                    state.put("tasks", sorted);
                    break;
                }
                case "select": {
                    ensureIdle(); Ctdp.validateStart(state, id);
                    JSONObject task = findTask(id);
                    require(task != null && !task.optBoolean("done"), "任务不存在");
                    state.put("selectedTaskId", id); break;
                }
                case "saveTask": {
                    taskEditable(id); JSONObject old = findTask(id); validateTask(p);
                    require(old != null || tasks().length() < 500, "任务最多可创建 500 个");
                    JSONObject t = new JSONObject().put("id", old == null ? "t" + UUID.randomUUID() : id).put("title", p.getString("title").trim()).put("color", p.getString("color")).put("icon", p.getString("icon")).put("mode", p.getString("mode")).put("minutes", p.getInt("minutes")).put("done", old != null && old.optBoolean("done"));
                    if (old == null) tasks().put(t); else for (int i = 0; i < tasks().length(); i++) if (id.equals(tasks().getJSONObject(i).getString("id"))) {tasks().put(i, t); break;}
                    if (t.optBoolean("done")) selectFirst(); else state.put("selectedTaskId", t.getString("id"));
                    JSONObject reserved = protocol().optJSONObject("reservation");
                    if (reserved != null) state.put("selectedTaskId", reserved.getString("taskId"));
                    break;
                }
                case "taskMode": { ensureIdle(); JSONObject t = findTask(state.optString("selectedTaskId")); require(t != null, "请先添加任务"); require("up".equals(p.optString("mode")) || "down".equals(p.optString("mode")), "计时模式无效");t.put("mode", p.getString("mode"));break; }
                case "doneTask": case "deleteTask": {
                    taskEditable(id); JSONObject t = findTask(id); require(t != null, "任务不存在");
                    if ("doneTask".equals(cmd)) t.put("done", !t.optBoolean("done")); else for (int i = 0; i < tasks().length(); i++) if (id.equals(tasks().getJSONObject(i).optString("id"))) {tasks().remove(i);break;}
                    if (id.equals(state.optString("selectedTaskId"))) selectFirst(); break;
                }
                case "start": {
                    ensureIdle();
                    JSONObject source = continuationSource(p);
                    String goal = source == null ? focusGoal(p, Ctdp.enabled(state))
                        : source.optString("taskThreadGoal",
                            Ctdp.validatedTaskResult(source.getJSONObject("taskResult")).getString("plannedGoal"));
                    JSONObject t = findTask(source != null ? source.getString("taskId")
                        : id.isEmpty() ? state.optString("selectedTaskId") : id);
                    require(t != null && !t.optBoolean("done"), source == null ? "请先选择或添加一个任务"
                        : "原任务分类已完成或删除，无法续做");
                    Ctdp.validateStart(state, t.getString("id"));
                    state.put("selectedTaskId", t.getString("id"));
                    state.put("active", new JSONObject().put("roundId", UUID.randomUUID().toString()).put("taskId", t.getString("id")).put("title", t.getString("title")).put("goal", goal).put("color", t.getString("color")).put("icon", t.getString("icon")).put("mode", t.getString("mode")).put("targetMs", t.getLong("minutes") * 60000).put("baseMs", 0).put("checkpointMs", 0).put("running", true).put("startedAt", System.currentTimeMillis()).put("startedElapsed", SystemClock.elapsedRealtime()).put("bootCount", bootCount()).put("segments", new JSONArray()));
                    if (source != null) {
                        Ctdp.copyTaskThread(source, active());
                        active().put("taskThreadId", Ctdp.taskThread(source));
                    }
                    Ctdp.start(state, active(), System.currentTimeMillis());
                    break;
                }
                case "resume": {
                    require(a != null, "本次专注已结束，请重新开始");
                    require(protocol().optJSONObject("pending") == null, "请先处理待判定事项");
                    require(id.isEmpty() || id.equals(a.optString("taskId")), "请先结束当前专注");
                    if (!a.optBoolean("running")) a.put("running", true).put("startedAt", System.currentTimeMillis()).put("startedElapsed", SystemClock.elapsedRealtime()).put("bootCount", bootCount());
                    break;
                }
                case "pause": {
                    // A repeated/stale pause is not a new interruption after approval.
                    boolean wasRunning = a != null && a.optBoolean("running");
                    pauseTimer();
                    if (wasRunning && Ctdp.active(a)) Ctdp.interrupt(state, "pause", System.currentTimeMillis());
                    break;
                }
                case "finish": case "discard":
                    if (Ctdp.active(a) && elapsed() < a.getJSONObject("ctdp").getLong("promisedMs")) { pauseTimer(); Ctdp.interrupt(state, "finish", System.currentTimeMillis()); }
                    else if ("finish".equals(cmd) || Ctdp.active(a)) finish();
                    else state.put("active", JSONObject.NULL);
                    break;
                case "ctdpConfigure": Ctdp.configure(state, p, System.currentTimeMillis()); break;
                case "ctdpTestMode": Ctdp.testMode(state, p); break;
                case "ctdpTestSaveRule": Ctdp.testEdit(state,"ruleSave",p,System.currentTimeMillis()); break;
                case "ctdpTestDeleteRule": Ctdp.testEdit(state,"ruleDelete",p,System.currentTimeMillis()); break;
                case "ctdpTestSaveChain": Ctdp.testEdit(state,"chainSave",p,System.currentTimeMillis()); break;
                case "ctdpTestDeleteChain": Ctdp.testEdit(state,"chainDelete",p,System.currentTimeMillis()); break;
                case "ctdpTestSaveEvent": Ctdp.testEdit(state,"eventSave",p,System.currentTimeMillis()); break;
                case "ctdpTestDeleteEvent": Ctdp.testEdit(state,"eventDelete",p,System.currentTimeMillis()); break;
                case "ctdpTestSaveNode": Ctdp.testEdit(state,"nodeSave",p,System.currentTimeMillis()); break;
                case "ctdpTestDeleteNode": Ctdp.testEdit(state,"nodeDelete",p,System.currentTimeMillis()); break;
                case "ctdpRestart": Ctdp.restart(state, p.optString("kind"), System.currentTimeMillis()); break;
                case "ctdpReserve": {
                    JSONObject task = findTask(id.isEmpty() ? state.optString("selectedTaskId") : id);
                    Ctdp.reserve(state, task, System.currentTimeMillis(), SystemClock.elapsedRealtime(), bootCount());
                    state.put("selectedTaskId", task.getString("id")); break;
                }
                case "ctdpCancelReservation": Ctdp.interrupt(state, "reservationCancel", System.currentTimeMillis()); break;
                case "ctdpInterrupt": pauseTimer(); Ctdp.interrupt(state, p.optString("action", "pause"), System.currentTimeMillis()); break;
                case "ctdpConfirm": Ctdp.confirm(state, p, System.currentTimeMillis()); break;
                case "ctdpWithdraw": {
                    Ctdp.withdraw(state, System.currentTimeMillis());
                    a.put("running", true).put("startedAt", System.currentTimeMillis()).put("startedElapsed", SystemClock.elapsedRealtime()).put("bootCount", bootCount());
                    break;
                }
                case "ctdpResolve": if (Ctdp.resolve(state, p, System.currentTimeMillis())) finish(); break;
                case "linkTaskRound": linkTaskRound(p);break;
                case "editSession": editSession(p);break;
                case "addSession": addSession(p);break;
                case "setting": {
                    String key = p.getString("key");require(settings().has(key), "未知设置");
                    if ("goal".equals(key)) {double v = p.optDouble("value");require(v == Math.floor(v) && v >= 5 && v <= 1440, "每日目标为 5–1440 分钟");}
                    else if ("dial".equals(key)) require(DIALS.contains(p.opt("value")), "时钟样式无效");
                    else if ("theme".equals(key)) require(THEMES.contains(p.opt("value")), "主题无效");
                    else require(p.get("value") instanceof Boolean, "设置值无效");
                    settings().put(key, p.get("value")); break;
                }
                case "deleteSession": for (int i = 0; i < sessions().length(); i++) if (id.equals(sessions().getJSONObject(i).optString("id"))) {Ctdp.recordChanged(state, sessions().getJSONObject(i), "删除记录", System.currentTimeMillis());sessions().remove(i);widgetDataRevision++;break;}break;
                case "restore": ensureIdle();Ctdp.settled(state);state = validatedBackup(p.getJSONObject("data"));widgetDataRevision++;break;
                case "reset": ensureIdle();Ctdp.settled(state);state = defaults();widgetDataRevision++;break;
                default: throw new IllegalArgumentException("未知操作");
            }
            if (unreadableState != null && !prefs.edit().putString("recovery", unreadableState).commit())
                throw new IllegalStateException("原始数据备份失败，已取消恢复");
            save();
            unreadableState = null;
            if (a != null && active() == null && Ctdp.active(a)
                    && protocol().optJSONObject("pending") != null) reviewDue = true;
            if ("finish".equals(cmd) || "editSession".equals(cmd) || "addSession".equals(cmd) || "deleteSession".equals(cmd) || "restore".equals(cmd) || "reset".equals(cmd)
                || ("setting".equals(cmd) && "theme".equals(p.optString("key")))) HeatmapWidget.requestUpdate(ctx);
            return snapshot();
        } catch (Exception ex) {
            if (checkpoint != null) { state = object(checkpoint); widgetDataRevision = revisionBefore; }
            return new JSONObjectBuilder().error(ex.getMessage());
        }
    }
    private static JSONObject cleanPlan(JSONObject input) throws Exception {
        String id = input.getString("id"), title = input.getString("title").trim();
        String kind = input.getString("kind");
        require(!id.isEmpty() && id.length() <= 100 && !title.isEmpty() && title.length() <= 60, "计划名称或编号无效");
        JSONObject result = new JSONObject().put("id", id).put("title", title).put("kind", kind);
        if ("exam".equals(kind)) {
            String date = input.getString("date");
            java.text.SimpleDateFormat format = new java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.ROOT);
            format.setLenient(false);
            format.setTimeZone(java.util.TimeZone.getTimeZone("GMT+08:00"));
            require(date.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}") && format.format(format.parse(date)).equals(date), "考试日期无效");
            return result.put("date", date);
        }
        require(Arrays.asList("day","week","month","project").contains(kind), "计划类型无效");
        JSONArray tasks = input.getJSONArray("taskIds");
        require(tasks.length() > 0 && tasks.length() <= 500, "请选择关联待办");
        HashSet<String> unique = new HashSet<>();
        for (int i = 0; i < tasks.length(); i++) {
            String task = tasks.getString(i);
            require(!task.isEmpty() && task.length() <= 100 && unique.add(task), "关联待办无效");
        }
        if (!"project".equals(kind)) {
            int minutes = input.getInt("minutes");
            int days = "day".equals(kind) ? 1 : "week".equals(kind) ? 7 : 31;
            require(minutes >= 1 && minutes <= days * 1440 && minutes == input.getDouble("minutes"), "目标时长无效");
            result.put("minutes", minutes);
        }
        return result.put("taskIds", tasks);
    }

    public static JSONObject validatedBackup(JSONObject raw) throws Exception {
        require(raw.optInt("schemaVersion") == 1, "这不是有效的拾光备份文件");
        JSONArray tasks = raw.getJSONArray("tasks"), records = raw.getJSONArray("sessions");require(tasks.length() <= 500 && records.length() <= 100000, "备份条目过多");
        HashSet<String> ids = new HashSet<>();JSONArray cleanTasks = new JSONArray();
        String selected = "";
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject t = tasks.getJSONObject(i);String id = t.getString("id");require(!id.isEmpty() && id.length() <= 100 && ids.add(id), "备份任务编号无效");
            if (!validIcon(t.optString("icon"))) t.put("icon", "book");validateTask(t);
            JSONObject clean = new JSONObject().put("id", id).put("title", t.getString("title").trim()).put("color", t.getString("color")).put("icon", t.getString("icon")).put("mode", t.getString("mode")).put("minutes", t.getInt("minutes")).put("done", t.optBoolean("done"));cleanTasks.put(clean);
            if (selected.isEmpty() && !clean.optBoolean("done")) selected = id;
        }
        ids.clear();JSONArray cleanRecords = new JSONArray();
        for (int i = 0; i < records.length(); i++) {
            JSONObject r = records.getJSONObject(i);String id = r.getString("id"), title = r.getString("title");
            require(!id.isEmpty() && ids.add(id) && title.length() <= 40 && validColor(r.getString("color")) && ("down".equals(r.getString("mode")) || "up".equals(r.getString("mode"))), "备份专注记录无效");
            long start = r.getLong("startAt"), end = r.getLong("endAt"), duration = r.getLong("durationMs");
            require(start >= 0 && end >= start && end <= System.currentTimeMillis() + 86400000L && duration >= 1000 && duration <= 31536000000L, "备份时间数据无效");
            JSONArray segments = r.getJSONArray("segments"), cleanSegments = new JSONArray();require(segments.length() > 0 && segments.length() <= 10000, "备份时间区间无效");long sum = 0, previous = start;
            for (int j = 0; j < segments.length(); j++) {JSONObject p = segments.getJSONObject(j);long from = p.getLong("start"), to = p.getLong("end");require(from >= previous && to >= from && to <= end, "备份时间区间无效");sum += to - from;previous = to;cleanSegments.put(new JSONObject().put("start", from).put("end", to));}
            require(Math.abs(sum - duration) <= 2, "备份时长与记录不一致");
            JSONObject clean = new JSONObject().put("id", id).put("taskId", r.getString("taskId")).put("title", title).put("goal", focusGoal(r, false)).put("color", r.getString("color")).put("mode", r.getString("mode")).put("startAt", start).put("endAt", end).put("durationMs", duration).put("segments", cleanSegments);
            if(r.has("taskResult"))clean.put("taskResult",Ctdp.validatedTaskResult(r.getJSONObject("taskResult")));
            Ctdp.copyTaskThread(r, clean);
            if (r.has("ctdp")) {
                JSONObject meta = r.getJSONObject("ctdp"); String outcome = meta.optString("outcome");
                require("success".equals(outcome) || "broken".equals(outcome) || "exception".equals(outcome), "请先处理待确认的协议记录");
                require(meta.optString("chainId").length() <= 100 && !meta.optString("chainId").isEmpty() && meta.optLong("promisedMs") >= 60000 && meta.optLong("promisedMs") <= 43200000, "协议记录无效");
                clean.put("ctdp", new JSONObject().put("chainId", meta.getString("chainId")).put("promisedMs", meta.getLong("promisedMs")).put("outcome", outcome).put("node", meta.optInt("node")).put("interruptions", meta.optInt("interruptions")));
            }
            cleanRecords.put(clean);
        }
        JSONObject cfg = raw.getJSONObject("settings");double goal = cfg.optDouble("goal");require(goal == Math.floor(goal) && goal >= 5 && goal <= 1440 && THEMES.contains(cfg.opt("theme")), "备份设置无效");
        JSONObject cleanSettings = new JSONObject().put("goal", (int) goal).put("theme", cfg.getString("theme")).put("sound", cfg.optBoolean("sound", true)).put("hapticsEnabled", feedbackEnabled(cfg)).put("keepAwake", cfg.optBoolean("keepAwake"));
        require(!cfg.has("promptFocusGoal") || cfg.opt("promptFocusGoal") instanceof Boolean, "备份目标开关无效");
        cleanSettings.put("dial", DIALS.contains(cfg.opt("dial")) ? cfg.getString("dial") : "rain");
        cleanSettings.put("oled", cfg.optBoolean("oled", false));
        cleanSettings.put("promptFocusGoal", cfg.optBoolean("promptFocusGoal"));
        require(!raw.has("ctdp") || raw.optJSONObject("ctdp") != null, "CTDP 备份格式无效");
        JSONObject protocol = Ctdp.validated(raw.optJSONObject("ctdp"), System.currentTimeMillis());
        Ctdp.validateRecords(cleanRecords, protocol);
        JSONArray plans = raw.has("plans") ? raw.getJSONArray("plans") : new JSONArray();
        require(plans.length() <= 500, "计划条目过多");
        ids.clear();
        for (int i = 0; i < plans.length(); i++) {
            JSONObject plan = cleanPlan(plans.getJSONObject(i));
            require(ids.add(plan.getString("id")), "计划编号重复");
            plans.put(i, plan);
        }
        return new JSONObject().put("schemaVersion", 1).put("tasks", cleanTasks).put("sessions", cleanRecords).put("settings", cleanSettings).put("active", JSONObject.NULL).put("selectedTaskId", selected)
            .put("plans", plans).put("ctdp", protocol);
    }
    public synchronized String csv() throws Exception {
        java.text.SimpleDateFormat date = new java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", java.util.Locale.CHINA);
        date.setTimeZone(java.util.TimeZone.getTimeZone("GMT+08:00"));
        StringBuilder out = new StringBuilder("\uFEFF任务目标,任务分类,模式,开始时间,结束时间,专注秒数,专注分钟数\r\n");
        for (int i = 0; i < sessions().length(); i++) {
            JSONObject r = sessions().getJSONObject(i);
            String[] fields = {r.optString("goal", ""),r.getString("title"),"down".equals(r.getString("mode")) ? "倒计时" : "正计时",date.format(new java.util.Date(r.getLong("startAt"))),date.format(new java.util.Date(r.getLong("endAt"))),String.valueOf(r.getLong("durationMs") / 1000),String.format(java.util.Locale.US,"%.2f",r.getLong("durationMs") / 60000.0)};
            for (int j = 0; j < fields.length; j++) {
                if (j > 0) out.append(',');
                String value = fields[j];
                if (value.matches("(?s)^[=+\\-@\\t\\r\\n].*")) value = "'" + value;
                out.append('"').append(value.replace("\"", "\"\"")).append('"');
            }
            out.append("\r\n");
        }
        return out.toString();
    }
    private static final class JSONObjectBuilder { String error(String message) {try {return new JSONObject().put("error", message == null ? "数据读取失败" : message).toString();}catch(Exception e){return "{\"error\":\"操作失败\"}";}} }
    private static boolean feedbackEnabled(JSONObject settings) {
        return settings.optBoolean("hapticsEnabled", settings.optBoolean("haptics", true));
    }
}
