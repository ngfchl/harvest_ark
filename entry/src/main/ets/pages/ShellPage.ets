import { common } from '@kit.AbilityKit';
import { NoticeDelivery } from '../common/NoticeDelivery';
import { API } from '../common/Api';
import { Http } from '../common/Http';
import { AppConfig } from '../common/AppConfig';
import { NoticeItem } from '../model/Models';
import { ThemeSheet } from '../components/ThemeSheet';
import { GlassSurface } from '../components/GlassSurface';
import { MenuToggle } from '../components/MenuToggle';
import { ShellNavItem } from '../components/ShellNavItem';
import { confirmAction } from '../components/PageControls';
import { promptAction } from '@kit.ArkUI';
import { AccountAction, AccountEditor } from '../components/AccountEditor';
import { AppState } from '../state/AppState';
import { SafeArea } from '../common/SafeArea';
import { AppTheme } from '../common/AppTheme';
import { Logger } from '../common/Logger';
import { ScreenshotCapture, ScreenshotService } from '../common/Screenshot';
import { NewsPage } from './NewsPage';
import { SitesPage } from './SitesPage';
import { DashboardPage } from './DashboardPage';
import { DownloadsPage } from './DownloadsPage';
import { TasksPage } from './TasksPage';

/** 底部导航项定义 */
class NavItem {
  label: string;
  icon: Resource;

  constructor(label: string, icon: Resource) {
    this.label = label;
    this.icon = icon;
  }
}

/**
 * 主框架页：底部导航 + 内容区 + 顶部栏。
 * 对应 modules/shell/shell_page.dart 与 shell_bottom_navigation.dart。
 */
@Component
export struct ShellPage {
  @StorageLink('shellVisible') @Watch('visibilityChanged') visible: boolean = true;
  @StorageLink('appForeground') @Watch('visibilityChanged') appForeground: boolean = true;
  @StorageLink('safeAreaRevision') @Watch('safeAreaChanged') safeAreaRevision: number = 0;
  @State safeTop: number = SafeArea.topPadding;
  @State safeBottom: number = SafeArea.bottomPadding;
  @StorageLink('noticeUnread') unreadCount: number = 0;
  @StorageLink('rssEnabled') rssEnabled: boolean = false;
  @StorageLink('aiEnabled') aiEnabled: boolean = false;
  @StorageLink('superuser') @Watch('accessChanged') superuser: boolean = false;
  @StorageLink('adminAccess') adminAccess: boolean = false;
  @StorageLink('adminAccessError') adminAccessError: string = '';
  @StorageLink('authLicenseMessage') authLicenseMessage: string = '';
  @StorageLink('authLicenseState') authLicenseState: string = 'unknown';
  @StorageLink('tmdbEnabled') @Watch('accessChanged') tmdbEnabled: boolean = false;
  @StorageLink('doubanEnabled') @Watch('accessChanged') doubanEnabled: boolean = false;
  @State inviting: boolean = false;
  @State menu: boolean = false;
  @State theme: boolean = false;
  @State themeRadius: number = AppTheme.radiusCard;
  @State themeCardBackground: string = AppTheme.currentCardBackground;
  @State capturing: boolean = false;
  @StorageLink('privacyMode') privacy: boolean = false;
  @StorageLink('shellDrawerOpen') drawer: boolean = false;
  @StorageLink('platformName') platformName: string = '';
  @State visited: number[] = [];
  @State contentWidth: number = 360;
  @State navWidth: number = 0;
  @State selectedSlot: number = 2;
  @State searchPressed: boolean = false;
  @State sidebarVisible: boolean = true;
  private pollTimer: number = -1;
  @StorageLink('refreshMinutes') @Watch('scheduleRefresh') minutes: number = 10;
  @State refreshRevision: number = 0;
  private refreshTimer: number = -1;
  private lastRefresh: number = Date.now();
  private serial: number = 0;
  @StorageLink('shellTab') @Watch('tabChanged') currentIndex: number = 2; // 默认进入仪表盘
  private titles: string[] = ['资讯', '站点', '仪表', '下载', '任务'];
  private subtitles: string[] = [
    '跟踪最新动态与公告',
    '维护站点配置与状态',
    '查看关键运行指标',
    '管理下载器与传输任务',
    '处理自动化与后台任务'
  ];
  private navItems: NavItem[] = [
    new NavItem('资讯', $r('app.media.nav_news_mask')),
    new NavItem('站点', $r('app.media.nav_sites_mask')),
    new NavItem('仪表', $r('app.media.nav_dash_mask')),
    new NavItem('下载', $r('app.media.nav_download_mask')),
    new NavItem('任务', $r('app.media.nav_tasks_mask'))
  ];

  aboutToAppear(): void {
    this.accessChanged();
    this.tabChanged();
    this.visibilityChanged();
  }

  private accessChanged(): void {
    if (this.currentIndex === 0 && !this.tmdbEnabled && !this.doubanEnabled) this.currentIndex = 2;
    if (!this.superuser && this.currentIndex !== 0) this.currentIndex = 3;
  }

  private tabChanged(): void {
    if (!this.visited.includes(this.currentIndex)) this.visited = this.visited.concat(this.currentIndex);
    const slot = this.navSlot(this.currentIndex);
    if (this.navWidth > 0) {
      animateTo({ duration: 240, curve: Curve.EaseOut }, () => this.selectedSlot = slot);
    } else {
      this.selectedSlot = slot;
    }
  }

  private safeAreaChanged(): void {
    this.safeTop = SafeArea.topPadding;
    this.safeBottom = SafeArea.bottomPadding;
  }

  private navItemColor(index: number): string {
    return index === this.currentIndex ? AppTheme.navigationAccent : AppTheme.currentTextMuted;
  }

  private navVisible(index: number): boolean {
    return index === 0 ? (this.tmdbEnabled || this.doubanEnabled) : (this.superuser || index === 3);
  }

  private navItemCount(): number {
    let count = 0;
    for (let index = 0; index < this.navItems.length; index++) {
      if (this.navVisible(index)) count++;
    }
    return Math.max(1, count);
  }

  private navSlot(index: number): number {
    let slot = 0;
    for (let current = 0; current < index; current++) {
      if (this.navVisible(current)) slot++;
    }
    return slot;
  }

  private navLensWidth(): number {
    const itemWidth = (this.navWidth - 16) / this.navItemCount();
    return Math.max(0, Math.min(78, itemWidth - 6));
  }

  private navLensLeft(): number {
    const itemWidth = (this.navWidth - 16) / this.navItemCount();
    return 8 + this.selectedSlot * itemWidth + (itemWidth - this.navLensWidth()) / 2;
  }

  private updateNavWidth(width: number): void {
    if (width > 0 && Math.abs(this.navWidth - width) > 0.5) this.navWidth = width;
  }

  private setSearchPressed(value: boolean): void {
    animateTo({ duration: 160, curve: Curve.EaseOut }, () => this.searchPressed = value);
  }

  private wide(): boolean {
    return this.contentWidth >= 720;
  }

  private navigationOpen(): boolean {
    return this.wide() ? this.sidebarVisible : this.drawer;
  }

  private toggleNavigation(): void {
    animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
      if (this.wide()) this.sidebarVisible = !this.sidebarVisible;
      else this.drawer = !this.drawer;
    });
  }

  private onSizeChanged(width: number): void {
    if (width <= 0) return;
    if (width >= 720 && this.contentWidth < 720) this.drawer = false;
    this.contentWidth = width;
  }

  private switchTab(index: number): void {
    if (index === 0 && !this.tmdbEnabled && !this.doubanEnabled) return;
    if (index !== 0 && index !== 3 && !this.superuser) return;
    this.drawer = false;
    this.currentIndex = index;
  }

  aboutToDisappear(): void {
    this.drawer = false;
    this.stopPolling();
  }

  private stopPolling(): void {
    this.serial++;
    clearTimeout(this.refreshTimer);
    if (this.pollTimer >= 0) clearTimeout(this.pollTimer);
    this.pollTimer = -1;
  }

  private visibilityChanged(): void {
    if (!this.visible || !this.appForeground) this.setSearchPressed(false);
    this.stopPolling();
    this.scheduleRefresh();
    if (this.visible && this.appForeground) this.checkNotices(this.serial);
  }

  private scheduleRefresh(): void {
    clearTimeout(this.refreshTimer);
    if (!this.visible || !this.appForeground) return;
    const interval = this.minutes * 60000;
    const delay = Math.max(0, this.lastRefresh + interval - Date.now());
    this.refreshTimer = setTimeout(() => {
      if (!this.visible || !this.appForeground || !AppState.I.auth.loggedIn) return;
      this.lastRefresh = Date.now();
      this.refreshRevision++;
      AppState.I.getUser();
      this.scheduleRefresh();
    }, delay);
  }

  private async checkNotices(serial: number): Promise<void> {
    try {
      const raw = await Http.get<Object>(API.NOTICE_HISTORY);
      if (serial !== this.serial) return;
      const notices = NoticeItem.extract(raw);
      this.unreadCount = notices.filter(n => !n.read).length;
      NoticeDelivery.sync(notices).catch(() => {});
      AppState.I.unreadNoticeCount = this.unreadCount;
    } catch {
      // 断网保留上一次未读数。
    }
    if (serial === this.serial) this.pollTimer = setTimeout(() => this.checkNotices(serial), 60000);
  }

  private async doLogout(switching: boolean): Promise<void> {
    if (!switching && !await confirmAction(this.getUIContext(), '退出登录', '确定退出当前账号？')) return;
    this.stopPolling();
    this.menu = false;
    this.drawer = false;
    AppStorage.setOrCreate('chooseAccount', switching);
    await AppState.I.logout();
  }

  private async capturePage(): Promise<void> {
    if (this.capturing) return;
    const context = this.getUIContext();
    const abilityContext = getContext(this) as common.UIAbilityContext;
    const target = ScreenshotService.target(this.currentIndex);
    if (!target) {
      context.getPromptAction().showToast({ message: '当前页面尚未准备完成' });
      return;
    }
    this.menu = false;
    this.capturing = true;
    const session = AppState.I.sessionRevision;
    const wasPrivacy = AppStorage.get<boolean>('privacyMode') === true;
    let capture: ScreenshotCapture | null = null;
    try {
      if (!wasPrivacy) AppStorage.setOrCreate('privacyMode', true);
      await new Promise<void>(resolve => setTimeout(resolve, 350));
      Logger.info('开始生成当前页面长截图');
      capture = await ScreenshotService.capture(context, target, AppTheme.currentBackground);
      if (session !== AppState.I.sessionRevision) throw new Error('账号已切换，请重新截图');
      const saved = await ScreenshotService.save(abilityContext, capture);
      if (!saved) return;
      if (session !== AppState.I.sessionRevision) throw new Error('账号已切换，请重新截图');
      if (await confirmAction(context, '长截图已保存', '是否打开系统分享面板？')) {
        await ScreenshotService.share(abilityContext, saved);
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : '长截图失败，请重试';
      Logger.error('长截图失败：' + message);
      context.getPromptAction().showToast({ message: message });
    } finally {
      AppStorage.setOrCreate('privacyMode', wasPrivacy);
      capture?.bitmap.release();
      this.capturing = false;
    }
  }

  private open(page: string): void {
    const managementPages = ['OptionPage', 'UpdatePage', 'LogPage', 'RssPage', 'AiPage', 'SiteTimelinePage'];
    if (managementPages.includes(page) && !this.superuser) {
      promptAction.showToast({ message: '当前账号无管理权限' });
      return;
    }
    this.menu = false;
    this.drawer = false;
    this.getUIContext().getRouter().pushUrl({ url: 'pages/' + page });
  }

  private openAccounts(admin: boolean): void {
    if (!this.superuser) {
      promptAction.showToast({ message: '当前账号无管理权限' });
      return;
    }
    if (admin && !this.adminAccess) {
      promptAction.showToast({ message: this.adminAccessError || '当前账号无授权管理权限' });
      return;
    }
    this.menu = false;
    this.drawer = false;
    this.getUIContext().getRouter().pushUrl({ url: 'pages/AccountsPage',
      params: { 'admin': admin } as Record<string, Object> });
  }

  private licenseColor(): string {
    return this.authLicenseState === 'expired' || this.authLicenseState === 'error' ? AppTheme.danger : AppTheme.currentTextMuted;
  }

  @Builder
  private inviteEditor() {
    AccountEditor({ mode: AccountAction.Invite, close: () => this.inviting = false, saved: () => this.inviting = false })
  }

  @Builder
  private menuItem(title: string, action: () => void, danger: boolean = false) {
    Row() {
      Text(title).fontSize(16).fontColor(danger ? AppTheme.danger : AppTheme.currentTextPrimary).layoutWeight(1)
      Text('›').fontSize(22).fontColor(AppTheme.currentTextMuted)
    }.height(50).width('100%').onClick(action)
  }

  @Builder
  private accountMenu() {
    Scroll() {
      Column() {
        Text(AppState.I.auth.user?.username || '用户').fontSize(21).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
        Text(AppConfig.baseUrl).fontSize(13).fontColor(AppTheme.currentTextMuted).margin({ top: 4 })
        Text(this.authLicenseMessage || '授权状态未获取').fontSize(12).fontColor(this.licenseColor()).margin({ top: 4, bottom: 8 })
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          .onClick(() => {
            if (this.authLicenseState === 'error') AppState.I.checkAdminAccess();
          })
        Divider().color(AppTheme.currentBorder)
        if (this.superuser) {
          this.menuItem('用户中心', () => this.openAccounts(false))
          if (this.adminAccess) {
            this.menuItem('授权管理', () => this.openAccounts(true))
          }
          this.menuItem('邀请用户', () => { this.menu = false; this.inviting = true; })
          Divider().color(AppTheme.currentBorder)
          this.menuItem('设置中心', () => this.open('OptionPage'))
          this.menuItem('程序更新', () => this.open('UpdatePage'))
        }
        this.menuItem('主题设置', () => { this.menu = false; this.themeRadius = AppTheme.radiusCard; this.themeCardBackground = AppTheme.currentCardBackground; this.theme = true; })
        this.menuItem(this.capturing ? '正在生成长截图…' : '长截图分享', () => this.capturePage())
        if (this.superuser && this.rssEnabled) {
          this.menuItem('RSS 订阅', () => this.open('RssPage'))
        }
        if (this.superuser && this.aiEnabled) {
          this.menuItem('AI 管理', () => this.open('AiPage'))
        }
        if (this.superuser) {
          this.menuItem('日志中心', () => this.open('LogPage'))
        }
        Divider().color(AppTheme.currentBorder)
        this.menuItem('切换账号', () => this.doLogout(true))
        this.menuItem('退出登录', () => this.doLogout(false), true)
      }.alignItems(HorizontalAlign.Start).width('100%')
      .padding({ left: 24, right: 24, top: 10, bottom: SafeArea.bottomPadding + 8 })
    }.width('100%').align(Alignment.Top).backgroundColor(AppTheme.currentCardBackground)
  }

  @Builder
  private drawerContent() {
    Scroll() {
      Column({ space: 4 }) {
        Row() {
          Text(AppState.I.auth.user?.username || '用户').fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
          MenuToggle({ open: true, action: () => this.toggleNavigation() })
        }.width('100%')
        Text(AppConfig.baseUrl).fontSize(12).fontColor(AppTheme.currentTextMuted)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.authLicenseMessage || '授权状态未获取').fontSize(12).fontColor(this.licenseColor()).margin({ top: 4 })
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          .onClick(() => {
            if (this.authLicenseState === 'error') AppState.I.checkAdminAccess();
          })
        Divider().color(AppTheme.currentBorder)
        ForEach(this.navItems, (item: NavItem, index: number) => {
          if (index === 0 ? (this.tmdbEnabled || this.doubanEnabled) : this.superuser || index === 3) {
            Row({ space: 12 }) {
              Image(item.icon).width(22).height(22).colorFilter(AppTheme.iconColorFilter(this.navItemColor(index)))
              Text(item.label).fontSize(16).fontColor(this.navItemColor(index)).layoutWeight(1)
            }.height(48).padding({ left: 12, right: 8 }).borderRadius(AppTheme.radiusButton)
              .backgroundColor(this.currentIndex === index ? AppTheme.accentLight : Color.Transparent)
              .onClick(() => this.switchTab(index))
          }
        }, (item: NavItem) => item.label)
        this.menuItem('全局搜索', () => this.open('SearchPage'))
        this.menuItem('通知历史', () => this.open('NoticePage'))
        if (this.superuser) {
          this.menuItem('站点动态', () => this.open('SiteTimelinePage'))
          this.menuItem('设置中心', () => this.open('OptionPage'))
          this.menuItem('程序更新', () => this.open('UpdatePage'))
          this.menuItem('日志中心', () => this.open('LogPage'))
          this.menuItem('用户中心', () => this.openAccounts(false))
          if (this.adminAccess) this.menuItem('授权管理', () => this.openAccounts(true))
          if (this.rssEnabled) this.menuItem('RSS 订阅', () => this.open('RssPage'))
          if (this.aiEnabled) this.menuItem('AI 管理', () => this.open('AiPage'))
        }
        this.menuItem('主题设置', () => { this.drawer = false; this.theme = true; })
        Divider().color(AppTheme.currentBorder)
        this.menuItem('切换账号', () => this.doLogout(true))
        this.menuItem('退出登录', () => this.doLogout(false), true)
      }.padding({ left: 14, right: 14, top: this.safeTop + 8, bottom: this.safeBottom + 8 })
        .alignItems(HorizontalAlign.Start).width('100%')
    }.constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).width('100%').align(Alignment.Top).backgroundColor(AppTheme.currentCardBackground)
  }

  @Builder
  private themeEditor() {
    ThemeSheet({ close: () => this.theme = false, appearanceChanged: (radius, background) => {
      this.themeRadius = radius;
      this.themeCardBackground = background;
    } })
  }

  @Builder
  private toolbarButton(icon: Resource, label: string, page: string) {
    Button() {
      Image(icon).width(22).height(22).colorFilter(AppTheme.iconColorFilter(AppTheme.currentTextSecondary))
    }.width(44).height(44).type(ButtonType.Circle).backgroundColor(Color.Transparent)
    .accessibilityText(label).onClick(() => this.open(page))
      }

  build() {
    Row() {
      if (this.wide() && this.sidebarVisible) {
        Column() {
          this.drawerContent()
        }.width(244).height('100%')
          .border({ width: { right: 1 }, color: AppTheme.currentBorder })
      }
      Stack({ alignContent: Alignment.Bottom }) {
      // 全局渐变背景
      Column() {
        // 顶部栏
        Row() {
          MenuToggle({ open: this.navigationOpen(), action: () => this.toggleNavigation() })
          Column() {
            Text(this.titles[this.currentIndex])
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppTheme.currentTextPrimary)
            Text(this.subtitles[this.currentIndex])
              .fontSize(12).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontColor(AppTheme.currentTextMuted)
              .margin({ top: 3 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // 通知按钮（带红点）
          Stack({ alignContent: Alignment.TopEnd }) {
            Button({ type: ButtonType.Normal }) {
              Stack({ alignContent: Alignment.TopEnd }) {
                Image($r('app.media.nav_notice'))
                  .width(22)
                  .height(22)
                  .colorFilter(AppTheme.iconColorFilter(AppTheme.currentTextSecondary))
                if (this.unreadCount > 0) {
                  Text(this.unreadCount > 99 ? '99+' : `${this.unreadCount}`)
                    .fontSize(8)
                    .fontColor('#FFFFFF')
                    .fontWeight(FontWeight.Bold)
                    .height(14)
                    .constraintSize({ minWidth: 14 })
                    .textAlign(TextAlign.Center)
                    .linearGradient({
                      direction: GradientDirection.RightBottom,
                      colors: [['#FB7185', 0], ['#E11D48', 1]]
                    })
                    .borderRadius(7)
                    .padding({ left: 3, right: 3 })
                    .position({ x: 14, y: -3 })
                }
              }
              .width(24)
              .height(24)
            }
            .width(44)
            .height(44)
            .padding(0)
            .backgroundColor(Color.Transparent)
            .accessibilityText(this.unreadCount > 0 ? `通知历史，${this.unreadCount} 条未读` : '通知历史')
            .onClick(() => this.open('NoticePage'))
            .borderRadius(AppTheme.radiusButton)
            }

          if (this.wide()) {
            this.toolbarButton($r('app.media.nav_search_mask'), '搜索', 'SearchPage')
          }
          if (this.superuser) {
            this.toolbarButton($r('app.media.nav_settings'), '设置中心', 'OptionPage')
          }
          Button((AppState.I.auth.user?.username || '用').slice(0, 1).toUpperCase())
            .width(40).height(40).type(ButtonType.Circle).fontSize(16).fontWeight(FontWeight.Bold)
            .fontColor(Color.White).backgroundColor(AppTheme.currentAccent).margin({ left: 6 })
            .accessibilityText('账号菜单').onClick(() => this.menu = true)
            }
        .bindSheet(this.menu, this.accountMenu(), { radius: AppTheme.sheetRadius,
          height: SheetSize.FIT_CONTENT, showClose: true, backgroundColor: AppTheme.currentCardBackground,
          onDisappear: () => this.menu = false
        })
        .width('100%')
        .padding({ left: 6, right: 12, top: this.safeTop, bottom: 10 })

        // 首次访问才创建页面，保留已访问页的滚动和表单状态。
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.visited.includes(0) && (this.tmdbEnabled || this.doubanEnabled)) {
            Column() { NewsPage() }.width('100%').height('100%')
              .visibility(this.currentIndex === 0 ? Visibility.Visible : Visibility.None)
          }
          if (this.visited.includes(1) && this.superuser) {
            Column() { SitesPage({ refreshRevision: this.refreshRevision }) }.width('100%').height('100%')
              .visibility(this.currentIndex === 1 ? Visibility.Visible : Visibility.None)
          }
          if (this.visited.includes(2) && this.superuser) {
            Column() { DashboardPage({ refreshRevision: this.refreshRevision }) }.width('100%').height('100%')
              .visibility(this.currentIndex === 2 ? Visibility.Visible : Visibility.None)
          }
          if (this.visited.includes(3)) {
            Column() {
              DownloadsPage({ refreshRevision: this.refreshRevision, privacy: this.privacy, capturing: this.capturing,
                active: this.currentIndex === 3 && this.visible && this.appForeground })
            }.width('100%').height('100%').visibility(this.currentIndex === 3 ? Visibility.Visible : Visibility.None)
          }
          if (this.visited.includes(4) && this.superuser) {
            Column() { TasksPage({ refreshRevision: this.refreshRevision }) }.width('100%').height('100%')
              .visibility(this.currentIndex === 4 ? Visibility.Visible : Visibility.None)
          }
        }
        .layoutWeight(1)
        .width('100%')
        .bindSheet(this.inviting, this.inviteEditor(), { radius: AppTheme.sheetRadius,
          height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground,
          onDisappear: () => this.inviting = false
        })
      }
      .width('100%')
      .height('100%')
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: [[AppTheme.currentBackground, 0], [AppTheme.currentSurface, 1]]
      })

      // 底部导航栏（悬浮玻璃态风格）
      if (!this.wide()) {
        this.bottomControls()
      }
      if (this.platformName !== 'Apple' && !this.wide() && !this.drawer) {
        Row().width(32).height('75%').position({ x: 0, y: '12%' })
          .backgroundColor('#01000000').hitTestBehavior(HitTestMode.Block)
          .gesture(PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 20 })
            .onActionEnd(event => { if (event.offsetX > 24) this.drawer = true; }))
      }
      if (!this.wide() && this.drawer) {
        Row() {
          Column() {
            this.drawerContent()
          }.width(Math.min(292, this.contentWidth * 0.78)).height('100%')
            .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 20 })
              .onActionEnd(event => { if (event.offsetX < -24) this.drawer = false; }))
          Column().layoutWeight(1).height('100%').backgroundColor('#66000000')
            .onClick(() => this.drawer = false)
        }.width('100%').height('100%').position({ x: 0, y: 0 })
      }
      }.layoutWeight(1).height('100%')
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_, area) => this.onSizeChanged(Number(area.width)))
    .keyboardShortcut('f', [ModifierKey.CTRL], () => this.open('SearchPage'))
    .keyboardShortcut('1', [ModifierKey.ALT], () => this.switchTab(0))
    .keyboardShortcut('2', [ModifierKey.ALT], () => this.switchTab(1))
    .keyboardShortcut('3', [ModifierKey.ALT], () => this.switchTab(2))
    .keyboardShortcut('4', [ModifierKey.ALT], () => this.switchTab(3))
    .keyboardShortcut('5', [ModifierKey.ALT], () => this.switchTab(4))
    .keyboardShortcut('m', [ModifierKey.CTRL], () => this.toggleNavigation())
    .bindSheet(this.theme, this.themeEditor(), { radius: AppTheme.sheetRadiusFor(this.themeRadius),
      height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: this.themeCardBackground, onDisappear: () => {
        this.theme = false;
        this.themeRadius = AppTheme.radiusCard;
        this.themeCardBackground = AppTheme.currentCardBackground;
      }
    })
  }

  @Builder
  private bottomControls() {
    Row({ space: 12 }) {
      this.bottomNavBar()
      this.bottomSearchButton()
    }
    .width('100%')
    .constraintSize({ maxWidth: 720 })
    .padding({ left: 12, right: 12, bottom: 8 + this.safeBottom })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private searchIcon() {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.nav_search_mask'))
        .width(23)
        .height(23)
        .objectFit(ImageFit.Contain)
        .colorFilter(AppTheme.iconColorFilter(AppTheme.navigationAccent))
        .scale({ x: this.searchPressed ? 1.08 : 1, y: this.searchPressed ? 1.08 : 1 })
        .animation({ duration: 160, curve: Curve.EaseOut })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private searchButtonFace() {
    GlassSurface({
      cornerRadius: AppTheme.radiusCard,
      highlightInset: 7,
      pressed: this.searchPressed,
      body: () => {
        this.searchIcon()
      }
    })
  }

  @Builder
  private bottomSearchButton() {
    Button({ type: ButtonType.Normal }) {
      this.searchButtonFace()
    }
    .width(58)
    .height(58)
    .clip(true)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .scale({ x: this.searchPressed ? 1.025 : 1, y: this.searchPressed ? 1.025 : 1 })
    .accessibilityText('搜索')
    .accessibilityDescription('打开全局搜索')
    .focusable(true)
    .focusOnTouch(false)
    .onTouch(event => {
      if (event.type === TouchType.Down) this.setSearchPressed(true);
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.setSearchPressed(false);
    })
    .onClick(() => this.open('SearchPage'))
    .borderRadius(AppTheme.radiusButton)
  }

  @Builder
  private navSelectionLens() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
    .borderRadius(AppTheme.radiusButton)
        .clip(true)
        .linearGradient({
          angle: 125,
          colors: [
            [AppState.I.theme.dark ? '#2EFFFFFF' : '#A8FFFFFF', 0],
            [AppTheme.tint(AppTheme.navigationAccent, AppState.I.theme.dark ? '16' : '14'), 0.5],
            [AppTheme.tint(AppTheme.navigationAccent, AppState.I.theme.dark ? '28' : '20'), 1]
          ]
        })
        .border({ width: 0.8, color: AppTheme.tint(AppTheme.navigationAccent, AppState.I.theme.dark ? '48' : '38') })
      Column()
        .width('66%')
        .height(1)
        .borderRadius(1)
        .backgroundColor(AppTheme.navigationGlassHighlight)
        .margin({ top: 3 })
    }
    .width(this.navLensWidth())
    .height(44)
    .borderRadius(AppTheme.radiusButton)
    .clip(true)
    .position({ x: this.navLensLeft(), y: 7 })
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private navItemsRow() {
    Stack({ alignContent: Alignment.Center }) {
      this.navSelectionLens()
      Row({ space: 0 }) {
        ForEach(this.navItems, (item: NavItem, index: number) => {
          if (this.navVisible(index)) {
            ShellNavItem({
              label: item.label,
              icon: item.icon,
              selected: index === this.currentIndex,
              accent: AppTheme.navigationAccent,
              action: () => this.switchTab(index)
            })
          }
        }, (item: NavItem) => item.label)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 8, right: 8 })
    }
    .width('100%')
    .height('100%')
    .onAreaChange((oldValue: Area, area: Area) => this.updateNavWidth(Number(area.width)))
  }

  @Builder
  private bottomNavBar() {
    Column() {
      GlassSurface({
        cornerRadius: AppTheme.radiusCard,
        highlightInset: 5,
        body: () => {
          this.navItemsRow()
        }
      })
    }
    .layoutWeight(1)
    .height(58)
  }
}
