package uz.namozvaqti.yordamchi;

import android.Manifest;
import android.app.Activity;
import android.app.AlarmManager;
import android.app.NotificationManager;
import android.content.*;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import android.net.Uri;
import android.os.*;
import android.provider.Settings;
import android.util.AtomicFile;
import android.view.View;
import android.webkit.*;
import android.widget.Toast;
import org.json.JSONObject;
import java.io.*;
import java.nio.charset.StandardCharsets;

public final class MainActivity extends Activity {
    private WebView web;
    private boolean ready;
    private int backgroundColor;
    private int lastTopInset = -1, lastBottomInset = -1;
    private String pendingModule, pendingItem;
    private Content content;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        accept(getIntent());
        content = new Content(this);
        web = new WebView(this);
        WebSettings config = web.getSettings();
        config.setJavaScriptEnabled(true);
        config.setDomStorageEnabled(true);
        config.setAllowFileAccess(false);
        config.setAllowContentAccess(false);
        config.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        config.setMediaPlaybackRequiresUserGesture(false);
        backgroundColor = Color.rgb(238, 234, 226);
        web.setBackgroundColor(backgroundColor);
        web.addJavascriptInterface(new Device(), "Device");
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new WebViewClient() {
            @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest r) {
                Uri u = r.getUrl();
                if ("https".equals(u.getScheme()) && Content.HOST.equals(u.getHost())) return content.serve(u);
                if ("https".equals(u.getScheme()) && ("everyayah.com".equals(u.getHost()) || "www.everyayah.com".equals(u.getHost()))) return null;
                return Content.error(403);
            }
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if (r.isForMainFrame() && r.hasGesture() && "https".equals(u.getScheme()) && !Content.HOST.equals(u.getHost())) {
                    try { startActivity(new Intent(Intent.ACTION_VIEW, u)); }
                    catch (ActivityNotFoundException ignored) { toast("Havolani ochadigan ilova topilmadi."); }
                }
                return true;
            }
            @Override public void onPageFinished(WebView v, String url) {
                if (Content.HOME.equals(url)) { ready = true; sendInsets(true); route(); }
            }
        });
        setContentView(web);
        web.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,oright,ob)->{ if (ready) sendInsets(false); });
        web.loadUrl(Content.HOME);
    }

    private void sendInsets(boolean force) {
        android.view.WindowInsets insets = getWindow().getDecorView().getRootWindowInsets();
        if (insets == null) return;
        float density = getResources().getDisplayMetrics().density;
        int top = Math.round(insets.getStableInsetTop()/density);
        int bottom = Math.round(insets.getStableInsetBottom()/density);
        if (force || top != lastTopInset || bottom != lastBottomInset) {
            lastTopInset=top; lastBottomInset=bottom;
            js("App.insets("+top+","+bottom+")");
        }
    }

    private void accept(Intent intent) {
        Uri uri = intent.getData();
        if (uri == null || !"qori-namoz".equals(uri.getScheme())) return;
        String module = "times".equals(uri.getHost()) ? "namoz" : uri.getHost();
        if (Alerts.known(module)) {
            pendingModule = module;
            pendingItem = uri.getLastPathSegment();
        }
    }
    @Override protected void onNewIntent(Intent intent) { super.onNewIntent(intent); setIntent(intent); accept(intent); route(); }
    private void route() {
        if (!ready || pendingModule == null) return;
        js("App.route(" + JSONObject.quote(pendingModule) + "," + JSONObject.quote(pendingItem == null ? "" : pendingItem) + ")");
        pendingModule = null;
        pendingItem = null;
    }
    @Override protected void onResume() { super.onResume(); if (ready) js("App.resume()"); }
    @Override protected void onPause() { if (ready) js("App.pause()"); super.onPause(); }
    @Override protected void onDestroy() {
        ready = false;
        web.removeJavascriptInterface("Device");
        web.destroy();
        super.onDestroy();
    }
    @Override public void onBackPressed() {
        if (!ready) { super.onBackPressed(); return; }
        web.evaluateJavascript("App.back()", value -> { if (!"true".equals(value)) moveTaskToBack(true); });
    }
    private void js(String code) { if (!isDestroyed()) web.evaluateJavascript(code, null); }
    private void toast(String text) { runOnUiThread(() -> Toast.makeText(this, text, Toast.LENGTH_SHORT).show()); }

    private final class Device {
        private AtomicFile file(String key) {
            return new AtomicFile(new File(getFilesDir(), "value-" + Content.digest(key)));
        }
        @JavascriptInterface public synchronized String read(String key) {
            try { return new String(file(key).readFully(), StandardCharsets.UTF_8); }
            catch (FileNotFoundException e) { return null; }
            catch (IOException e) { throw new IllegalStateException("Ma’lumotni o‘qib bo‘lmadi.", e); }
        }
        @JavascriptInterface public synchronized boolean write(String key, String value) {
            AtomicFile f = file(key);
            FileOutputStream out = null;
            try {
                out = f.startWrite();
                out.write(value.getBytes(StandardCharsets.UTF_8));
                f.finishWrite(out);
                return true;
            } catch (IOException e) { f.failWrite(out); return false; }
        }
        @JavascriptInterface public void plan(String module, String events) {
            if (Alerts.known(module)) Alerts.replace(MainActivity.this, module, events);
        }
        @JavascriptInterface public void widget(String module, String title, String body) {
            Widgets.updateContent(MainActivity.this, module, title, body);
        }
        @JavascriptInterface public void timeline(String module, String entries) {
            Widgets.timeline(MainActivity.this, module, entries);
        }
        @JavascriptInterface public String getWidgetTimeline(String module) {
            return Alerts.known(module) ? getSharedPreferences("widgets",0).getString(module+"-timeline","[]") : "[]";
        }
        @JavascriptInterface public void widgetAppearance(String mode) { Widgets.appearance(MainActivity.this, mode); }
        @JavascriptInterface public void showToast(String message) { toast(message); }
        @JavascriptInterface public void share(String text) {
            runOnUiThread(() -> startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND)
                    .setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "Ulashish")));
        }
        @JavascriptInterface public void pdf(String path, int page, String title, boolean dark) {
            runOnUiThread(() -> startActivity(new Intent(MainActivity.this, BookActivity.class)
                    .putExtra("path", path).putExtra("page", page).putExtra("title",title).putExtra("dark",dark)));
        }
        @JavascriptInterface public String permissions() {
            NotificationManager manager = getSystemService(NotificationManager.class);
            boolean exact = Build.VERSION.SDK_INT < 31 || getSystemService(AlarmManager.class).canScheduleExactAlarms();
            return "{\"notifications\":" + manager.areNotificationsEnabled() + ",\"exact\":" + exact + "}";
        }
        @JavascriptInterface public boolean headphoneOutput() {
            android.media.AudioManager manager = getSystemService(android.media.AudioManager.class);
            android.media.AudioDeviceInfo[] devices;
            try {
                if (Build.VERSION.SDK_INT >= 33) {
                    android.media.AudioAttributes music = new android.media.AudioAttributes.Builder()
                            .setUsage(android.media.AudioAttributes.USAGE_MEDIA).build();
                    devices = manager.getAudioDevicesForAttributes(music).toArray(new android.media.AudioDeviceInfo[0]);
                } else devices = manager.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS);
            } catch (RuntimeException ignored) { return false; }
            for (android.media.AudioDeviceInfo info : devices) {
                switch (info.getType()) {
                    case android.media.AudioDeviceInfo.TYPE_BLUETOOTH_A2DP:
                    case android.media.AudioDeviceInfo.TYPE_BLE_HEADSET:
                    case android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET:
                    case android.media.AudioDeviceInfo.TYPE_WIRED_HEADPHONES:
                    case android.media.AudioDeviceInfo.TYPE_USB_HEADSET:
                        return true;
                    default: break;
                }
            }
            return false;
        }
        @JavascriptInterface public void requestNotifications() {
            runOnUiThread(() -> {
                if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                    boolean asked = getPreferences(0).getBoolean("asked", false);
                    if (asked && !shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)) {
                        notificationSettings();
                    } else {
                        getPreferences(0).edit().putBoolean("asked", true).apply();
                        requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 101);
                    }
                } else if (!getSystemService(NotificationManager.class).areNotificationsEnabled()) notificationSettings();
            });
        }
        @JavascriptInterface public void notificationSettings() {
            runOnUiThread(() -> startActivity(new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName())));
        }
        @JavascriptInterface public void requestExact() {
            if (Build.VERSION.SDK_INT >= 31 && !getSystemService(AlarmManager.class).canScheduleExactAlarms()) runOnUiThread(() -> {
                try { startActivity(new Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + getPackageName()))); }
                catch (ActivityNotFoundException ignored) { toast("Aniq signal ruxsati telefon sozlamalarida boshqariladi."); }
            });
        }
        @JavascriptInterface public void presentation(String kind, boolean dark) {
            runOnUiThread(() -> {
                boolean reading = "immersive".equals(kind);
                int color = Color.parseColor(dark ? "#0E1412" : "#EEEAE2");
                if (color != backgroundColor) {
                    // The area below a resized WebView is visible with a hardware keyboard.
                    backgroundColor = color;
                    getWindow().setBackgroundDrawable(new ColorDrawable(color));
                    web.setBackgroundColor(color);
                }
                int top = "sheet".equals(kind) ? Color.parseColor(dark ? "#080B0A" : "#C1BEB6") : color;
                getWindow().setStatusBarColor(top);
                getWindow().setNavigationBarColor(reading ? Color.BLACK : color);
                int flags = dark ? 0 : View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
                if (reading) flags = View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY;
                getWindow().getDecorView().setSystemUiVisibility(flags);
            });
        }
        @JavascriptInterface public boolean dark() {
            int mode = getResources().getConfiguration().uiMode & android.content.res.Configuration.UI_MODE_NIGHT_MASK;
            return mode == android.content.res.Configuration.UI_MODE_NIGHT_YES;
        }
    }
    @Override public void onConfigurationChanged(android.content.res.Configuration config) {
        super.onConfigurationChanged(config);
        if (ready) js("App.applyTheme()");
    }
}
