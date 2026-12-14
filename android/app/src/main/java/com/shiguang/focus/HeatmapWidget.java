package com.shiguang.focus;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.res.Configuration;
import android.net.Uri;
import android.os.Bundle;
import android.os.Build;
import android.util.Log;
import android.util.TypedValue;
import android.view.View;
import android.widget.RemoteViews;
import org.json.JSONObject;
import java.time.LocalDate;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** A native RemoteViews widget: works without a Flutter engine or running timer. */
public final class HeatmapWidget extends AppWidgetProvider {
    private static final String REFRESH = "com.shiguang.focus.ink.HEATMAP_REFRESH";
    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final WidgetUpdateQueue updates = new WidgetUpdateQueue(worker, token -> refresh(token));
    private static volatile Context application;
    private static HeatmapModel.Month cachedMonth;
    private static long cachedDataRevision = -1;
    private static final int INK_LIGHT = 0xff080808, INK_DARK = 0xfffafafa;
    private static final int MUTED_LIGHT = 0xff686868, MUTED_DARK = 0xffacacac;
    private static final int[] ALPHA = {0, 51, 97, 148, 199, 255};

    static void requestUpdate(Context context) {
        try {
            schedule(context, null);
        } catch (RuntimeException ex) {Log.w("HeatmapWidget", "Widget refresh unavailable", ex);}
    }
    @Override public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (REFRESH.equals(action) || Intent.ACTION_DATE_CHANGED.equals(action) || Intent.ACTION_TIME_CHANGED.equals(action)
            || Intent.ACTION_TIMEZONE_CHANGED.equals(action) || Intent.ACTION_CONFIGURATION_CHANGED.equals(action)
            || Intent.ACTION_LOCALE_CHANGED.equals(action) || Intent.ACTION_MY_PACKAGE_REPLACED.equals(action)
            || Intent.ACTION_BOOT_COMPLETED.equals(action)) enqueue(context);
        else super.onReceive(context, intent);
    }
    @Override public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {enqueue(context);}
    @Override public void onAppWidgetOptionsChanged(Context context, AppWidgetManager manager, int id, Bundle options) {enqueue(context);}
    private void enqueue(Context context) {
        final PendingResult result = goAsync();
        try {schedule(context, result::finish);}
        catch (RuntimeException ex) {result.finish();Log.w("HeatmapWidget", "Widget refresh unavailable", ex);}
    }
    private static void schedule(Context context, Runnable finished) {
        application = context.getApplicationContext();
        updates.request(finished);
    }
    private static void refresh(long token) {
        final Context app = application;
            try {
                if (!updates.isCurrent(token)) return;
                AppWidgetManager manager = AppWidgetManager.getInstance(app);
                int[] ids = manager.getAppWidgetIds(new ComponentName(app, HeatmapWidget.class));
                if (ids.length == 0) return;
                LocalDate today = HeatmapModel.today();
                Repository repository = Repository.get(app);
                long dataRevision;
                String theme, snapshot = null;
                synchronized (repository) {
                    dataRevision = repository.widgetDataRevision();
                    theme = repository.widgetTheme();
                    if (cachedMonth == null || !cachedMonth.today.equals(today) || cachedDataRevision != dataRevision)
                        snapshot = repository.widgetSnapshot();
                }
                if (snapshot != null) {
                    cachedMonth = HeatmapModel.month(new JSONObject(snapshot).getJSONArray("sessions"), today);
                    cachedDataRevision = dataRevision;
                }
                HeatmapModel.Month month = cachedMonth;
                boolean systemDark = (app.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
                boolean dark = HeatmapModel.dark(theme, systemDark);
                for (int id : ids) {
                    if (!updates.isCurrent(token)) return;
                    Bundle options = manager.getAppWidgetOptions(id);
                    int pw = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,220), ph = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,164);
                    int lw = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,pw), lh = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,110);
                    boolean system = HeatmapModel.followsSystem(theme);
                    RemoteViews portrait = render(app,month,dark,pw,ph,system);
                    RemoteViews views = pw == lw && ph == lh ? portrait : new RemoteViews(render(app,month,dark,lw,lh,system),portrait);
                    if (updates.isCurrent(token)) manager.updateAppWidget(id,views);
                }
            } catch (Exception ex) {Log.w("HeatmapWidget", "Keeping last widget view after refresh failure", ex);}
    }
    static int rootLayout(boolean dark) {return dark ? R.layout.widget_heatmap_reference_dark : R.layout.widget_heatmap_reference_light;}
    static int cellLayout(boolean dark) {return dark ? R.layout.widget_heatmap_cell_reference_dark : R.layout.widget_heatmap_cell_reference_light;}
    private static PendingIntent openDay(Context context, LocalDate date) {
        Intent intent = new Intent(context, FocusActivity.class)
            .setData(Uri.parse("shiguang://heatmap/" + date))
            .setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }
    static int color(int level, boolean dark) {
        if (level == 0) return dark ? 0xff343434 : 0xfff1f1f1;
        int foreground = dark ? INK_DARK : INK_LIGHT, background = dark ? 0xff202020 : 0xffffffff;
        int alpha = ALPHA[level], value = 0xff000000;
        for (int shift : new int[]{0,8,16}) value |= ((((foreground >> shift) & 255) * alpha + ((background >> shift) & 255) * (255-alpha) + 127) / 255) << shift;
        return value;
    }
    private static int px(Context context, float dp) {return Math.round(dp*context.getResources().getDisplayMetrics().density);}
    private static void textSize(RemoteViews view, int id, float dp) {view.setTextViewTextSize(id,TypedValue.COMPLEX_UNIT_DIP,dp);}
    private static void textColor(RemoteViews view, int id, boolean system, boolean dark, int lightColor, int darkColor) {
        if (!system) view.setTextColor(id,dark ? darkColor : lightColor);
        // The host resolves both values when it applies cached RemoteViews, even
        // if this app process is gone. Older hosts use the XML night resources.
        else if (Build.VERSION.SDK_INT >= 31) view.setColorInt(id,"setTextColor",lightColor,darkColor);
    }
    static RemoteViews render(Context context, HeatmapModel.Month month, boolean dark, int width, int height) {
        return render(context,month,dark,width,height,false);
    }
    static RemoteViews render(Context context, HeatmapModel.Month month, boolean dark, int width, int height, boolean system) {
        HeatmapReferenceLayout layout = new HeatmapReferenceLayout(width,height,month.weeks);
        // Separate root IDs force a fresh host hierarchy on theme changes. Reapplying
        // a shared hierarchy can retain the opposite theme's dynamically added cells.
        RemoteViews views = new RemoteViews(context.getPackageName(),system ? R.layout.widget_heatmap_reference_system : rootLayout(dark));
        int background = system ? R.drawable.widget_reference_system : dark ? R.drawable.widget_reference_dark : R.drawable.widget_reference_light;
        views.setInt(R.id.widget_root,"setBackgroundResource",background);
        views.setViewPadding(R.id.widget_root,px(context,layout.padX),px(context,layout.padTop),px(context,layout.padX),px(context,layout.padBottom));
        textColor(views,R.id.widget_title,system,dark,INK_LIGHT,INK_DARK);
        views.setTextViewText(R.id.widget_title,month.title());
        textSize(views,R.id.widget_title,layout.title);
        views.setTextViewText(R.id.widget_hours,Long.toString(month.total/3600000));
        views.setTextViewText(R.id.widget_minutes,Long.toString(month.total/60000%60));
        for (int value : new int[]{R.id.widget_hours,R.id.widget_minutes}) {textColor(views,value,system,dark,INK_LIGHT,INK_DARK);textSize(views,value,layout.number);}
        for (int unit : new int[]{R.id.widget_hours_unit,R.id.widget_minutes_unit}) {textColor(views,unit,system,dark,MUTED_LIGHT,MUTED_DARK);textSize(views,unit,layout.unit);}
        views.setViewPadding(R.id.widget_stats,px(context,layout.gapX),0,px(context,layout.gapX),0);
        views.setContentDescription(R.id.widget_stats,String.format(Locale.CHINA,"%s %d 小时 %d 分钟",month.title(),month.total/3600000,month.total/60000%60));
        views.setOnClickPendingIntent(R.id.widget_root,openDay(context,month.today));
        views.removeAllViews(R.id.widget_weekdays);
        String[] labels = {"一","二","三","四","五","六","日"};
        for (String label : labels) {
            RemoteViews day = new RemoteViews(context.getPackageName(),system ? R.layout.widget_heatmap_weekday_system : R.layout.widget_heatmap_weekday);
            day.setTextViewText(R.id.widget_weekday_label,label);textColor(day,R.id.widget_weekday_label,system,dark,MUTED_LIGHT,MUTED_DARK);
            textSize(day,R.id.widget_weekday_label,layout.weekday);views.addView(R.id.widget_weekdays,day);
        }
        views.removeAllViews(R.id.widget_weeks);
        for (int week = 0; week < month.weeks; week++) {
            RemoteViews weekRow = new RemoteViews(context.getPackageName(),R.layout.widget_heatmap_week);
            for (int row = 0; row < 7; row++) {
                LocalDate date = month.date(week,row);
                boolean future = date.isAfter(month.today), today = date.equals(month.today);
                long duration = month.duration(date);
                int level = future ? 0 : HeatmapModel.level(duration);
                int systemCell = future ? R.layout.widget_heatmap_cell_system_future : level >= 3 ? R.layout.widget_heatmap_cell_system_high : R.layout.widget_heatmap_cell_system;
                RemoteViews cell = new RemoteViews(context.getPackageName(),system ? systemCell : cellLayout(dark));
                cell.setViewPadding(R.id.widget_cell,px(context,layout.gapX),px(context,layout.gapY),px(context,layout.gapX),px(context,layout.gapY));
                if (!month.contains(date)) cell.setViewVisibility(R.id.widget_cell,View.INVISIBLE);
                else {
                    cell.setInt(R.id.widget_cell_surface,"setBackgroundResource",system ? HeatmapTiles.systemBackground(level,today,layout.compact) : HeatmapTiles.background(level,dark,today,layout.compact));
                    cell.setTextViewText(R.id.widget_cell_day,Integer.toString(date.getDayOfMonth()));
                    textColor(cell,R.id.widget_cell_day,system,dark,
                        future ? MUTED_LIGHT : level >= 3 ? 0xffffffff : INK_LIGHT,
                        future ? MUTED_DARK : level >= 3 ? INK_LIGHT : INK_DARK);
                    textSize(cell,R.id.widget_cell_day,layout.day);
                    cell.setContentDescription(R.id.widget_cell,String.format(Locale.CHINA,"%d月%d日，%s",date.getMonthValue(),date.getDayOfMonth(),future ? "尚未到来" : "专注 " + duration/3600000 + " 小时 " + duration/60000%60 + " 分钟"));
                    if (!future) cell.setOnClickPendingIntent(R.id.widget_cell,openDay(context,date));
                }
                weekRow.addView(R.id.widget_week_cells,cell);
            }
            views.addView(R.id.widget_weeks,weekRow);
        }
        return views;
    }
}
