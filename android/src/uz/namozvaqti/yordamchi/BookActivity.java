package uz.namozvaqti.yordamchi;

import android.app.Activity;
import android.app.AlertDialog;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.pdf.PdfRenderer;
import android.net.Uri;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.text.InputType;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public final class BookActivity extends Activity {
    private final ExecutorService io = Executors.newSingleThreadExecutor();
    private WebView viewer;
    private TextView message;
    private PdfRenderer document;
    private volatile int page, count;
    private volatile boolean closed;

    private int dp(float value) { return Math.round(value * getResources().getDisplayMetrics().density); }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        page = state == null ? getIntent().getIntExtra("page",1) : state.getInt("page",1);
        boolean dark = getIntent().getBooleanExtra("dark",false);
        int paper = Color.parseColor(dark ? "#0e1412" : "#eeeae2");
        int green = Color.parseColor(dark ? "#6ed1a3" : "#096645");
        int ink = Color.parseColor(dark ? "#e6efe8" : "#1a382e");
        getWindow().setStatusBarColor(paper);
        getWindow().setNavigationBarColor(paper);
        getWindow().getDecorView().setSystemUiVisibility(dark ? 0 : View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(paper);
        LinearLayout bar = new LinearLayout(this);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(16),0,dp(16),0);
        root.addView(bar,new LinearLayout.LayoutParams(-1,dp(56)));
        Button back = new Button(this,null,android.R.attr.borderlessButtonStyle);
        GradientDrawable capsule = new GradientDrawable();
        capsule.setColor(dark ? 0xff29332d : 0xfff8f6f1); capsule.setCornerRadius(dp(22));
        back.setBackground(capsule); back.setElevation(dp(1));
        back.setText("‹"); back.setTextSize(32); back.setTextColor(green); back.setPadding(0,0,0,dp(3));
        back.setContentDescription("Orqaga"); back.setOnClickListener(v -> finish());
        bar.addView(back,new LinearLayout.LayoutParams(dp(44),dp(44)));
        TextView title = new TextView(this);
        title.setText(getIntent().getStringExtra("title")); title.setTextSize(22); title.setTextColor(ink);
        title.setTypeface(Typeface.create("sans-serif-medium",Typeface.NORMAL));
        title.setPadding(dp(12),0,0,0); title.setSingleLine(); title.setEllipsize(TextUtils.TruncateAt.END);
        title.setOnClickListener(v -> jump());
        bar.addView(title);
        message = new TextView(this);
        message.setTextColor(ink); message.setGravity(Gravity.CENTER); message.setPadding(dp(16),0,dp(16),0);
        message.setText("Ochilmoqda…");
        root.addView(message,new LinearLayout.LayoutParams(-1,-1));
        viewer = new WebView(this);
        viewer.setVisibility(View.GONE);
        viewer.getSettings().setJavaScriptEnabled(true);
        viewer.getSettings().setAllowFileAccess(false); viewer.getSettings().setAllowContentAccess(false);
        viewer.getSettings().setBuiltInZoomControls(true); viewer.getSettings().setDisplayZoomControls(false);
        viewer.getSettings().setUseWideViewPort(true);
        viewer.addJavascriptInterface(new Position(),"Book");
        viewer.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView w,WebResourceRequest r){ return true; }
            @Override public WebResourceResponse shouldInterceptRequest(WebView w,WebResourceRequest request){
                Uri u=request.getUrl(); String path=u.getPath();
                if (!"https".equals(u.getScheme()) || !Content.HOST.equals(u.getHost()) || path==null) return Content.error(403);
                try {
                    if (path.equals("/book.html")) return new WebResourceResponse("text/html","UTF-8",getAssets().open("book.html"));
                    if (path.matches("/page/[0-9]+\\.png")) {
                        int number=Integer.parseInt(path.substring(6,path.length()-4));
                        int width=Integer.parseInt(u.getQueryParameter("width"));
                        return render(number,Math.max(300,Math.min(2200,width)));
                    }
                } catch (IOException | RuntimeException e) { return Content.error(404); }
                return Content.error(404);
            }
        });
        root.addView(viewer,new LinearLayout.LayoutParams(-1,0,1));
        setContentView(root);
        root.setOnApplyWindowInsetsListener((view,insets)->{
            int inset=0;
            if(getResources().getConfiguration().screenHeightDp>=660)
                inset=Math.max(0,dp(59)-insets.getStableInsetTop());
            view.setPadding(0,inset,0,0);return insets;
        });
        io.execute(() -> openBook());
    }
    private void openBook() {
        try {
            File file = new Content(this).book(getIntent().getStringExtra("path"));
            double ratio;
            synchronized(this) {
                if(closed)return;
                document=new PdfRenderer(ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY));
                count=document.getPageCount(); page=Math.max(1,Math.min(page,count));
                try(PdfRenderer.Page first=document.openPage(page-1)) { ratio=first.getHeight()/(double)first.getWidth(); }
            }
            runOnUiThread(()->{
                if(closed)return;
                message.setVisibility(View.GONE);viewer.setVisibility(View.VISIBLE);
                viewer.loadUrl("https://"+Content.HOST+"/book.html?pages="+count+"&start="+page+"&ratio="+ratio);
            });
        } catch (IOException | RuntimeException e) {
            runOnUiThread(()->message.setText("Kitob faylini ochib bo‘lmadi. Manbalar bo‘limidan kitobni qayta yuklab oling."));
        }
    }
    private synchronized WebResourceResponse render(int number,int width) {
        if(closed || document==null || number<1 || number>count)return Content.error(404);
        try(PdfRenderer.Page sheet=document.openPage(number-1)) {
            double ratio=sheet.getHeight()/(double)sheet.getWidth();
            int w=Math.min(width,(int)Math.sqrt(4800000/ratio));
            Bitmap bitmap=Bitmap.createBitmap(w,Math.max(1,(int)Math.round(w*ratio)),Bitmap.Config.ARGB_8888);
            try {
                bitmap.eraseColor(Color.WHITE);
                sheet.render(bitmap,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY);
                ByteArrayOutputStream out=new ByteArrayOutputStream();
                bitmap.compress(Bitmap.CompressFormat.PNG,100,out);
                return new WebResourceResponse("image/png",null,new ByteArrayInputStream(out.toByteArray()));
            } finally { bitmap.recycle(); }
        }
    }
    private final class Position {
        @JavascriptInterface public void position(int number){ if(number>=1 && number<=count)page=number; }
    }
    private void jump() {
        if(count==0)return;
        EditText field=new EditText(this);field.setInputType(InputType.TYPE_CLASS_NUMBER);
        field.setText(Integer.toString(page));field.selectAll();field.setSingleLine();
        new AlertDialog.Builder(this).setTitle("Sahifaga o‘tish").setView(field)
            .setNegativeButton("Yopish",null).setPositiveButton("O‘tish",(d,w)->{
                try { int index=Math.max(1,Math.min(count,Integer.parseInt(field.getText().toString())));
                    viewer.evaluateJavascript("goToPage("+index+")",null);
                } catch(NumberFormatException ignored) { }
            }).show();
    }
    @Override protected void onSaveInstanceState(Bundle out) { super.onSaveInstanceState(out);out.putInt("page",page); }
    @Override public void onDestroy() {
        closed=true;
        viewer.removeJavascriptInterface("Book"); viewer.destroy();
        io.execute(()->{ synchronized(this){if(document!=null)document.close();} });io.shutdown();
        super.onDestroy();
    }
}
