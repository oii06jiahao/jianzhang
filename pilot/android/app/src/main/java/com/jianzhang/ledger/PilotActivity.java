package com.jianzhang.ledger;

import android.content.Intent;
import android.net.Uri;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public final class PilotActivity extends FlutterActivity {
    private static final String RULES_PAGE = "file:///android_asset/pilot-rules.html";
    private final List<Runnable> pending = new ArrayList<>();
    private WebView rules;
    private MethodChannel channel;
    private LedgerFiles files;
    private EntrySound entrySound;
    private boolean ready;
    private boolean failed;
    private static final int READ_BACKUP = 41;
    private static final int WRITE_BACKUP = 42;
    private MethodChannel.Result backupResult;
    private String backupContent;

    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        files = new LedgerFiles(getFilesDir());
        try {
            entrySound = new EntrySound(this);
        } catch (RuntimeException ignored) {
            // Audio is optional. The ledger must still start if playback is unavailable.
        }
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "jianzhang/ledger");
        channel.setMethodCallHandler(this::onLedgerCall);
        rules = new WebView(this);
        rules.getSettings().setJavaScriptEnabled(true);
        rules.getSettings().setAllowFileAccess(false);
        rules.getSettings().setAllowContentAccess(false);
        rules.getSettings().setBlockNetworkLoads(true);
        rules.addJavascriptInterface(new LocalRules(), "PilotNative");
        rules.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return true;
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
                failed = true;
                flushPending();
            }
        });
        rules.loadUrl(RULES_PAGE);
    }

    private void onLedgerCall(MethodCall call, MethodChannel.Result result) {
        if ("playEntrySound".equals(call.method)) {
            try {
                if (entrySound != null) entrySound.play();
            } catch (RuntimeException ignored) {
                // Device audio state can change between saving and playing.
            }
            result.success(null);
            return;
        }
        if ("readBillFile".equals(call.method)) {
            new Thread(() -> {
                try {
                    Object documents = BillImportFiles.read(getCacheDir(), call.argument("path"), call.argument("password"));
                    runOnUiThread(() -> result.success(documents));
                } catch (BillImportFiles.ReadError error) {
                    runOnUiThread(() -> result.error(error.code, error.getMessage(), null));
                } catch (IOException | RuntimeException error) {
                    runOnUiThread(() -> result.error("billFile", "无法读取账单文件，请选择平台原始导出的文件", null));
                }
            }, "flutter-bill-import").start();
            return;
        }
        if ("readBackup".equals(call.method) || "writeBackup".equals(call.method)) {
            chooseBackup("writeBackup".equals(call.method), call.arguments(), result);
            return;
        }
        final String arguments = new JSONArray().put(call.method).put(JSONObject.wrap(call.arguments)).toString()
            .replace("\u2028", "\\u2028").replace("\u2029", "\\u2029");
        Runnable dispatch = () -> {
            if (failed || rules == null) {
                result.error("ledger", "无法启动账本规则", null);
                return;
            }
            rules.evaluateJavascript("window.pilotLedger(..." + arguments + ")", value -> {
                try {
                    JSONArray response = new JSONArray("[" + value + "]");
                    if (response.isNull(0)) throw new JSONException("No rule response");
                    result.success(response.getString(0));
                } catch (JSONException error) {
                    result.error("ledger", "无法读取账本规则结果", null);
                }
            });
        };
        if (ready || failed) dispatch.run();
        else pending.add(dispatch);
    }

    @SuppressWarnings("deprecation")
    private void chooseBackup(boolean save, String text, MethodChannel.Result result) {
        if (backupResult != null) {
            result.error("backup", "正在选择备份文件", null);
            return;
        }
        backupResult = result;
        backupContent = text;
        Intent intent = new Intent(save ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(save ? "application/json" : "*/*");
        if (save) intent.putExtra(Intent.EXTRA_TITLE, "简账备份.json");
        try {
            startActivityForResult(intent, save ? WRITE_BACKUP : READ_BACKUP);
        } catch (RuntimeException error) {
            backupResult = null;
            backupContent = null;
            result.error("backup", "无法打开系统文件选择器", null);
        }
    }

    @Override
    @SuppressWarnings("deprecation")
    protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if ((request != READ_BACKUP && request != WRITE_BACKUP) || backupResult == null) return;
        MethodChannel.Result completion = backupResult;
        String content = backupContent;
        backupResult = null;
        backupContent = null;
        Uri uri = data == null ? null : data.getData();
        if (result != RESULT_OK || uri == null) {
            completion.success(null);
            return;
        }
        new Thread(() -> {
            try {
                Object value;
                if (request == READ_BACKUP) {
                    try (InputStream input = getContentResolver().openInputStream(uri)) {
                        value = BackupFiles.read(input);
                    }
                } else {
                    if (content == null) throw new IOException();
                    try (OutputStream output = getContentResolver().openOutputStream(uri, "wt")) {
                        if (output == null) throw new IOException();
                        output.write(content.getBytes(StandardCharsets.UTF_8));
                    }
                    value = true;
                }
                runOnUiThread(() -> completion.success(value));
            } catch (IOException | SecurityException error) {
                runOnUiThread(() -> completion.error("backup",
                    request == READ_BACKUP ? "读取失败，或备份超过 64 MB" : "导出失败", null));
            }
        }, "flutter-ledger-backup").start();
    }

    private void flushPending() {
        List<Runnable> waiting = new ArrayList<>(pending);
        pending.clear();
        waiting.forEach(Runnable::run);
    }

    public final class LocalRules {
        @JavascriptInterface public String read() { return files.readBook(); }
        @JavascriptInterface public boolean write(String previous, String value) {
            return files.replaceBook(previous, value);
        }
        @JavascriptInterface public String readGlass() {
            return getSharedPreferences("flutter-ui", MODE_PRIVATE).getString("glass", "ultra");
        }
        @JavascriptInterface public boolean writeGlass(String value) {
            return getSharedPreferences("flutter-ui", MODE_PRIVATE).edit().putString("glass", value).commit();
        }
        @JavascriptInterface public String readAppearance() {
            return getSharedPreferences("flutter-ui", MODE_PRIVATE).getString("appearance", "system");
        }
        @JavascriptInterface public boolean writeAppearance(String value) {
            return getSharedPreferences("flutter-ui", MODE_PRIVATE).edit().putString("appearance", value).commit();
        }
        @JavascriptInterface public String readEntryPosition() {
            return getSharedPreferences("flutter-ui", MODE_PRIVATE).getString("entry-position", "[1,1]");
        }
        @JavascriptInterface public boolean writeEntryPosition(String value) {
            return getSharedPreferences("flutter-ui", MODE_PRIVATE).edit().putString("entry-position", value).commit();
        }
        @JavascriptInterface public String fingerprint(String value) {
            try {
                byte[] digest = MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8));
                StringBuilder hex = new StringBuilder(64);
                for (byte digit : digest) hex.append(String.format(Locale.ROOT, "%02x", digit & 0xff));
                return hex.toString();
            } catch (NoSuchAlgorithmException error) {
                throw new IllegalStateException(error);
            }
        }
        @JavascriptInterface public void ready() {
            runOnUiThread(() -> {
                ready = true;
                flushPending();
            });
        }
    }

    @Override
    public void cleanUpFlutterEngine(FlutterEngine engine) {
        channel.setMethodCallHandler(null);
        if (entrySound != null) {
            entrySound.close();
            entrySound = null;
        }
        failed = true;
        flushPending();
        rules.destroy();
        rules = null;
        super.cleanUpFlutterEngine(engine);
    }
}
