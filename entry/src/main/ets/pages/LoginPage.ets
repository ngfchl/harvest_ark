import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { AppConfig } from '../common/AppConfig';
import { CrossPlatform } from '../common/CrossPlatform';
import { AppState, LoginHistoryEntry } from '../state/AppState';
import { SafeArea } from '../common/SafeArea';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { SetupSheet } from '../components/SetupSheet';
import { EmptyView } from '../components/Widgets';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

/**
 * 登录页：服务器地址 + 用户名 + 密码，支持历史账号快速切换。
 * 对应 modules/auth/login_page.dart 与 modules/login/*。
 */
@Component
export struct LoginPage {
  @State server: string = '';
  @State username: string = '';
  @State password: string = '';
  @State platformLabel: string = '鸿蒙';
  @State loading: boolean = false;
  @State safeTop: number = SafeArea.topPadding;
  @State safeBottom: number = SafeArea.bottomPadding;
  @State showSetup: boolean = false;
  private defaults: Record<string, Object> = {};
  @State showHistory: boolean = false;
  @State historyList: LoginHistoryEntry[] = [];
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('safeAreaRevision') @Watch('safeAreaChanged') safeAreaRevision: number = 0;
  @StorageLink('loginMessage') loginMessage: string = '';
  private historyRevision: number = 0;
  private lastLoginRestored: boolean = false;
  private listScroller: ListScroller = new ListScroller();
  private passwordController: TextInputController = new TextInputController();

  private safeAreaChanged(): void {
    this.safeTop = SafeArea.topPadding;
    this.safeBottom = SafeArea.bottomPadding;
  }

  aboutToDisappear(): void {
    this.historyRevision++;
    this.password = '';
  }

  aboutToAppear(): void {
    this.safeTop = SafeArea.topPadding;
    this.safeBottom = SafeArea.bottomPadding;
    this.refreshHistory();
    CrossPlatform.platformName().then((name: string) => this.platformLabel = name).catch(() => {});
    this.server = AppConfig.baseUrl;
    this.showHistory = AppStorage.get<boolean>('chooseAccount') ?? false;
    AppStorage.setOrCreate('chooseAccount', false);
    this.fillLastLogin();
  }

  @Builder
  private loginHistorySwipeStart(h: LoginHistoryEntry) {
    ListSwipeAction('使用', false, false, () => performSwipeAction(this.listScroller, () => this.applyHistory(h)))
  }

  @Builder
  private loginHistorySwipeEnd(h: LoginHistoryEntry) {
    ListSwipeAction('删除', true, false, () => performSwipeAction(this.listScroller, async () => {
      await AppState.I.forgetHistory(h);
      this.refreshHistory();
    }))
  }

  private refreshHistory(): void {
    this.historyList = AppState.I.loginHistory.slice().sort((a, b) => b.timestamp - a.timestamp);
  }

  private async fillLastLogin(): Promise<void> {
    if (this.lastLoginRestored) return;
    const latest = this.historyList[0];
    if (!latest) return;
    this.lastLoginRestored = true;
    const revision = ++this.historyRevision;
    const initialServer = this.server;
    const initialUsername = this.username;
    const initialPassword = this.password;
    try {
      const password = await AppState.I.historyPassword(latest);
      if (revision !== this.historyRevision) return;
      if (this.server === initialServer) this.server = latest.server;
      if (this.username === initialUsername) this.username = latest.username;
      if (this.password === initialPassword) this.setPasswordText(password);
      if (!password && latest.alias) {
        promptAction.showToast({ message: '上次登录密码暂不可读取，请手动输入' });
      }
    } catch {
      if (revision === this.historyRevision) {
        promptAction.showToast({ message: '上次登录密码暂不可读取，请手动输入' });
      }
    }
  }

  private focusInput(id: string): void {
    this.getUIContext().getFocusController().requestFocus(id);
  }

  private setPasswordText(value: string): void {
    this.password = value;
    this.passwordController.deleteText();
    if (value) this.passwordController.addText(value);
    this.passwordController.caretPosition(value.length);
  }

  private handleEnterKey(event: KeyEvent, action: () => void): boolean {
    // 2054 和 2119 分别是标准键盘与数字键盘的 Enter，避免使用平台相关导入。
    if (event.keyCode !== 2054 && event.keyCode !== 2119) return false;
    if (event.type === KeyType.Down) action();
    return true;
  }

  private async doLogin(): Promise<void> {
    if (this.loading) return;
    const normalized = AppConfig.normalizeBaseUrl(this.server);
    if (!AppConfig.validBaseUrl(normalized)) {
      promptAction.showToast({ message: '请输入正确的 HTTP 或 HTTPS 服务器地址' });
      return;
    }
    this.loading = true;
    try {
      await AppConfig.setBaseUrl(getContext(this) as common.UIAbilityContext, normalized);
      this.defaults = {};
      try {
        const status = await Http.get<Record<string, Object>>(API.SETUP_STATUS);
        if (status?.['needs_setup'] === true) {
          this.defaults = (status['database_defaults'] ?? {}) as Record<string, Object>;
          this.showSetup = true;
          return;
        }
      } catch (e) {
        // 旧服务端没有初始化接口，继续尝试令牌登录。
        if (e instanceof HttpError && e.statusCode === -1) throw e;
      }
      if (!this.username.trim() || !this.password) {
        promptAction.showToast({ message: '请填写用户名和密码' });
        return;
      }
      await AppState.I.login(normalized, this.username.trim(), this.password);
      this.loginMessage = '';
      promptAction.showToast({ message: AppStorage.get<string>('credentialWarning') || '登录成功' });
      AppStorage.setOrCreate('forceLoginState', true);
    } catch (e) {
      if (e instanceof HttpError && /尚未初始化|需要初始化|未完成初始化/.test(e.detail)) {
        this.showSetup = true;
      } else {
        promptAction.showToast({ message: e instanceof HttpError ? e.detail : '登录失败，请检查服务器地址与账号' });
      }
    } finally {
      this.loading = false;
    }
  }

  private async applyHistory(h: LoginHistoryEntry): Promise<void> {
    this.lastLoginRestored = true;
    this.server = h.server;
    this.username = h.username;
    this.setPasswordText('');
    this.showHistory = false;
    const revision = ++this.historyRevision;
    try {
      const password = await AppState.I.historyPassword(h);
      if (revision === this.historyRevision && this.server === h.server && this.username === h.username) {
        this.setPasswordText(password);
        if (!password && h.alias) {
          promptAction.showToast({ message: '历史密码暂不可读取，请手动输入' });
        }
      }
    } catch {
      promptAction.showToast({ message: '历史密码暂不可读取，请手动输入' });
    }
  }

  private async forget(h: LoginHistoryEntry): Promise<void> {
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: '移除历史账号', message: `从本机移除 ${h.username}（${h.server}）的登录记录？`,
        buttons: [{ text: '取消', color: AppTheme.currentTextMuted }, { text: '移除', color: AppTheme.danger }]
      });
      if (result.index !== 1) return;
      await AppState.I.forgetHistory(h);
      if (this.server === h.server && this.username === h.username) this.password = '';
      this.refreshHistory();
    } catch {
      promptAction.showToast({ message: '未能移除历史账号，请重试' });
    }
  }

  @Builder
  private setupSheet() {
    SetupSheet({ defaults: this.defaults, close: () => this.showSetup = false,
      complete: (name: string, password: string) => {
        this.username = name;
        this.setPasswordText(password);
        this.showSetup = false;
        promptAction.showToast({ message: '初始化成功，请登录' });
      } })
  }

  build() {
    Column() {
      ForEach([this.themeRevision], (revision: number) => {
        this.loginContent()
      }, (revision: number) => String(revision))
    }.width('100%').height('100%')
  }

  @Builder
  private loginContent() {
    Scroll() {
      // 全局渐变背景
      Column() {
        Column().height(this.safeTop + 16)

        // Logo 与标题（光晕效果）
        Column() {
          Image($r('app.media.harvest_logo')).width(88).height(88).borderRadius(22)
            .accessibilityText('Harvest')

          Text('Harvest')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.currentTextPrimary)
            .maxLines(1).minFontSize(22).maxFontSize(30)
            .margin({ top: 16 })

          Text('PT 收割机 · ' + this.platformLabel)
            .fontSize(13)
            .fontColor(AppTheme.currentTextMuted)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 6 })
        }

        Column().height(24)

        // 登录表单卡片
        Column({ space: 14 }) {
          if (this.loginMessage) {
            Text(this.loginMessage).fontSize(13).fontColor(AppTheme.danger).width('100%')
          }
          // 服务器地址
          Column({ space: 6 }) {
            Text('服务器地址')
              .fontSize(12)
              .fontColor(AppTheme.currentTextMuted)
            TextInput({ placeholder: 'https://harvest.example.com', text: this.server })
              .id('harvest-login-server')
              .type(InputType.Normal)
              .enterKeyType(EnterKeyType.Next)
              .placeholderColor(AppTheme.currentTextMuted)
              .fontColor(AppTheme.currentTextPrimary)
              .width('100%')
              .height(44)
              .fontSize(14)
              .backgroundColor(AppTheme.currentSurface)
              .borderRadius(10)
              .border({ width: 0.5, color: AppTheme.currentBorder })
              .onFocus(() => SafeArea.onInputFocus()).onBlur(() => SafeArea.onInputBlur())
              .onSubmit(() => this.focusInput('harvest-login-username'))
              .onKeyEvent(event => this.handleEnterKey(event, () => this.focusInput('harvest-login-username')))
              .onChange(v => {
                if (v !== this.server) {
                  this.historyRevision++;
                  this.password = '';
                  this.server = v;
                }
              })
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          // 用户名
          Column({ space: 6 }) {
            Text('用户名')
              .fontSize(12)
              .fontColor(AppTheme.currentTextMuted)
            TextInput({ placeholder: '用户名', text: this.username })
              .id('harvest-login-username')
              .type(InputType.Normal)
              .enterKeyType(EnterKeyType.Next)
              .placeholderColor(AppTheme.currentTextMuted)
              .fontColor(AppTheme.currentTextPrimary)
              .width('100%')
              .height(44)
              .fontSize(14)
              .backgroundColor(AppTheme.currentSurface)
              .borderRadius(10)
              .border({ width: 0.5, color: AppTheme.currentBorder })
              .onFocus(() => SafeArea.onInputFocus()).onBlur(() => SafeArea.onInputBlur())
              .onSubmit(() => this.focusInput('harvest-login-password'))
              .onKeyEvent(event => this.handleEnterKey(event, () => this.focusInput('harvest-login-password')))
              .onChange(v => {
                if (v !== this.username) {
                  this.historyRevision++;
                  this.password = '';
                  this.username = v;
                }
              })
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          // 密码
          Column({ space: 6 }) {
            Text('密码')
              .fontSize(12)
              .fontColor(AppTheme.currentTextMuted)
            TextInput({ placeholder: '密码', text: this.password, controller: this.passwordController })
              .id('harvest-login-password')
              .type(InputType.Password)
              .enterKeyType(EnterKeyType.Done)
              .placeholderColor(AppTheme.currentTextMuted)
              .fontColor(AppTheme.currentTextPrimary)
              .width('100%')
              .height(44)
              .fontSize(14)
              .backgroundColor(AppTheme.currentSurface)
              .borderRadius(10)
              .border({ width: 0.5, color: AppTheme.currentBorder })
              .onFocus(() => SafeArea.onInputFocus()).onBlur(() => SafeArea.onInputBlur())
              .onSubmit(() => this.doLogin())
              .onKeyEvent(event => this.handleEnterKey(event, () => this.doLogin()))
              .onChange(v => {
                if (v !== this.password) this.historyRevision++;
                this.password = v;
              })
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          // 登录按钮（渐变发光）
          Button(this.loading ? '登录中…' : '登 录')
            .width('100%')
            .height(48)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .linearGradient({
              direction: GradientDirection.Right,
              colors: [['#38BDF8', 0], ['#0EA5E9', 0.5], ['#0284C7', 1]]
            })
            .shadow({ radius: 12, color: '#540EA5E9', offsetY: 4 })
            .margin({ top: 6 })
            .enabled(!this.loading)
            .opacity(this.loading ? 0.6 : 1)
            .onClick(() => this.doLogin())

          // 历史账号按钮
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
            Button('历史账号')
            .width('100%')
            .height(42)
            .fontSize(14)
            .fontColor(AppState.I.theme.dark ? AppTheme.accent : AppTheme.currentAccent)
            .backgroundColor(Color.Transparent)
            .border({ width: 0.5, color: AppTheme.tint(AppTheme.currentAccent, '33') })
            .onClick(() => {
              this.refreshHistory();
              this.showHistory = !this.showHistory;
            })
              .type(ButtonType.Normal)
              .borderRadius(AppTheme.radiusButton)
        }
        .width('90%')
        .constraintSize({ maxWidth: 480 })
        .padding(20)
        .borderRadius(16)
        .backgroundColor(AppTheme.currentCardBackground)
        .border({ width: 0.5, color: AppTheme.currentBorder })
        .shadow({ radius: 12, color: '#0A000000', offsetY: 4 })
        .enabled(!this.loading)

        // 历史账号列表
        if (this.showHistory) {
          Column({ space: 8 }) {
            if (this.historyList.length === 0) {
              EmptyView('暂无历史登录记录')
            } else {
              ListRefresh({ refresh: async () => { this.refreshHistory(); } }) {
              List({ space: 8, scroller: this.listScroller }) {
                ForEach(this.historyList, (h: LoginHistoryEntry) => {
                  ListItem() {
                    Row({ space: 12 }) {
                      // 头像
                      Column() {
                        Text(h.username.substring(0, 1).toUpperCase())
                          .fontSize(14)
                          .fontWeight(FontWeight.Bold)
                          .fontColor('#FFFFFF')
                      }
                      .width(36)
                      .height(36)
                      .justifyContent(FlexAlign.Center)
                      .borderRadius(18)
                      .linearGradient({
                        direction: GradientDirection.RightBottom,
                        colors: [['#38BDF8', 0], ['#0EA5E9', 1]]
                      })

                      Column({ space: 2 }) {
                        Text(h.username)
                          .fontSize(14)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(AppTheme.currentTextPrimary)
                        Text(h.server)
                          .fontSize(11)
                          .fontColor(AppTheme.currentTextMuted)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      .onClick(() => this.applyHistory(h))

                      Button('移除').height(38).fontSize(13).fontColor(AppTheme.danger)
                        .backgroundColor(AppTheme.dangerLight).onClick(() => this.forget(h))
                        .type(ButtonType.Normal)
                        .borderRadius(AppTheme.radiusButton)
                        Text('使用')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(AppState.I.theme.dark ? AppTheme.accent : AppTheme.currentAccent)
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .borderRadius(8)
                        .backgroundColor(AppTheme.accentLight)
                        .onClick(() => this.applyHistory(h))
                    }
                    .width('100%')
                    .padding(AppTheme.spaceInner)
                    .borderRadius(12)
                    .backgroundColor(AppTheme.currentCardBackground)
                    .border({ width: 0.5, color: AppTheme.currentBorder })
                  }.swipeAction({ start: this.loginHistorySwipeStart(h), end: this.loginHistorySwipeEnd(h), edgeEffect: SwipeEdgeEffect.Spring })
                }, (h: LoginHistoryEntry) => `${h.server}|${h.username}`)
              }
              .height(200)
              }
            }
          }
          .width('100%')
          .padding({ left: 24, right: 24, top: 16 })
        }
      }
      .width('100%')
      .padding({ bottom: this.safeBottom + 24 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppTheme.currentBackground)
    .bindSheet(this.showSetup, this.setupSheet(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground, onDisappear: () => { this.showSetup = false; this.defaults = {}; }
    })
  }
}
