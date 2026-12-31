package com.harvest.ark;

import android.util.Log;
import ohos.stage.ability.adapter.StageApplication;

public class MyApplication extends StageApplication {
    @Override
    public void onCreate() {
        Log.i("Harvest", "ArkUI-X application starting");
        super.onCreate();
    }
}
