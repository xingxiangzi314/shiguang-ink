package com.shiguang.focus;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Executor;
import java.util.function.LongConsumer;

/** Coalesce queued refreshes; an obsolete frame must not replace the latest theme. */
final class WidgetUpdateQueue {
    private final Executor executor;
    private final LongConsumer update;
    private final List<Runnable> completions = new ArrayList<>();
    private long revision;
    private boolean scheduled;

    WidgetUpdateQueue(Executor executor, LongConsumer update) {
        this.executor = executor;
        this.update = update;
    }
    synchronized void request(Runnable completion) {
        revision++;
        if (completion != null) completions.add(completion);
        if (!scheduled) {
            scheduled = true;
            executor.execute(this::drain);
        }
    }
    synchronized boolean isCurrent(long token) {return token == revision;}

    private void drain() {
        final long token;
        final List<Runnable> finished;
        synchronized (this) {
            token = revision;
            finished = new ArrayList<>(completions);
            completions.clear();
        }
        try {update.accept(token);}
        finally {
            for (Runnable completion : finished) {
                try {completion.run();} catch (RuntimeException ignored) {}
            }
            synchronized (this) {
                if (token == revision) scheduled = false;
                else executor.execute(this::drain);
            }
        }
    }
}
