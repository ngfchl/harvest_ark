package com.harvest.ark;

import android.Manifest;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.widget.Toast;
import org.json.JSONObject;
import android.graphics.Color;
import android.view.View;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;
import androidx.core.content.FileProvider;
import ohos.ace.adapter.capability.bridge.BridgePlugin;
import ohos.ace.plugin.webviewplugin.webcookie.WebCookiePlugin;

import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

public class HarvestPlatformPlugin extends BridgePlugin {
    private final Context context;
    private final SharedPreferences preferences;
    private WebCookiePlugin cookiePlugin;

    public HarvestPlatformPlugin(Context context, String bridgeName) {
        super(context, bridgeName, 1);
        this.context = context;
        this.preferences = context.getSharedPreferences("harvest_secure", Context.MODE_PRIVATE);
    }

    public String write(String alias, String value) {
        try {
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE, getKey());
            byte[] stored = new byte[12 + cipher.getIV().length + cipher.getIV().length];
            byte[] iv = cipher.getIV();
            byte[] encrypted = cipher.doFinal(value.getBytes(StandardCharsets.UTF_8));
            byte[] combined = new byte[iv.length + encrypted.length];
            System.arraycopy(iv, 0, combined, 0, iv.length);
            System.arraycopy(encrypted, 0, combined, iv.length, encrypted.length);
            preferences.edit().putString(alias, Base64.encodeToString(combined, Base64.NO_WRAP)).apply();
            return "ok";
        } catch (Exception e) {
            throw new IllegalStateException("Unable to save credential", e);
        }
    }

    public String read(String alias) {
        String stored = preferences.getString(alias, null);
        if (stored == null) return "";
        try {
            byte[] combined = Base64.decode(stored, Base64.NO_WRAP);
            byte[] iv = new byte[12];
            byte[] encrypted = new byte[combined.length - 12];
            System.arraycopy(combined, 0, iv, 0, 12);
            System.arraycopy(combined, 12, encrypted, 0, encrypted.length);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE, getKey(), new GCMParameterSpec(128, iv));
            return new String(cipher.doFinal(encrypted), StandardCharsets.UTF_8);
        } catch (Exception e) {
            return "";
        }
    }

    public String remove(String alias) {
        preferences.edit().remove(alias).apply();
        return "ok";
    }

    public String platformName() {
        return "安卓";
    }

    public String webCookieSet(String url, String value) {
        if (cookiePlugin == null) cookiePlugin = new WebCookiePlugin(context);
        int result = cookiePlugin.configCookieSync(url, value, false, true);
        if (result != 0) throw new IllegalStateException("Unable to set site cookie");
        return "ok";
    }

    private static final String NOTICE_CHANNEL = "harvest_notices";

    private NotificationManager notifications() {
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        manager.createNotificationChannel(new NotificationChannel(NOTICE_CHANNEL, "站点通知", NotificationManager.IMPORTANCE_DEFAULT));
        return manager;
    }

    public String notificationStatus() {
        if (context instanceof EntryEntryAbilityActivity &&
                ((EntryEntryAbilityActivity) context).isNotificationPermissionPending()) {
            return "pending";
        }
        NotificationManager manager = notifications();
        boolean granted = manager.areNotificationsEnabled() &&
                manager.getNotificationChannel(NOTICE_CHANNEL).getImportance() != NotificationManager.IMPORTANCE_NONE;
        return granted ? "granted" : "denied";
    }

    public String notificationRequest() {
        if (Build.VERSION.SDK_INT >= 33 &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
                context instanceof EntryEntryAbilityActivity) {
            ((EntryEntryAbilityActivity) context).requestNotificationPermission();
            return "pending";
        }
        return notificationStatus();
    }

    public String notificationDeliver(String payload) {
        if (!"granted".equals(notificationStatus())) return "error";
        try {
            JSONObject item = new JSONObject(payload);
            int id = Integer.parseInt(item.getString("id"));
            Intent intent = new Intent(context, EntryEntryAbilityActivity.class);
            intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
            PendingIntent open = PendingIntent.getActivity(context, id, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
            String body = item.getString("content");
            Notification notification = new Notification.Builder(context, NOTICE_CHANNEL)
                    .setSmallIcon(android.R.drawable.ic_dialog_info)
                    .setContentTitle(item.getString("title"))
                    .setContentText(body)
                    .setStyle(new Notification.BigTextStyle().bigText(body))
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .build();
            notifications().notify(id, notification);
            return "ok";
        } catch (Exception error) {
            return "error";
        }
    }

    public String notificationCancel(String id) {
        notifications().cancel(Integer.parseInt(id));
        return "ok";
    }

    public String notificationClear() {
        notifications().cancelAll();
        return "ok";
    }

    public String systemTheme() {
        int mode = context.getApplicationContext().getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
        return mode == Configuration.UI_MODE_NIGHT_YES ? "dark" : "light";
    }

    public String showToast(String message) {
        new Handler(Looper.getMainLooper()).post(() ->
                Toast.makeText(context.getApplicationContext(), message, Toast.LENGTH_LONG).show());
        return "ok";
    }

    public String windowMetrics() {
        return "{\"top\":0,\"bottom\":0,\"height\":0,\"keyboard\":0,\"platform\":\"安卓\"}";
    }

    public String setSystemBars(boolean dark, String background) {
        int color;
        try {
            color = Color.parseColor(background);
        } catch (Exception e) {
            color = dark ? Color.rgb(13, 27, 46) : Color.rgb(248, 250, 252);
        }
        final int barColor = color;
        if (context instanceof EntryEntryAbilityActivity) {
            ((EntryEntryAbilityActivity) context).updateSystemBars(dark, barColor);
        }
        return "ok";
    }

    public String appReady(boolean ready) {
        if (context instanceof EntryEntryAbilityActivity) {
            ((EntryEntryAbilityActivity) context).onArkUiReady();
        }
        return "ok";
    }

    public String openUrl(String url) {
        Uri uri = Uri.parse(url);
        if (!"https".equals(uri.getScheme()) && !"http".equals(uri.getScheme())) throw new IllegalArgumentException("Unsupported URL");
        Intent intent = new Intent(Intent.ACTION_VIEW, uri);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        context.startActivity(intent);
        return "ok";
    }

    public String shareText(String text, String title) {
        Intent intent = new Intent(Intent.ACTION_SEND);
        intent.setType("text/plain");
        intent.putExtra(Intent.EXTRA_TEXT, text);
        Intent chooser = Intent.createChooser(intent, title);
        chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        context.startActivity(chooser);
        return "ok";
    }

    public String shareFile(String path, String title) {
        File file = new File(path);
        if (!file.exists()) throw new IllegalArgumentException("File does not exist");
        Uri uri = FileProvider.getUriForFile(context, context.getPackageName() + ".fileprovider", file);
        Intent intent = new Intent(Intent.ACTION_SEND);
        intent.setType("image/png");
        intent.putExtra(Intent.EXTRA_STREAM, uri);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        Intent chooser = Intent.createChooser(intent, title);
        chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        context.startActivity(chooser);
        return "ok";
    }

    public String saveFile(String name, Object data) {
        try {
            File directory = new File(context.getCacheDir(), "screenshots");
            if (!directory.exists() && !directory.mkdirs()) throw new IllegalStateException("Unable to create directory");
            File file = new File(directory, name.replaceAll("[^A-Za-z0-9._-]", "_"));
            byte[] bytes;
            if (data instanceof byte[]) bytes = (byte[]) data;
            else if (data instanceof String) bytes = Base64.decode((String) data, Base64.NO_WRAP);
            else throw new IllegalArgumentException("Unsupported file data");
            try (FileOutputStream output = new FileOutputStream(file)) {
                output.write(bytes);
            }
            return file.getAbsolutePath();
        } catch (Exception e) {
            throw new IllegalStateException("Unable to save file", e);
        }
    }

    private SecretKey getKey() throws Exception {
        KeyStore keyStore = KeyStore.getInstance("AndroidKeyStore");
        keyStore.load(null);
        String alias = "HarvestCredentialKey";
        if (!keyStore.containsAlias(alias)) {
            KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
            generator.init(new KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build());
            generator.generateKey();
        }
        return ((KeyStore.SecretKeyEntry) keyStore.getEntry(alias, null)).getSecretKey();
    }
}
