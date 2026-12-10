package uz.namozvaqti.yordamchi;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.os.Build;
import android.os.Bundle;
import android.os.SystemClock;
import android.util.SizeF;
import android.util.TypedValue;
import android.view.View;
import android.widget.RemoteViews;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;

public class Widgets extends AppWidgetProvider {
    public static final class Namoz extends Widgets {}
    public static final class Hisob extends Widgets {}
    public static final class Eslatmalar extends Widgets {}
    public static final class Nasihat extends Widgets {}
    private static final Class<?>[] PROVIDERS = {Namoz.class, Hisob.class, Eslatmalar.class, Nasihat.class};
    private static final String CHANGE = "uz.namozvaqti.yordamchi.WIDGET";
    private static final ZoneId ZONE = ZoneId.of("Asia/Tashkent");
    private static final String[] MONTHS = {"yanvar","fevral","mart","aprel","may","iyun","iyul","avgust","sentabr","oktabr","noyabr","dekabr"};
    private static final int INK = 0xff1a211f, DARK_INK = 0xffe6efe8, GREEN = 0xff076146, DARK_GREEN = 0xff6ed1a3;
    private static final int MUTED = 0xff526459, DARK_MUTED = 0xffb4c3b9;
    private enum Size { SMALL, MEDIUM, LARGE }

    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences("widgets", Context.MODE_PRIVATE); }
    static void appearance(Context c, String mode) {
        if (!"system".equals(mode) && !"dark".equals(mode) && !"light".equals(mode)) return;
        prefs(c).edit().putString("appearance",mode).apply();
        refresh(c);
    }
    public static void updateContent(Context c, String module, String title, String body) {
        SharedPreferences p = prefs(c);
        if (!Alerts.known(module) || (title.equals(p.getString(module+"-title", "")) && body.equals(p.getString(module+"-body","")))) return;
        p.edit().putString(module+"-title",title).putString(module+"-body",body).apply();
        refresh(c,module);
    }
    public static void timeline(Context c, String module, String entries) {
        SharedPreferences p = prefs(c);
        if (!Alerts.known(module) || entries.equals(p.getString(module+"-timeline","[]"))) return;
        p.edit().putString(module+"-timeline",entries).apply();
        refresh(c,module);
    }
    private static JSONObject current(Context c, String module, long now) {
        try {
            JSONArray timeline = new JSONArray(prefs(c).getString(module+"-timeline","[]"));
            for (int i=0; i<timeline.length(); i++) {
                JSONObject row=timeline.optJSONObject(i);
                if (row!=null && row.optLong("until")>now) return row;
            }
        } catch (JSONException ignored) { }
        return new JSONObject();
    }
    private static void schedule(Context c, Class<?> type, long at) {
        Intent intent=new Intent(c,type).setAction(CHANGE);
        PendingIntent tick=PendingIntent.getBroadcast(c,0,intent,PendingIntent.FLAG_IMMUTABLE);
        AlarmManager manager=c.getSystemService(AlarmManager.class);
        long nextIn=at-System.currentTimeMillis();
        // Terminal snapshots and distant year-2099 placeholders have no transition to wake for.
        if(nextIn<=0 || nextIn>366L*86400000) { manager.cancel(tick);return; }
        if(Build.VERSION.SDK_INT<31 || manager.canScheduleExactAlarms()) {
            try {manager.setExact(AlarmManager.RTC,at,tick);return;} catch(SecurityException ignored) { }
        }
        manager.set(AlarmManager.RTC,at,tick);
    }
    @Override public void onReceive(Context c, Intent i) {
        super.onReceive(c,i);
        if(CHANGE.equals(i.getAction())) refresh(c,getClass().getSimpleName().toLowerCase(Locale.ROOT));
    }
    @Override public void onDisabled(Context c) { schedule(c,getClass(),0); }
    static void refresh(Context c) { refresh(c,null); }
    private static void refresh(Context c,String only) {
        AppWidgetManager mgr=AppWidgetManager.getInstance(c);
        if(mgr==null) return;
        for(Class<?> type:PROVIDERS) {
            String module=type.getSimpleName().toLowerCase(Locale.ROOT);
            if(only!=null && !module.equals(only)) continue;
            int[] ids=mgr.getAppWidgetIds(new ComponentName(c,type));
            if(ids.length>0) update(c,mgr,type,ids);
        }
    }
    @Override public void onUpdate(Context c,AppWidgetManager mgr,int[] ids) { update(c,mgr,getClass(),ids); }
    @Override public void onAppWidgetOptionsChanged(Context c,AppWidgetManager mgr,int id,Bundle opts) { update(c,mgr,getClass(),new int[]{id}); }
    private static void update(Context c,AppWidgetManager mgr,Class<?> type,int[] ids) {
        String module=type.getSimpleName().toLowerCase(Locale.ROOT);
        long now=System.currentTimeMillis();
        JSONObject row=current(c,module,now);
        String body=prefs(c).getString(module+"-body","");
        boolean enabled=!"Bo‘lim o‘chirilgan".equals(body);
        schedule(c,type,enabled ? row.optLong("until") : 0);
        Skin skin=new Skin(c);
        for(int id:ids) {
            if(Build.VERSION.SDK_INT>=31) {
                Map<SizeF,RemoteViews> layouts=new LinkedHashMap<>();
                layouts.put(new SizeF(100,100),draw(c,module,Size.SMALL,row,enabled,now,skin));
                layouts.put(new SizeF(210,100),draw(c,module,Size.MEDIUM,row,enabled,now,skin));
                if(!module.equals("hisob")) layouts.put(new SizeF(210,260),draw(c,module,Size.LARGE,row,enabled,now,skin));
                mgr.updateAppWidget(id,new RemoteViews(layouts));
            } else {
                Bundle o=mgr.getAppWidgetOptions(id);
                Size portrait=size(module,o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,220),o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,125));
                Size landscape=size(module,o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,220),o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,125));
                RemoteViews p=draw(c,module,portrait,row,enabled,now,skin);
                mgr.updateAppWidget(id,portrait==landscape?p:new RemoteViews(draw(c,module,landscape,row,enabled,now,skin),p));
            }
        }
    }
    private static Size size(String module,int width,int height) {
        if(width<210) return Size.SMALL;
        return height>=260 && !module.equals("hisob")?Size.LARGE:Size.MEDIUM;
    }
    private static final class Skin {
        final boolean system,dark;
        Skin(Context c) {
            String mode=prefs(c).getString("appearance","system"); system="system".equals(mode);
            dark="dark".equals(mode) || (system && (c.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK)==Configuration.UI_MODE_NIGHT_YES);
        }
        void color(RemoteViews v,int id,int light,int night) {
            if(system && Build.VERSION.SDK_INT>=31) v.setColorStateList(id,"setTextColor",ColorStateList.valueOf(light),ColorStateList.valueOf(night));
            else v.setTextColor(id,dark?night:light);
        }
        void paper(RemoteViews v) {
            if(Build.VERSION.SDK_INT>=31) {
                int light=system || !dark ? 0xffffffff : 0xff0e1412;
                int night=system || dark ? 0xff0e1412 : 0xffffffff;
                v.setColorStateList(R.id.widget_root,"setBackgroundTintList",ColorStateList.valueOf(light),ColorStateList.valueOf(night));
            } else v.setInt(R.id.widget_root,"setBackgroundResource",dark?R.drawable.widget_dark:R.drawable.widget_paper);
        }
    }
    private static String header(String module) {
        switch(module) {
            case "namoz": return "☾  Namoz";
            case "hisob": return "⊞  Hisob";
            case "eslatmalar": return "◷  Eslatmalar";
            default: return "▤  Nasihat";
        }
    }
    private static RemoteViews layout(Context c,int resource) {return new RemoteViews(c.getPackageName(),resource);}
    private static void text(RemoteViews v,int id,String value) {
        v.setTextViewText(id,value);v.setViewVisibility(id,View.VISIBLE);
    }
    private static void sp(RemoteViews v,int id,float size) {v.setTextViewTextSize(id,TypedValue.COMPLEX_UNIT_SP,size);}
    private static RemoteViews draw(Context c,String module,Size size,JSONObject row,boolean enabled,long now,Skin skin) {
        RemoteViews root=layout(c,R.layout.widget);
        skin.paper(root);text(root,R.id.widget_title,header(module));skin.color(root,R.id.widget_title,GREEN,DARK_GREEN);
        skin.color(root,R.id.widget_region,MUTED,DARK_MUTED);skin.color(root,R.id.widget_subtitle,MUTED,DARK_MUTED);
        // Launchers may reapply this layout to an existing host view.
        root.setViewVisibility(R.id.widget_region,View.GONE);root.setViewVisibility(R.id.widget_subtitle,View.GONE);
        root.setContentDescription(R.id.widget_content,null);
        root.removeAllViews(R.id.widget_content);
        root.setOnClickPendingIntent(R.id.widget_root,Alerts.open(c,module,module.equals("hisob") && enabled ? "add" : ""));
        if(!enabled) message(c,root,"Bo‘lim o‘chirilgan",false,14,skin);
        else if(module.equals("hisob")) message(c,root,size==Size.SMALL ? "＋\nYozuv qo‘shish" : "＋   Yozuv qo‘shish",true,18,skin);
        else if(module.equals("namoz")) prayer(c,root,size,row,now,skin);
        else cards(c,root,module,size,row,now,skin);
        return root;
    }
    private static void message(Context c,RemoteViews root,String value,boolean accent,int font,Skin skin) {
        RemoteViews view=layout(c,R.layout.widget_action);
        text(view,R.id.widget_action,value);sp(view,R.id.widget_action,font);
        skin.color(view,R.id.widget_action,accent?GREEN:MUTED,accent?DARK_GREEN:DARK_MUTED);
        if(accent) view.setInt(R.id.widget_action,"setBackgroundResource",R.drawable.widget_tint);
        root.addView(R.id.widget_content,view);
    }
    private static ZonedDateTime date(long at) {return Instant.ofEpochMilli(at).atZone(ZONE);}
    private static String when(long at,long now) {
        ZonedDateTime t=date(at); LocalDate day=t.toLocalDate(),today=date(now).toLocalDate();
        String name=day.equals(today)?"Bugun":day.equals(today.minusDays(1))?"Kecha":t.getDayOfMonth()+"-"+MONTHS[t.getMonthValue()-1];
        return String.format(Locale.ROOT,"%s, %02d:%02d",name,t.getHour(),t.getMinute());
    }
    private static void prayer(Context c,RemoteViews root,Size size,JSONObject row,long now,Skin skin) {
        String name=row.optString("name"), time=row.optString("time"), region=row.optString("region");
        if(name.isEmpty() || time.isEmpty()) {message(c,root,"Jadvalni yuklash uchun Namoz bo‘limini oching.",false,13,skin);return;}
        text(root,size==Size.SMALL?R.id.widget_subtitle:R.id.widget_region,region);
        RemoteViews v=layout(c,R.layout.widget_prayer);
        text(v,R.id.widget_prayer_name,name);text(v,R.id.widget_prayer_time,time);
        skin.color(v,R.id.widget_prayer_name,INK,DARK_INK);skin.color(v,R.id.widget_prayer_time,GREEN,DARK_GREEN);
        long target=row.optLong("at",row.optLong("until"));
        if(size!=Size.SMALL) {
            long base=SystemClock.elapsedRealtime()+target-now;
            skin.color(v,R.id.widget_countdown,MUTED,DARK_MUTED);
            v.setChronometerCountDown(R.id.widget_countdown,true);v.setChronometer(R.id.widget_countdown,base,"Qoldi: %s",true);
            v.setViewVisibility(R.id.widget_countdown,View.VISIBLE);
        }
        if(!row.optString("day").equals(date(now).toLocalDate().toString())) {
            skin.color(v,R.id.widget_tomorrow,MUTED,DARK_MUTED);v.setViewVisibility(R.id.widget_tomorrow,View.VISIBLE);
        }
        root.addView(R.id.widget_content,v);
        JSONArray rows=row.optJSONArray("schedule");
        if(size==Size.LARGE && rows!=null) for(int i=0;i<Math.min(6,rows.length());i++) {
            JSONObject p=rows.optJSONObject(i);if(p==null)continue;
            RemoteViews line=layout(c,R.layout.widget_row);
            text(line,R.id.widget_row_title,p.optString("name"));text(line,R.id.widget_value,p.optString("time"));
            skin.color(line,R.id.widget_row_title,INK,DARK_INK);skin.color(line,R.id.widget_value,INK,DARK_INK);
            if(p.optLong("at")==target)line.setInt(R.id.widget_row,"setBackgroundResource",R.drawable.widget_tint);
            root.addView(R.id.widget_content,line);
        }
    }
    private static void cards(Context c,RemoteViews root,String module,Size size,JSONObject row,long now,Skin skin) {
        boolean advice=module.equals("nasihat"); JSONArray items=row.optJSONArray("items");
        if(advice && size==Size.SMALL) {
            int count=row.optInt("unreadCount");
            message(c,root,count>0?count+" ta":"Yangi nasihat yo‘q",count>0,count>0?34:14,skin);
            if(count>0)root.setContentDescription(R.id.widget_content,count+" ta o‘qilmagan nasihat");
            return;
        }
        if(items==null || items.length()==0) {message(c,root,advice?"Nasihat yo‘q":"Vaqti o‘tgan eslatma yo‘q",false,14,skin);return;}
        int limit=size==Size.LARGE ? (advice?3:4) : 1;
        if(size==Size.LARGE)text(root,R.id.widget_subtitle,advice?"So‘nggi nasihatlar":"Oxirgi eslatmalar");
        for(int i=0;i<Math.min(limit,items.length());i++) {
            JSONObject item=items.optJSONObject(i);if(item==null)continue;
            RemoteViews line=layout(c,R.layout.widget_row);
            text(line,R.id.widget_when,when(item.optLong("at"),now)); text(line,R.id.widget_row_title,item.optString("title"));
            sp(line,R.id.widget_row_title,!advice && size!=Size.LARGE?20:15);
            line.setInt(R.id.widget_row_title,"setMaxLines",size==Size.LARGE?1:2);
            skin.color(line,R.id.widget_row_title,INK,DARK_INK);skin.color(line,R.id.widget_when,MUTED,DARK_MUTED);
            String body=item.optString(advice?"text":"note");
            if(size!=Size.SMALL && !body.isEmpty()) {
                text(line,R.id.widget_row_body,body);skin.color(line,R.id.widget_row_body,advice?INK:MUTED,advice?DARK_INK:DARK_MUTED);
                line.setInt(R.id.widget_row_body,"setMaxLines",advice?2:1);
            }
            root.addView(R.id.widget_content,line);
        }
    }
}
