package com.shiguang.focus;

import android.app.*;
import android.content.*;
import android.os.*;
import org.json.JSONObject;

public class FocusService extends Service {
    private static final int RUNNING = 101, COMPLETE = 102;
    private static final String TIMER = "focus_timer", DONE = "focus_complete";
    private final Handler handler = new Handler(Looper.getMainLooper());
    private Repository repo;
    private PowerManager.WakeLock wakeLock;
    private boolean foreground;
    private final Runnable ticker = new Runnable() {
        @Override public void run() { if (update(false)) handler.postDelayed(this, 1000); }
    };
    @Override public void onCreate() {
        super.onCreate();repo = Repository.get(this);
        channels(this);
        PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "shiguang:countdown");wakeLock.setReferenceCounted(false);
    }
    private static void channels(Context context) {
        NotificationManager nm = context.getSystemService(NotificationManager.class);
        NotificationChannel low = new NotificationChannel(TIMER, "专注计时", NotificationManager.IMPORTANCE_LOW);
        low.setDescription("后台计时与暂停、继续、结束控制");low.setSound(null,null);low.setShowBadge(false);nm.createNotificationChannel(low);
        NotificationChannel done = new NotificationChannel(DONE, "专注完成", NotificationManager.IMPORTANCE_DEFAULT);
        done.setDescription("倒计时结束提醒");done.enableVibration(true);nm.createNotificationChannel(done);
    }
    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        // Even a stale notification action must immediately satisfy startForegroundService.
        if (!foreground) { startForeground(RUNNING, notification());foreground = true; }
        if (intent != null && intent.getAction() != null) {
            String action = intent.getAction();
            if ("pause".equals(action) || "resume".equals(action) || "start".equals(action) || "finish".equals(action)) {
                boolean hadActive = repo.active() != null;
                // Old notifications used "start" for Continue. Neither action may create a new round.
                String result = repo.notificationCommand("start".equals(action) ? "resume" : action,
                    intent.getData() == null ? null : intent.getData().getLastPathSegment());
                try {
                    if (hadActive && !new JSONObject(result).has("error")) {
                        if (repo.settings().optBoolean("hapticsEnabled", true)) Haptics.perform(this, "pause".equals(action) ? "selection" : "light");
                    }
                } catch (org.json.JSONException ignored) {}
            }
        }
        handler.removeCallbacks(ticker);
        if (update(true)) handler.postDelayed(ticker,1000);
        return repo.hasServiceWork() ? START_STICKY : START_NOT_STICKY;
    }
    private boolean update(boolean force) {
        synchronized (repo) {
            reconcile(this, repo);
            if (force) TimerDeadline.sync(this, repo);
            JSONObject a = repo.active();
            if (a == null && !repo.reservationWaiting()) {
                releaseWakeLock();
                if (foreground) stopForeground(STOP_FOREGROUND_REMOVE);
                foreground = false;
                stopSelf();return false;
            }
            boolean reservation = repo.reservationWaiting();
            boolean countdown = reservation || (a != null && a.optBoolean("running") && "down".equals(a.optString("mode")));
            long remaining = reservation ? repo.reservationRemaining() : a == null ? 0 : a.optLong("targetMs") - repo.elapsed();
            if (countdown && !wakeLock.isHeld()) wakeLock.acquire(Math.max(60000,remaining + 60000));
            if (!countdown) releaseWakeLock();
            // SystemUI advances the chronometer. Repost only when timer state changes;
            // a second, periodically refreshed text clock can lag on Xiaomi devices.
            if (force) getSystemService(NotificationManager.class).notify(RUNNING,notification());
            return true;
        }
    }
    private PendingIntent openApp() { return openApp(this); }
    private static PendingIntent openApp(Context context) {return PendingIntent.getActivity(context,0,new Intent(context,FocusActivity.class).setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP),PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);}
    private PendingIntent action(String action, int id, String roundId) {
        Intent intent = new Intent(this, FocusService.class).setAction(action)
            .setData(android.net.Uri.parse("shiguang://timer/" + roundId));
        return PendingIntent.getService(this, id, intent, PendingIntent.FLAG_IMMUTABLE);
    }
    private Notification notification() {
        synchronized (repo) {
            JSONObject a = repo.active();boolean running = a != null && a.optBoolean("running");boolean down = a != null && "down".equals(a.optString("mode"));
            if (a == null && repo.reservationWaiting()) {
                JSONObject r = repo.protocol().optJSONObject("reservation");
                return new Notification.Builder(this,TIMER).setSmallIcon(R.drawable.ic_stat).setColor(0xff087dff)
                    .setContentTitle("预约启动 · " + r.optString("title")).setContentText("在窗口内填写目标并开始，可提前启动")
                    .setContentIntent(openApp()).setOngoing(true).setOnlyAlertOnce(true).setShowWhen(true).setUsesChronometer(true)
                    .setChronometerCountDown(true).setWhen(System.currentTimeMillis()+repo.reservationRemaining()).setVisibility(Notification.VISIBILITY_PRIVATE)
                    .addAction(new Notification.Action.Builder(R.drawable.ic_stat,"打开并开始",openApp()).build()).build();
            }
            boolean pending = repo.protocol().optJSONObject("pending") != null;
            long elapsed = repo.elapsed();
            long ms = a == null ? 0 : down ? Math.max(0,a.optLong("targetMs") - elapsed) : elapsed;
            NotificationContent content = NotificationContent.from(a != null,running,down,ms,System.currentTimeMillis());
            Notification.Builder b = new Notification.Builder(this,TIMER).setSmallIcon(R.drawable.ic_stat).setColor(0xff087dff).setContentTitle(a == null ? "拾光 · 准备就绪" : a.optString("title") + (pending ? " · 待判定" : running ? " · 专注中" : " · 已暂停")).setContentText(pending ? "计时已暂停，点击处理本轮约定" : content.text).setContentIntent(openApp()).setOnlyAlertOnce(true).setOngoing(true).setShowWhen(content.live).setUsesChronometer(content.live).setChronometerCountDown(down).setCategory(Notification.CATEGORY_STOPWATCH).setVisibility(Notification.VISIBILITY_PRIVATE);
            if (content.live) b.setWhen(content.when);
            if (pending) b.addAction(new Notification.Action.Builder(R.drawable.ic_stat,"处理约定",openApp()).build());
            else if (a != null) {
                String roundId = a.optString("roundId");
                b.addAction(new Notification.Action.Builder(R.drawable.ic_stat,running ? "暂停" : "继续",action(running ? "pause" : "resume",1,roundId)).build());
                b.addAction(new Notification.Action.Builder(R.drawable.ic_stat,"结束并保存",action("finish",2,roundId)).build());
            }
            return b.build();
        }
    }
    // Both the foreground tick and the backup alarm settle through the same durable transaction.
    static void reconcile(Context context, Repository repo) {
        synchronized (repo) {
            repo.tick();
            boolean completed = repo.consumeCompletion();
            boolean review = repo.consumeReview();
            if ((!completed && !review) || repo.hasServiceWork()) return;
            channels(context);
            if (review) protocolNotification(context, repo);
            else completedNotification(context, repo);
        }
    }
    private static void completedNotification(Context context, Repository repo) {
        if (!repo.settings().optBoolean("sound",true)) return;
        try {context.getSystemService(NotificationManager.class).notify(COMPLETE,new Notification.Builder(context,DONE).setSmallIcon(R.drawable.ic_stat).setColor(0xff087dff).setContentTitle("专注完成，做得很好").setContentText("本次专注已自动保存。站起来走走，给自己一个小休息吧。").setContentIntent(openApp(context)).setAutoCancel(true).setCategory(Notification.CATEGORY_REMINDER).build());}catch(SecurityException ignored){}
    }
    private static void protocolNotification(Context context, Repository repo) {
        JSONObject p = repo.protocol().optJSONObject("pending");
        if (p == null) return;
        boolean completion = "completion".equals(p.optString("type"));
        try {
            context.getSystemService(NotificationManager.class).notify(103,new Notification.Builder(context,repo.settings().optBoolean("sound",true) ? DONE : TIMER)
                .setSmallIcon(R.drawable.ic_stat).setColor(0xff087dff).setContentTitle(completion ? "本轮时长已保存，等待确认" : "预约未启动，等待判定")
                .setContentText(completion ? "确认遵守本轮约定后，专注链再增加节点。" : "打开拾光，处理本次预约的例外或断链。")
                .setContentIntent(openApp(context)).setVisibility(Notification.VISIBILITY_PRIVATE).setOnlyAlertOnce(true).setAutoCancel(true).build());
        } catch (SecurityException ignored) {}
    }
    private void releaseWakeLock() {if (wakeLock != null && wakeLock.isHeld()) wakeLock.release();}
    @Override public void onDestroy() {handler.removeCallbacks(ticker);releaseWakeLock();super.onDestroy();}
    @Override public IBinder onBind(Intent intent) {return null;}
}
