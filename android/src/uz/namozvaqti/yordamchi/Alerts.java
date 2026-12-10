package uz.namozvaqti.yordamchi;

import android.app.*;
import android.content.*;
import android.media.AudioAttributes;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import org.json.*;
import java.util.*;

public final class Alerts extends BroadcastReceiver {
    static final String[] MODULES = {"namoz","qori","nasihat","hisob","eslatmalar"};
    private static final String FIRE = "uz.namozvaqti.yordamchi.FIRE";
    private static final String STOP = "uz.namozvaqti.yordamchi.STOP";
    static boolean known(String module) { return Arrays.asList(MODULES).contains(module); }
    static Uri route(String module, String id) {
        Uri.Builder b = new Uri.Builder().scheme("qori-namoz").authority(module);
        if (id != null && !id.isEmpty()) b.appendPath(id);
        return b.build();
    }
    static PendingIntent open(Context c, String module, String id) {
        Intent i = new Intent(c, MainActivity.class).setAction(Intent.ACTION_VIEW).setData(route(module, id))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        return PendingIntent.getActivity(c, 0, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }
    private static PendingIntent alarm(Context c, String action, String module, String id) {
        return PendingIntent.getBroadcast(c, 0, new Intent(c, Alerts.class).setAction(action).setData(route(module, id)),
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }
    private static Map<String,JSONObject> events(String raw) {
        Map<String,JSONObject> result = new LinkedHashMap<>();
        try {
            JSONArray list = new JSONArray(raw);
            for (int i = 0; i < Math.min(list.length(), 200); i++) {
                JSONObject item = list.optJSONObject(i);
                if (item != null && !item.optString("id").isEmpty()) result.put(item.optString("id"), item);
            }
        } catch (JSONException ignored) { }
        return result;
    }
    static synchronized void replace(Context c, String module, String raw) {
        SharedPreferences p = c.getSharedPreferences("plans", 0);
        Map<String,JSONObject> previous = events(p.getString(module, "[]"));
        Map<String,JSONObject> next = events(raw);
        boolean exact = Build.VERSION.SDK_INT < 31 || c.getSystemService(AlarmManager.class).canScheduleExactAlarms();
        boolean permissionChanged = exact != p.getBoolean(module + "-exact", false);
        if (!p.edit().putString(module, raw).putBoolean(module + "-exact",exact).commit()) return;
        AlarmManager manager = c.getSystemService(AlarmManager.class);
        for (String id : previous.keySet()) {
            if (!next.containsKey(id)) {
                manager.cancel(alarm(c, FIRE, module, id));
                if ("hisob".equals(module)) c.getSystemService(NotificationManager.class).cancel(route(module,id).toString(),1);
            }
        }
        for (JSONObject event : next.values()) {
            JSONObject old = previous.get(event.optString("id"));
            if (permissionChanged || old == null || old.optLong("at") != event.optLong("at")
                    || !old.optString("kind").equals(event.optString("kind"))) schedule(c, module, event);
        }
    }
    private static void schedule(Context c, String module, JSONObject event) {
        long at = event.optLong("at");
        long now = System.currentTimeMillis();
        if (at <= now) {
            long repeat = event.optLong("repeatMs");
            if (!"qori".equals(module) || repeat != 86400000L || at <= 0) return;
            at += ((now-at)/repeat + 1) * repeat;
        }
        AlarmManager mgr = c.getSystemService(AlarmManager.class);
        PendingIntent pi = alarm(c, FIRE, module, event.optString("id"));
        if (Build.VERSION.SDK_INT < 31 || mgr.canScheduleExactAlarms()) {
            try {
                if ("alarm".equals(event.optString("kind"))) {
                    mgr.setAlarmClock(new AlarmManager.AlarmClockInfo(at, open(c, module, event.optString("id"))), pi);
                } else mgr.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
                return;
            } catch (SecurityException ignored) { /* Permission can change while scheduling. */ }
        }
        mgr.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
    }
    @Override public void onReceive(Context c, Intent i) {
        if (FIRE.equals(i.getAction()) || STOP.equals(i.getAction())) {
            Uri uri = i.getData();
            if (uri == null || !known(uri.getHost())) return;
            NotificationManager mgr = c.getSystemService(NotificationManager.class);
            if (STOP.equals(i.getAction())) { mgr.cancel(uri.toString(), 1); return; }
            JSONObject event = events(c.getSharedPreferences("plans",0).getString(uri.getHost(), "[]")).get(uri.getLastPathSegment());
            if (event != null && System.currentTimeMillis() >= event.optLong("at") - 1000) {
                display(c, uri, event);
                if ("qori".equals(uri.getHost()) && event.optLong("repeatMs") == 86400000L) schedule(c, uri.getHost(), event);
            }
        } else {
            SharedPreferences prefs = c.getSharedPreferences("plans",0);
            for (String module : MODULES) for (JSONObject event : events(prefs.getString(module,"[]")).values()) schedule(c, module, event);
        }
        Widgets.refresh(c);
    }
    private static void display(Context c, Uri uri, JSONObject event) {
        NotificationManager manager = c.getSystemService(NotificationManager.class);
        if (!manager.areNotificationsEnabled()) return;
        String kind = event.optString("kind", event.optBoolean("sound", true) ? "normal" : "silent");
        boolean wake = "alarm".equals(kind);
        String name = wake ? "Uyg‘otuvchi signallar" : "silent".equals(kind) ? "Ovozsiz xabarlar" :
                "chime".equals(kind) ? "Namoz ohangi" : "Eslatma xabarlari";
        NotificationChannel channel = new NotificationChannel(kind, name, wake ? NotificationManager.IMPORTANCE_HIGH :
                "silent".equals(kind) ? NotificationManager.IMPORTANCE_LOW : NotificationManager.IMPORTANCE_DEFAULT);
        if ("silent".equals(kind)) channel.setSound(null, null);
        else if (wake || "chime".equals(kind)) {
            Uri sound = wake ? Settings.System.DEFAULT_ALARM_ALERT_URI : Uri.parse("android.resource://" + c.getPackageName() + "/raw/prayer_chime");
            channel.setSound(sound, new AudioAttributes.Builder().setUsage(wake ? AudioAttributes.USAGE_ALARM : AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build());
        }
        manager.createNotificationChannel(channel);
        String title = event.optString("title", "Yordamchi"), body = event.optString("body");
        Notification.Builder notification = new Notification.Builder(c, kind).setSmallIcon(R.drawable.ic_alert)
                .setContentTitle(title).setContentText(body).setStyle(new Notification.BigTextStyle().bigText(body))
                .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
                .setContentIntent(open(c, uri.getHost(), uri.getLastPathSegment()));
        if (wake) notification.setCategory(Notification.CATEGORY_ALARM).setTimeoutAfter(120000)
                .addAction(new Notification.Action.Builder(null, "To‘xtatish", alarm(c,STOP,uri.getHost(),uri.getLastPathSegment())).build());
        Notification n = notification.build();
        if (wake) n.flags |= Notification.FLAG_INSISTENT;
        try { manager.notify(uri.toString(), 1, n); } catch (SecurityException ignored) { }
    }
}
