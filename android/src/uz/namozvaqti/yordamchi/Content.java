package uz.namozvaqti.yordamchi;

import android.content.Context;
import android.net.Uri;
import android.webkit.MimeTypeMap;
import android.webkit.WebResourceResponse;

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Collections;
import java.util.Locale;

final class Content {
    static final String HOST = "appassets.androidplatform.net";
    static final String HOME = "https://" + HOST + "/index.html";
    private final Context context;

    Content(Context context) { this.context = context; }

    WebResourceResponse serve(Uri uri) {
        String path = uri.getPath();
        try {
            if ("/service/read".equals(path)) {
                String url = uri.getQueryParameter("url");
                return response("text/plain", request(url, "json"));
            }
            if ("/service/audio".equals(path)) {
                return response("audio/mpeg", request(uri.getQueryParameter("url"), "audio"));
            }
            if ("/service/book".equals(path)) {
                book(uri.getQueryParameter("url"));
                return response("text/plain", new ByteArrayInputStream(new byte[0]));
            }
            if (path == null || path.contains("..") || path.contains("\\") || !path.startsWith("/")) {
                return error(404);
            }
            String name = path.substring(1);
            String extension = name.substring(name.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
            String mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension);
            if ("js".equals(extension)) mime = "application/javascript";
            if ("woff".equals(extension)) mime = "font/woff";
            if ("json".equals(extension)) mime = "application/json";
            return response(mime == null ? "application/octet-stream" : mime, context.getAssets().open(name));
        } catch (IOException | RuntimeException e) {
            return error(path != null && path.startsWith("/service/") ? 502 : 404);
        }
    }

    static WebResourceResponse error(int code) {
        return new WebResourceResponse("text/plain", "UTF-8", code, "Unavailable",
                Collections.singletonMap("Cache-Control","no-store"), new ByteArrayInputStream(new byte[0]));
    }

    private static WebResourceResponse response(String mime, InputStream in) {
        boolean text = mime.startsWith("text/") || mime.contains("json") || mime.contains("javascript");
        return new WebResourceResponse(mime, text ? "UTF-8" : null, 200, "OK",
                Collections.singletonMap("X-Content-Type-Options","nosniff"), in);
    }

    private static boolean allowed(URL url, String format) {
        String host = url.getHost();
        if (!"https".equals(url.getProtocol()) || url.getUserInfo() != null ||
                (url.getPort() != -1 && url.getPort() != 443)) return false;
        String path = url.getPath();
        if ("audio".equals(format)) {
            return (host.equals("everyayah.com") || host.equals("www.everyayah.com"))
                    && path.matches("/data/(Alafasy_128kbps|Husary_128kbps)/[0-9]{6}\\.mp3");
        }
        if (host.equals("qa-assistant.uz") && path.matches("/yordamchi/books/[A-Za-z0-9_.-]+")) {
            return path.endsWith("pdf".equals(format) ? ".pdf" : ".json");
        }
        return "json".equals(format) && (host.equals("namoz-vaqti.uz") || host.equals("www.namoz-vaqti.uz")) && "/".equals(path);
    }

    private static InputStream request(String address, String format) throws IOException {
        URL url = new URL(address);
        for (int attempt = 0; attempt < 4; attempt++) {
            if (!allowed(url, format)) throw new IOException("URL");
            HttpURLConnection c = (HttpURLConnection) url.openConnection();
            c.setInstanceFollowRedirects(false);
            c.setConnectTimeout(10000);
            c.setReadTimeout(20000);
            c.setRequestProperty("Accept", "pdf".equals(format) ? "application/pdf" : "audio".equals(format) ? "audio/mpeg" : "application/json");
            int status = c.getResponseCode();
            if (status / 100 == 3 && c.getHeaderField("Location") != null) {
                url = new URL(url, c.getHeaderField("Location"));
                c.disconnect();
                continue;
            }
            if (status != 200) { c.disconnect(); throw new IOException("HTTP " + status); }
            return new FilterInputStream(c.getInputStream()) {
                @Override public void close() throws IOException {
                    try { super.close(); } finally { c.disconnect(); }
                }
            };
        }
        throw new IOException("Redirect");
    }

    static String digest(String key) {
        try {
            byte[] bytes = MessageDigest.getInstance("SHA-256").digest(key.getBytes(StandardCharsets.UTF_8));
            StringBuilder result = new StringBuilder(64);
            for (byte b : bytes) result.append(String.format(Locale.ROOT,"%02x", b & 255));
            return result.toString();
        } catch (java.security.NoSuchAlgorithmException e) { throw new AssertionError(e); }
    }

    File book(String path) throws IOException {
        if (path == null) throw new IOException("Kitob");
        boolean remote = path.startsWith("https://");
        if (remote ? !allowed(new URL(path), "pdf") : !path.matches("content/books/NasihatBooks/[A-Za-z0-9_-]+\\.pdf")) {
            throw new IOException("Kitob manzili");
        }
        File directory = new File(context.getFilesDir(), "pdf");
        if (!directory.isDirectory() && !directory.mkdirs() && !directory.isDirectory()) throw new IOException("Papka");
        File result = new File(directory, digest(path) + ".pdf");
        if (result.isFile()) return result;
        File temp = File.createTempFile("book-", ".part", directory);
        try {
            try (InputStream in = remote ? request(path, "pdf") : context.getAssets().open(path);
                 OutputStream out = new FileOutputStream(temp)) {
                byte[] block = new byte[32768];
                long size = 0;
                int n;
                while ((n = in.read(block)) != -1) {
                    size += n;
                    if (size > 150L * 1024 * 1024) throw new IOException("Fayl hajmi");
                    out.write(block, 0, n);
                }
            }
            try (android.os.ParcelFileDescriptor fd = android.os.ParcelFileDescriptor.open(temp, android.os.ParcelFileDescriptor.MODE_READ_ONLY);
                 android.graphics.pdf.PdfRenderer pdf = new android.graphics.pdf.PdfRenderer(fd)) {
                if (pdf.getPageCount() < 1) throw new IOException("PDF");
            }
            if (!temp.renameTo(result) && !result.isFile()) throw new IOException("Saqlash");
            return result;
        } finally { temp.delete(); }
    }
}
