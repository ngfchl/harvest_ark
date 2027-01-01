import { NoticeDelivery } from '../common/NoticeDelivery';
import { HarmonyServices } from '../common/HarmonyServices';
import { confirmAction } from '../components/PageControls';
import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { AppConfig } from '../common/AppConfig';
import { Prefs } from '../common/Prefs';
import { AppState } from '../state/AppState';
import { ImageProxy } from '../common/ImageProxy';
import { PreloadService } from '../common/PreloadService';
import { Logger } from '../common/Logger';
import { SafeArea } from '../common/SafeArea';
import { AppTheme } from '../common/AppTheme';
import { CrossPlatform } from '../common/CrossPlatform';
import { LoginPage } from './LoginPage';
import { ShellPage } from './ShellPage';

/**
 * 应用入口：初始化存储与配置后，根据登录态路由到登录页或主框架页。
 * 对应 Flutter 端 main.dart 的启动流程。
 */
@Entry
@Component
struct Index {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @StorageLink('themeRevision') @Watch('systemBarsChanged') themeRevision: number = 0;
  @StorageLink('shellVisible') visible: boolean = true;
  @StorageLink('shellDrawerOpen') drawer: boolean = false;
  @StorageLink('platformName') platformName: string = '';
  @StorageLink('noticeTapAccount') @Watch('openNotice') noticeTapAccount: string = '';
  @State ready: boolean = false;
  @State launchProgress: number = 8;
  private confirmingExit: boolean = false;
  private launchedAt: number = Date.now();
  private initFinished: boolean = false;
  private launchTimer: number = 0;
  private pendingWarning: string = '';

  @State loggedIn: boolean = false;
  @StorageLink('forceLoginState') @Watch('onForceLoginStateChange') forceLoginState: boolean = false;

  aboutToAppear(): void {
    this.launchedAt = Date.now();
    this.launchProgress = 8;
    this.startLaunchProgress();
    SafeArea.configureKeyboard(this.getUIContext(), () => AppState.I.refreshSystemTheme());
    this.init();
  }

  aboutToDisappear(): void {
    this.clearLaunchTimer();
  }

  onPageShow(): void {
    this.visible = true;
    AppState.I.refreshSystemTheme();
    this.openNotice();
  }

  onPageHide(): void {
    this.visible = false;
  }

  onBackPress(): boolean {
    if (this.drawer) {
      this.drawer = false;
      return true;
    }
    // iOS 根页面没有可返回的路由，保留左侧边缘打开导航菜单的行为。
    if (this.platformName === 'Apple') {
      if (this.ready && this.loggedIn) this.drawer = true;
      return true;
    }
    if (!this.loggedIn) return false;
    if (!this.confirmingExit) this.confirmExit();
    return true;
  }

  private async confirmExit(): Promise<void> {
    this.confirmingExit = true;
    try {
      if (await confirmAction(this.getUIContext(), '退出应用', '确定退出 Harvest？')) {
        await (getContext(this) as common.UIAbilityContext).terminateSelf();
      }
    } finally {
      this.confirmingExit = false;
    }
  }

  private async init(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      SafeArea.useNativeContainer();
      HarmonyServices.init(context);
      NoticeDelivery.init(context);
      await Prefs.init(context);
      await AppConfig.init(context);
      await AppConfig.loadImageProxy(context);
      ImageProxy.setProxy(AppConfig.getImageProxy());
      this.systemBarsChanged();
      await AppState.I.loadLoginHistory();
      await AppState.I.restore(context);
    } catch {
      Logger.error('应用初始化失败');
      if (!AppState.I.auth.loggedIn) {
        AppStorage.setOrCreate('loginMessage', '启动初始化失败，请检查服务器和网络后重试');
      }
    } finally {
      this.loggedIn = AppState.I.auth.loggedIn;
      // 初始化失败也应离开启动页，保留会话或进入登录页重试。
      if (this.loggedIn) {
        PreloadService.preloadDownloaders();
      }
      this.initFinished = true;
      const warning = AppStorage.get<string>('credentialWarning');
      this.pendingWarning = warning ? String(warning) : '';
      this.finishLaunchIfPossible();
    }
  }

  private startLaunchProgress(): void {
    this.clearLaunchTimer();
    this.launchTimer = setInterval(() => {
      const elapsed = Date.now() - this.launchedAt;
      if (this.initFinished && elapsed >= 3000) {
        this.finishLaunchIfPossible();
      } else if (this.initFinished) {
        this.launchProgress = Math.min(92, 8 + 84 * elapsed / 3000);
      } else if (elapsed < 3000) {
        this.launchProgress = Math.min(92, 8 + 84 * elapsed / 3000);
      } else {
        this.launchProgress = Math.min(98, 92 + (elapsed - 3000) * 0.002);
      }
    }, 16);
  }

  private clearLaunchTimer(): void {
    if (this.launchTimer) {
      clearInterval(this.launchTimer);
      this.launchTimer = 0;
    }
  }

  private finishLaunchIfPossible(): void {
    if (!this.initFinished || this.ready || Date.now() - this.launchedAt < 3000) return;
    this.launchProgress = Math.min(100, this.launchProgress + 10);
    if (this.launchProgress < 100) return;
    this.ready = true;
    this.clearLaunchTimer();
    this.openNotice();
    if (this.pendingWarning) {
      promptAction.showToast({ message: this.pendingWarning });
      this.pendingWarning = '';
    }
    setTimeout(() => {
      CrossPlatform.notifyAppReady().catch((error: Error) => {
        Logger.error('原生就绪通知失败 ' + String(error));
      });
    }, 32);
  }

  private systemBarsChanged(): void {
    CrossPlatform.setSystemBars(AppState.I.theme.dark, AppTheme.currentBackground).catch(() => {});
  }

  private onAreaChanged(area: Area): void {
    SafeArea.setContentHeight(Number(area.height));
    SafeArea.refreshNativeInsets().catch(() => {});
  }

  private openNotice(): void {
    if (!this.noticeTapAccount || !this.ready) return;
    const account = this.noticeTapAccount;
    this.noticeTapAccount = '';
    if (this.loggedIn && account === NoticeDelivery.account()) {
      const route = this.getUIContext().getRouter();
      if (route.getState().name !== 'NoticePage') route.pushUrl({ url: 'pages/NoticePage' });
    }
  }

  private onForceLoginStateChange(): void {
    if (this.forceLoginState) {
      this.loggedIn = AppState.I.auth.loggedIn;
      this.systemBarsChanged();
      this.ready = true;
      this.clearLaunchTimer();
      // 登录成功后预加载下载器数据
      if (this.loggedIn) {
        PreloadService.preloadDownloaders();
      }
      // 消费掉状态，避免重复触发
      AppStorage.setOrCreate('forceLoginState', false);
    }
  }

  build() {
    if (!this.ready) {
      if (SafeArea.nativeContainer) {
        Column() {}.width('100%').height('100%').backgroundColor('#0D1B2E')
          .onAreaChange((_, area) => this.onAreaChanged(area))
      } else {
      Stack() {
        Column() {
          Image($r('app.media.harvest_logo'))
            .width(160)
            .height(160)
            .objectFit(ImageFit.Contain)
            .accessibilityText('收割机')
          Blank().height(28)
          Stack({ alignContent: Alignment.Start }) {
            Row().width(160).height(6).backgroundColor('#263F56').borderRadius(3)
            Row().width(this.launchProgress * 1.6).height(6).backgroundColor('#38BDF8').borderRadius(3)
          }.width(160).height(6)
        }.alignItems(HorizontalAlign.Center).translate({ y: 12 })
      }.width('100%').height('100%').backgroundColor('#0D1B2E')
      .onAreaChange((_, area) => this.onAreaChanged(area))
      }
    } else if (this.loggedIn) {
      Column() {
        ForEach([this.themeRevision], (revision: number) => {
          ShellPage()
        }, (revision: number) => String(revision))
      }.width('100%').height('100%').padding({ bottom: SafeArea.keyboardInset })
      .onAreaChange((_, area) => this.onAreaChanged(area))
    } else {
      Column() {
        ForEach([this.themeRevision], (revision: number) => {
          LoginPage()
        }, (revision: number) => String(revision))
      }.width('100%').height('100%')
        .padding({ bottom: SafeArea.keyboardInset })
        .onAreaChange((_, area) => this.onAreaChanged(area))
    }
  }
}
