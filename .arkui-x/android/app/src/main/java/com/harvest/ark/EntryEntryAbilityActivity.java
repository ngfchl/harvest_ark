package com.harvest.ark;

import android.Manifest;
import android.content.res.Configuration;
import android.graphics.Color;
import android.os.Build;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import java.util.Collections;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.widget.ProgressBar;
import ohos.ace.adapter.capability.bridge.BridgeManager;
import ohos.stage.ability.adapter.StageActivity;

public class EntryEntryAbilityActivity extends StageActivity {
    private static final int LAUNCH_BACKGROUND = Color.rgb(13, 27, 46);
    private static final long MIN_SPLASH_DURATION_MS = 3000L;
    private static final long MAX_SPLASH_DURATION_MS = 15000L;
    private static final long FADE_DURATION_MS = 180L;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private final long splashStarted = SystemClock.elapsedRealtime();
    private final SplashTick splashTick = new SplashTick(this);
    private View splashView;
    private ProgressBar splashProgress;
    private boolean splashVisible = true;
    private boolean uiReady = false;
    private long uiReadyAt = 0L;
    private int uiReadyProgress = 8;
    private long dismissStarted = -1L;
    private boolean destroyed = false;

    private static final int NOTIFICATION_PERMISSION_REQUEST = 4102;
    private volatile boolean notificationPermissionPending = false;
    private HarvestPlatformPlugin platformPlugin;
    private boolean appDarkBars = false;
    private int appBarColor = Color.rgb(248, 250, 252);

    @Override
    public boolean isUseSurfaceView() {
        return false;
    }

    private static final class SplashTick implements Runnable {
        private final EntryEntryAbilityActivity activity;

        SplashTick(EntryEntryAbilityActivity activity) {
            this.activity = activity;
        }

        @Override
        public void run() {
            activity.updateSplash();
        }
    }

    private static final class ReadyTask implements Runnable {
        private final EntryEntryAbilityActivity activity;

        ReadyTask(EntryEntryAbilityActivity activity) {
            this.activity = activity;
        }

        @Override
        public void run() {
            activity.markUiReady();
        }
    }

    private static final class SystemBarsTask implements Runnable {
        private final EntryEntryAbilityActivity activity;

        SystemBarsTask(EntryEntryAbilityActivity activity) {
            this.activity = activity;
        }

        @Override
        public void run() {
            activity.applySystemBars();
        }
    }

    public void updateSystemBars(boolean dark, int color) {
        appDarkBars = dark;
        appBarColor = color;
        runOnUiThread(new SystemBarsTask(this));
    }

    private void applySystemBars() {
        Window window = getWindow();
        if (window == null) return;
        boolean darkTheme = splashVisible || appDarkBars;
        int barColor = splashVisible ? LAUNCH_BACKGROUND : appBarColor;
        if (splashVisible) {
            window.setBackgroundDrawableResource(R.drawable.harvest_system_splash);
        } else {
            window.getDecorView().setBackgroundColor(barColor);
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
        window.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_STATUS |
                WindowManager.LayoutParams.FLAG_TRANSLUCENT_NAVIGATION |
                WindowManager.LayoutParams.FLAG_FULLSCREEN);
        if (Build.VERSION.SDK_INT >= 29) {
            window.setStatusBarContrastEnforced(false);
            window.setNavigationBarContrastEnforced(false);
        }
        window.setStatusBarColor(barColor);
        window.setNavigationBarColor(barColor);
        int flags = window.getDecorView().getSystemUiVisibility();
        flags &= ~(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        if (!darkTheme) {
            flags |= View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
        }
        window.getDecorView().setSystemUiVisibility(flags);
        if (Build.VERSION.SDK_INT >= 30 && window.getInsetsController() != null) {
            int mask = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            window.getInsetsController().setSystemBarsAppearance(darkTheme ? 0 : mask, mask);
        }
    }

    public void onArkUiReady() {
        runOnUiThread(new ReadyTask(this));
    }

    private void markUiReady() {
        if (uiReady) return;
        uiReady = true;
        uiReadyAt = SystemClock.elapsedRealtime();
        if (splashProgress != null) uiReadyProgress = splashProgress.getProgress();
        Log.i("Harvest", "ArkUI content ready");
    }

    private void installLaunchOverlay() {
        splashView = LayoutInflater.from(this).inflate(R.layout.activity_harvest_splash, null, false);
        splashProgress = splashView.findViewById(R.id.harvest_launch_progress);
        addContentView(splashView, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT));
        splashView.bringToFront();
        handler.post(splashTick);
    }

    private void updateSplash() {
        if (destroyed || !splashVisible || splashView == null || splashProgress == null) return;
        long now = SystemClock.elapsedRealtime();
        long elapsed = now - splashStarted;
        int progress;

        if (uiReady) {
            float fraction = Math.min(1f, (now - uiReadyAt) / 220f);
            progress = Math.round(uiReadyProgress + (100 - uiReadyProgress) * fraction);
        } else if (elapsed < MIN_SPLASH_DURATION_MS) {
            progress = Math.round(8f + 84f * elapsed / MIN_SPLASH_DURATION_MS);
        } else {
            progress = Math.min(98, 92 + (int) ((elapsed - MIN_SPLASH_DURATION_MS) * 2 / 1000));
        }

        boolean timedOut = elapsed >= MAX_SPLASH_DURATION_MS;
        if (timedOut) progress = 100;
        splashProgress.setProgress(progress);

        boolean canDismiss = (uiReady && elapsed >= MIN_SPLASH_DURATION_MS) || timedOut;
        if (canDismiss && progress >= 100) {
            if (dismissStarted < 0L) dismissStarted = now;
            float alpha = Math.max(0f, 1f - (now - dismissStarted) / (float) FADE_DURATION_MS);
            splashView.setAlpha(alpha);
            if (alpha <= 0f) {
                removeSplash();
                return;
            }
        }
        handler.postDelayed(splashTick, 16L);
    }

    private void removeSplash() {
        if (splashView != null && splashView.getParent() instanceof ViewGroup) {
            ((ViewGroup) splashView.getParent()).removeView(splashView);
        }
        splashView = null;
        splashProgress = null;
        splashVisible = false;
        applySystemBars();
    }

    public boolean isNotificationPermissionPending() {
        return notificationPermissionPending;
    }

    public void requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < 33 || notificationPermissionPending) return;
        notificationPermissionPending = true;
        runOnUiThread(() -> requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS},
                NOTIFICATION_PERMISSION_REQUEST));
    }

    @Override
    public synchronized void onRequestPermissionsResult(int requestCode, String[] permissions, int[] results) {
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST) {
            notificationPermissionPending = false;
            return;
        }
        super.onRequestPermissionsResult(requestCode, permissions, results);
    }

    private void notifySystemTheme() {
        if (platformPlugin != null) platformPlugin.sendMessage(Collections.singletonMap("event", "systemThemeChange"));
    }

    @Override
    public void onConfigurationChanged(Configuration configuration) {
        super.onConfigurationChanged(configuration);
        notifySystemTheme();
        applySystemBars();
    }

    @Override
    protected void onResume() {
        super.onResume();
        notifySystemTheme();
        applySystemBars();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) applySystemBars();
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        Log.i("Harvest", "EntryEntryAbilityActivity");
        setInstanceName("com.harvest.ark:entry:EntryAbility:");
        BridgeManager.getInstance().registerBridgePlugin("harvest_secure", new HarvestPlatformPlugin(this, "harvest_secure"));
        platformPlugin = new HarvestPlatformPlugin(this, "harvest_platform");
        BridgeManager.getInstance().registerBridgePlugin("harvest_platform", platformPlugin);
        super.onCreate(savedInstanceState);
        installLaunchOverlay();
        applySystemBars();
    }

    @Override
    protected void onDestroy() {
        destroyed = true;
        handler.removeCallbacksAndMessages(null);
        super.onDestroy();
    }
}
