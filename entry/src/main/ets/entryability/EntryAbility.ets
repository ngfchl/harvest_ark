import { AbilityConstant, Configuration, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { SafeArea } from '../common/SafeArea';
import { AppState } from '../state/AppState';

const TAG = 'HarvestEntry';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  onConfigurationUpdate(config: Configuration): void {
    AppState.I.onThemeConfigurationChanged(config.colorMode);
  }

  onForeground(): void {
    AppStorage.setOrCreate('appForeground', true);
  }

  onBackground(): void {
    AppStorage.setOrCreate('appForeground', false);
  }

  onWindowStageDestroy(): void {
    if (this.mainWindow) {
      this.mainWindow.off('windowSizeChange');
      this.mainWindow.off('avoidAreaChange');
      this.mainWindow = null;
    }
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, TAG, 'Harvest 启动');
    AppStorage.setOrCreate('want', want);
    this.handleNoticeWant(want);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.handleNoticeWant(want);
  }

  private handleNoticeWant(want: Want): void {
    if (want.action === 'harvest.notice.history' && typeof want.parameters?.['noticeAccount'] === 'string') {
      AppStorage.setOrCreate('noticeTapAccount', want.parameters['noticeAccount'] as string);
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 沉浸式状态栏，对应 Flutter 端 edgeToEdge
    const win = windowStage.getMainWindowSync();
    win.setWindowLayoutFullScreen(true);

    this.mainWindow = win;
    SafeArea.update(win);
    win.on('windowSizeChange', () => SafeArea.update(win));
    win.on('avoidAreaChange', () => SafeArea.update(win));

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, TAG, '加载首页失败: %{public}s', JSON.stringify(err));
        return;
      }
    });
  }
}
