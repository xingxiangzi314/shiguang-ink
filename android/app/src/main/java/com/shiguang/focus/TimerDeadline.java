package com.shiguang.focus;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.SystemClock;
import android.util.Log;

/** A single inexact, process-independent fallback. Never starts a background service. */
public final class TimerDeadline extends BroadcastReceiver {
    // Protected by the process-wide repository lock.
    private static long scheduled = -1;

    static void sync(Context context, Repository repo) {
        synchronized (repo) {
            long deadline = repo.deadlineElapsed();
            if (scheduled == deadline) return;
            try {
                AlarmManager alarms = context.getSystemService(AlarmManager.class);
                PendingIntent token = PendingIntent.getBroadcast(context, 0,
                    new Intent(context, TimerDeadline.class), PendingIntent.FLAG_IMMUTABLE);
                if (deadline == 0) alarms.cancel(token);
                else {
                    // Retry a failed durable write later instead of spinning on a past deadline.
                    long now = SystemClock.elapsedRealtime();
                    alarms.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        deadline > now ? deadline : now + 30000L, token);
                }
                scheduled = deadline;
            } catch (RuntimeException ex) {
                scheduled = -1;
                Log.w("Focus", "Backup timer unavailable", ex);
            }
        }
    }

    @Override public void onReceive(Context context, Intent intent) {
        PendingResult result = goAsync();
        Context app = context.getApplicationContext();
        new Thread(() -> {
            try {
                Repository repo = Repository.get(app);
                synchronized (repo) {
                    scheduled = -1;
                    // A delayed alarm can belong to a paused or replaced round.
                    // tick() checks the current timer, never the old intent.
                    FocusService.reconcile(app, repo);
                    sync(app, repo);
                }
            } finally {
                result.finish();
            }
        }, "focus-deadline").start();
    }
}
