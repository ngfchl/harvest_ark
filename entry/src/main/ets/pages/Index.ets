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
  @StorageLink('noticeTapAccount') @Watch('openNotice') noticeTapAccount: string = '';
  @State ready: boolean = false;
  private confirmingExit: boolean = false;
  @State loggedIn: boolean = false;
  @StorageLink('forceLoginState') @Watch('onForceLoginStateChange') forceLoginState: boolean = false;

  aboutToAppear(): void {
    SafeArea.configureKeyboard(this.getUIContext());
    this.init();
  }

  onPageShow(): void {
    this.visible = true;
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
      this.ready = true;
      this.openNotice();
      const warning = AppStorage.get<string>('credentialWarning');
      if (warning) promptAction.showToast({ message: warning });
    }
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
      Column() {
        Image($r('app.media.start_window_icon'))
          .width(256)
          .height(256)
          .objectFit(ImageFit.Contain)
          .accessibilityText('Harvest')
      }
      .justifyContent(FlexAlign.Center)
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.start_window_background'))
      .padding({ bottom: SafeArea.keyboardInset })
      .onAreaChange((_, area) => this.onAreaChanged(area))
    } else if (this.loggedIn) {
      Column() {
        ForEach([this.themeRevision], (revision: number) => {
          ShellPage()
        }, (revision: number) => String(revision))
      }.width('100%').height('100%').padding({ bottom: SafeArea.keyboardInset })
      .onAreaChange((_, area) => this.onAreaChanged(area))
    } else {
      LoginPage()
        .padding({ bottom: SafeArea.keyboardInset })
        .onAreaChange((_, area) => this.onAreaChanged(area))
    }
  }
}
