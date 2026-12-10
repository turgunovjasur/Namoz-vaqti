try {
  App.start();
} catch (error) {
  document.getElementById('main').innerHTML =
    '<section class="card"><h2>Ilovani ochib bo‘lmadi</h2>' +
    '<p>Android System WebView yoki Chrome’ni yangilab, Yordamchini qayta oching.</p>' +
    '<a href="https://play.google.com/store/apps/details?id=com.google.android.webview">Android System WebView</a></section>';
  console.error(error);
}
