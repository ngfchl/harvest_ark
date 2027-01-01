import AbilityConstant from '@ohos.app.ability.AbilityConstant';
import hilog from '@ohos.hilog';
import UIAbility from '@ohos.app.ability.UIAbility';
import Want from '@ohos.app.ability.Want';
import window from '@ohos.window';
import { Configuration } from '@kit.AbilityKit';
import { AppState } from '../state/AppState';
import { SafeArea } from '../common/SafeArea';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam) {
    hilog.info(0x0000, 'HarvestEntry', '%{public}s', 'Ability onCreate');
  }

  onDestroy() {
    hilog.info(0x0000, 'HarvestEntry', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage) {
    try {
      const stage = windowStage as Object as Record<string, Object>;
      const getMainWindowSync = stage['getMainWindowSync'] as () => window.Window;
      const win = getMainWindowSync();
      SafeArea.update(win);
    } catch {}
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'HarvestEntry', 'Failed to load content. Cause: %{public}s', JSON.stringify(err));
      }
    });
  }

  onWindowStageDestroy() {
    hilog.info(0x0000, 'HarvestEntry', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    AppState.I.onThemeConfigurationChanged(newConfig.colorMode);
  }

  onForeground() {
    AppState.I.refreshSystemTheme();
    AppStorage.setOrCreate('appForeground', true);
    hilog.info(0x0000, 'HarvestEntry', '%{public}s', 'Ability onForeground');
  }

  onBackground() {
    AppStorage.setOrCreate('appForeground', false);
    hilog.info(0x0000, 'HarvestEntry', '%{public}s', 'Ability onBackground');
  }
}
