package com.shiguang.focus;

import android.app.Application;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.res.Configuration;
import android.os.Build;

/** Observe configuration changes even while no Flutter activity is visible. */
public final class FocusApplication extends Application {
    private int lastNightMode;
    private final BroadcastReceiver configurationReceiver = new BroadcastReceiver() {
        @Override public void onReceive(Context context, Intent intent) {
            changed(getResources().getConfiguration());
        }
    };

    @Override public void onCreate() {
        super.onCreate();
        lastNightMode = getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
        IntentFilter filter = new IntentFilter(Intent.ACTION_CONFIGURATION_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(configurationReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        else registerReceiver(configurationReceiver, filter);
    }

    @Override public void onConfigurationChanged(Configuration configuration) {
        super.onConfigurationChanged(configuration);
        changed(configuration);
    }

    private void changed(Configuration configuration) {
        int nightMode = configuration.uiMode & Configuration.UI_MODE_NIGHT_MASK;
        if (nightMode != lastNightMode) {
            lastNightMode = nightMode;
            HeatmapWidget.requestUpdate(this);
        }
    }
}
