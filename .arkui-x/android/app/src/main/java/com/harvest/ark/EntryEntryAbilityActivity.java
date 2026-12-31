package com.harvest.ark;

import android.graphics.Color;
import android.os.Bundle;
import android.view.View;
import android.view.Window;
import android.util.Log;
import ohos.ace.adapter.capability.bridge.BridgeManager;
import ohos.stage.ability.adapter.StageActivity;

public class EntryEntryAbilityActivity extends StageActivity {
    private boolean darkBars = false;
    private int barColor = Color.rgb(248, 250, 252);

    public void updateSystemBars(boolean dark, int color) {
        darkBars = dark;
        barColor = color;
        runOnUiThread(this::applySystemBars);
    }

    private void applySystemBars() {
        Window window = getWindow();
        if (window == null) return;
        window.setStatusBarColor(barColor);
        window.setNavigationBarColor(barColor);
        int flags = window.getDecorView().getSystemUiVisibility();
        flags &= ~(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        if (!darkBars) flags |= View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
        window.getDecorView().setSystemUiVisibility(flags);
    }

    @Override
    protected void onResume() {
        super.onResume();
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
        BridgeManager.getInstance().registerBridgePlugin("harvest_platform", new HarvestPlatformPlugin(this, "harvest_platform"));
        super.onCreate(savedInstanceState);
        applySystemBars();
    }
}
