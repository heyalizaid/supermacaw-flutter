package com.supermacaw.flutter;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.util.AtomicFile;
import com.android.installreferrer.api.InstallReferrerClient;
import com.android.installreferrer.api.InstallReferrerStateListener;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicBoolean;

public final class SuperMacawPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private static final Object LOCK = new Object();
    private Context context;
    private MethodChannel channel;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "com.supermacaw/flutter");
        channel.setMethodCallHandler(this);
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        channel = null;
        context = null;
    }

    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        String scope = call.arguments instanceof String ? (String) call.arguments : null;
        switch (call.method) {
            case "uuid": uuid(result); break;
            case "installation": installation(scope, result); break;
            case "playReferrer": playReferrer(scope, result); break;
            case "finishPlayReferrer": finishPlayReferrer(scope, result); break;
            default: result.notImplemented();
        }
    }

    private File path(String scope, String suffix) throws IOException {
        if (scope == null || !scope.matches("(test|live)-smpk_[a-f0-9]{48}")) {
            throw new IOException("Invalid app scope.");
        }
        return new File(context.getNoBackupFilesDir(), scope + suffix);
    }

    public void uuid(MethodChannel.Result result) { result.success(UUID.randomUUID().toString()); }

    public void installation(String scope, MethodChannel.Result result) {
        synchronized (LOCK) {
            try {
                AtomicFile file = new AtomicFile(path(scope, ".uuid"));
                if (file.getBaseFile().exists()) {
                    String stored = new String(file.readFully(), StandardCharsets.US_ASCII);
                    result.success(UUID.fromString(stored).toString());
                    return;
                }
                String id = UUID.randomUUID().toString();
                FileOutputStream output = file.startWrite();
                try {
                    output.write(id.getBytes(StandardCharsets.US_ASCII));
                    file.finishWrite(output);
                } catch (IOException error) {
                    file.failWrite(output);
                    throw error;
                }
                result.success(id);
            } catch (Exception error) {
                result.error("storage", "Unable to access installation.", null);
            }
        }
    }

    public void finishPlayReferrer(String scope, MethodChannel.Result result) {
        try {
            path(scope, ".play").createNewFile();
            result.success(null);
        } catch (Exception error) {
            result.error("storage", "Unable to persist referrer completion.", null);
        }
    }

    public void playReferrer(String scope, MethodChannel.Result result) {
        try {
            if (path(scope, ".play").exists()) {
                result.success(null);
                return;
            }
            InstallReferrerClient client = InstallReferrerClient.newBuilder(context).build();
            new Request(client, result).begin();
        } catch (Exception error) {
            result.success(null);
        }
    }

    // A missing or disconnected Play service must not block startup. Null
    // means retry at next launch, an empty string is a completed organic read.
    private static final class Request implements InstallReferrerStateListener {
        private final InstallReferrerClient client;
        private final MethodChannel.Result result;
        private final Handler main = new Handler(Looper.getMainLooper());
        private final AtomicBoolean finished = new AtomicBoolean();
        private final Runnable timeout = () -> complete(null);

        Request(InstallReferrerClient client, MethodChannel.Result result) {
            this.client = client;
            this.result = result;
        }

        void begin() {
            main.postDelayed(timeout, 3000);
            try { client.startConnection(this); }
            catch (RuntimeException error) { complete(null); }
        }

        @Override public void onInstallReferrerSetupFinished(int status) {
            if (finished.get()) return;
            if (status == InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED) {
                complete("");
            } else if (status == InstallReferrerClient.InstallReferrerResponse.OK) {
                try {
                    String referrer = client.getInstallReferrer().getInstallReferrer();
                    complete(referrer == null ? "" : referrer);
                } catch (Exception error) { complete(null); }
            } else {
                complete(null);
            }
        }

        @Override public void onInstallReferrerServiceDisconnected() { complete(null); }

        private void complete(String referrer) {
            if (!finished.compareAndSet(false, true)) return;
            main.removeCallbacks(timeout);
            try { client.endConnection(); } catch (RuntimeException ignored) {}
            result.success(referrer);
        }
    }
}
