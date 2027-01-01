import { SiteBatchSheet } from '../components/SiteBatchSheet';
import { SiteTemplateSheet } from '../components/SiteTemplateSheet';
import { ListSource } from '../common/ListSource';
import { maskedName } from '../model/Dashboard';
import { SITE_STYLES, SiteMetrics } from '../components/SiteMetrics';
import { CrossPlatform } from '../common/CrossPlatform';
import { SiteLevelPopover } from '../components/SiteLevelPopover';
import { Prefs } from '../common/Prefs';
import { CompactIconButton } from '../components/CompactIconButton';
import { SiteBadge } from '../components/SiteBadge';
import { ImportTools } from '../components/ImportTools';
import { promptAction, LengthMetrics, SymbolGlyphModifier } from '@kit.ArkUI';
import { AppState } from '../state/AppState';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { SiteInfo } from '../model/Models';
import { SiteConfig, BrowseTarget, browserOrigin } from '../model/SiteConfig';
import { SiteFilter, AVAILABILITY, CONDITIONS, SORTS } from '../model/SiteFilter';
import { SiteFilterSheet } from '../components/SiteFilterSheet';
import { AppTheme } from '../common/AppTheme';
import { EmptyView, ErrorView, LoadingView } from '../components/Widgets';
import { SiteEditor } from '../components/SiteEditor';
import { confirmAction, ActionLink, MoreIconButton } from '../components/PageControls';
import { SafeArea } from '../common/SafeArea';
import { SiteDetailSheet } from './SiteDetailPage';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';
import { ScreenshotService, ScreenshotTarget } from '../common/Screenshot';

/**
 * 站点页：PT 站点列表、状态、签到与辅种操作，支持站点详情。
 * 对应 modules/site/site_page.dart 与 site_card.dart（样式1布局）。
 */
@Component
export struct SitesPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @StorageLink('shellTab') shellTab: number = 2;
  @Prop @Watch('autoRefresh') refreshRevision: number = 0;
  @State sites: SiteInfo[] = [];
  @State refreshingSites: number[] = [];
  @State signingSites: number[] = [];
  @State loading: boolean = true;
  @State error: string = '';
  @State searchText: string = '';
  @State filter: SiteFilter = new SiteFilter();
  @State batch: number = 0;
  @State generating: boolean = false;
  @State tools: boolean = false;
  @State actionsMenuVisible: boolean = false;
  @State showFilter: boolean = false;
  @State filtered: SiteInfo[] = [];
  @State configFailed: boolean = false;
  @State levelVisible: boolean = false;
  @State levelSite: SiteInfo = new SiteInfo();
  @State levelConfig: SiteConfig = new SiteConfig({});
  private configs: SiteConfig[] = [];
  private configMap: Map<string, SiteConfig> = new Map();
  private targets: BrowseTarget[] = [];
  private searchTimer: number = -1;
  private disposed: boolean = false;
  private sessionRevision: number = AppState.I.sessionRevision;
  private static cachedConfigs: SiteConfig[] = [];
  private static configSession: number = -1;
  // 站点编辑表单
  @State showEditSheet: boolean = false;
  private editTarget: SiteInfo | null = null;
  private detailChanged: boolean = false;
  private revision: number = 0;
  // 模块级缓存：切页重建组件时秒显上次数据，仅静默刷新
  static cachedSites: SiteInfo[] = [];
  static cacheSession: number = -1;
  private source: ListSource<SiteInfo> = new ListSource<SiteInfo>();
  private scroller: ListScroller = new ListScroller();
  private screenshotTarget: ScreenshotTarget = new ScreenshotTarget('harvest-sites-content', this.scroller);
  @State variant: number = 0;
  @StorageLink('privacyMode') @Watch('refilter') privacy: boolean = false;
  // 站点详情半模态弹层
  @State showDetailSheet: boolean = false;
  @State detailSiteId: number = -1;
  @State detailSiteName: string = '';
  // 站点操作底部菜单
  @State menuVisible: boolean = false;
  @State menuSite: SiteInfo | null = null;

  aboutToAppear(): void {
    ScreenshotService.register(1, this.screenshotTarget);
    Http.addSessionCleanup(SitesPage.clearCache);
    this.init();
  }

  private static clearCache(): void {
    SitesPage.cachedSites = [];
    SitesPage.cachedConfigs = [];
    SitesPage.cacheSession = -1;
    SitesPage.configSession = -1;
  }

  private async init(): Promise<void> {
    const variant = Number(await Prefs.getString('site_card_style'));
    if (this.disposed || this.sessionRevision !== AppState.I.sessionRevision) return;
    this.variant = Number.isInteger(variant) && variant >= 0 && variant < SITE_STYLES.length ? variant : 0;
    this.filter = SiteFilter.restore(await Prefs.getJson<Record<string, Object>>('site_filter'));
    if (this.disposed || this.sessionRevision !== AppState.I.sessionRevision) return;
    if (SitesPage.configSession === AppState.I.sessionRevision) this.indexConfigs(SitesPage.cachedConfigs);
    if (SitesPage.cacheSession === AppState.I.sessionRevision) {
      this.sites = SitesPage.cachedSites;
      this.refilter();
      this.loading = false;
    }
    this.load();
  }

  aboutToDisappear(): void {
    this.actionsMenuVisible = false;
    ScreenshotService.unregister(1, this.screenshotTarget);
    this.disposed = true;
    this.revision++;
    clearTimeout(this.searchTimer);
  }

  private autoRefresh(): void {
    if (this.shellTab !== 1) return;
    if (!this.loading && !this.tools && !this.actionsMenuVisible && !this.batch && !this.generating &&
      !this.showFilter && !this.showEditSheet && !this.menuVisible && !this.showDetailSheet && !this.levelVisible) {
      this.load(false);
    }
  }

  private indexConfigs(configs: SiteConfig[]): void {
    this.configs = configs;
    this.configMap.clear();
    configs.forEach(config => {
      if (!this.configMap.has(config.name)) this.configMap.set(config.name, config);
    });
  }

  private async loadConfigs(serial: number): Promise<void> {
    try {
      const raw = await Http.get<Record<string, Object>[]>(API.WEBSITE_LIST);
      if (this.revision !== serial || this.sessionRevision !== AppState.I.sessionRevision) return;
      if (!Array.isArray(raw)) throw new Error('站点配置格式异常');
      const configs = raw.filter(row => !!row && typeof row === 'object').map(row => new SiteConfig(row));
      this.indexConfigs(configs);
      SitesPage.cachedConfigs = configs;
      SitesPage.configSession = AppState.I.sessionRevision;
      this.configFailed = false;
      this.refilter();
    } catch {
      if (this.revision === serial) this.configFailed = true;
    }
  }

  private detailConfig(): SiteConfig | undefined {
    const site = this.sites.find(item => item.id === this.detailSiteId);
    return site ? SiteConfig.forBrowser(site, this.configs) : this.configMap.get(this.detailSiteName);
  }

  private canSign(site: SiteInfo): boolean {
    const config = SiteConfig.forBrowser(site, this.configs);
    return site.isSign && (!config || config.signIn);
  }

  private async load(cached: boolean = true): Promise<void> {
    const serial = ++this.revision;
    if (!this.configs.length || !cached) this.loadConfigs(serial);
    // 静默刷新：已有数据（含模块缓存）时不闪 loading
    const silent = this.sites.length > 0;
    if (!silent) {
      this.loading = true;
    }
    this.error = '';
    try {
      const raw = await Http.get<Object>(API.MYSITE_LIST, { 'cached': String(cached) });
      if (this.revision !== serial || this.sessionRevision !== AppState.I.sessionRevision) return;
      this.sites = this.parseList(raw);
      this.refilter();
      SitesPage.cachedSites = this.sites;
      SitesPage.cacheSession = AppState.I.sessionRevision;
    } catch (e) {
      if (serial !== this.revision) return;
      if (silent) promptAction.showToast({ message: '站点刷新失败，保留原列表' });
      if (!silent) {
        this.error = '站点列表加载失败';
      }
    } finally {
      if (serial === this.revision) {
        this.loading = false;
      }
    }
  }

  private parseList(raw: Object): SiteInfo[] {
    if (Array.isArray(raw)) {
      return (raw as Array<Record<string, Object>>).map(SiteInfo.fromJson);
    }
    const wrap = raw as Record<string, Object>;
    const list = wrap['data'] ?? wrap['results'];
    if (Array.isArray(list)) {
      return (list as Array<Record<string, Object>>).map(SiteInfo.fromJson);
    }
    return [];
  }

  private async siteToast(message: string): Promise<void> {
    if (this.disposed || this.sessionRevision !== AppState.I.sessionRevision) return;
    try {
      if (await CrossPlatform.showAndroidToast(message)) return;
    } catch {}
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch {}
  }

  private siteBusy(site: SiteInfo): boolean {
    return this.refreshingSites.includes(site.id) || this.signingSites.includes(site.id);
  }

  private async signIn(site: SiteInfo): Promise<void> {
    await this.runSiteAction(site, true);
  }

  private async refreshSite(site: SiteInfo): Promise<void> {
    await this.runSiteAction(site, false);
  }

  private async runSiteAction(site: SiteInfo, sign: boolean): Promise<void> {
    if (this.siteBusy(site)) return;
    const label = sign ? '签到' : '刷新';
    if (sign) this.signingSites = this.signingSites.concat(site.id);
    else this.refreshingSites = this.refreshingSites.concat(site.id);
    try {
      await Http.get<Object>(sign ? API.siteSignIn(site.id) : API.siteInfo(site.id));
      await this.siteToast(`${this.cardName(site)} ${label}成功`);
      if (!this.disposed && this.sessionRevision === AppState.I.sessionRevision) await this.load();
    } catch (error) {
      const detail = (error as Error).message;
      await this.siteToast(`${this.cardName(site)} ${label}失败${detail ? ' · ' + detail : ''}`);
    } finally {
      if (sign) this.signingSites = this.signingSites.filter(id => id !== site.id);
      else this.refreshingSites = this.refreshingSites.filter(id => id !== site.id);
    }
  }

  private refilter(): void {
    this.filtered = this.filter.apply(this.sites, this.configMap, this.searchText);
    this.source.replace(this.filtered);
  }

  private applyFilter(value: SiteFilter, reset: boolean): void {
    this.filter = value;
    if (reset) this.searchText = '';
    this.showFilter = false;
    this.refilter();
    Prefs.setJson('site_filter', value.preferences()).catch(() => {
      promptAction.showToast({ message: '筛选已生效，未能保存偏好' });
    });
  }

  private showLevel(site: SiteInfo): void {
    this.levelSite = site;
    this.levelConfig = SiteConfig.forBrowser(site, this.configs) ?? new SiteConfig({});
    this.levelVisible = true;
  }

  private levelLabel(site: SiteInfo): string {
    const config = SiteConfig.forBrowser(site, this.configs) ?? this.configMap.get(site.site);
    const current = site.levelName.trim();
    const label = config?.levels.find(level => level.matches(current))?.displayName() || current;
    const milestone = config?.milestone(site);
    return milestone ? label + ' · ' + milestone : label;
  }

  @Builder
  private filterSheet() {
    SiteFilterSheet({ sites: this.sites, configs: this.configs, initial: this.filter,
      close: () => this.showFilter = false, apply: (value, reset) => this.applyFilter(value, reset) })
  }

  @Builder
  private siteSwipeStart(site: SiteInfo) {
    ListSwipeAction('编辑', false, false, () => performSwipeAction(this.scroller, () => this.openEditSheet(site)))
  }

  @Builder
  private siteSwipeEnd(site: SiteInfo) {
    ListSwipeAction('刷新', false, false, () => performSwipeAction(this.scroller, () => this.refreshSite(site)))
  }

  private openEditSheet(site: SiteInfo | null): void {
    this.actionsMenuVisible = false;
    this.editTarget = site;
    this.showEditSheet = true;
  }

  private openSiteTools(): void {
    this.actionsMenuVisible = false;
    this.tools = true;
  }

  private openDetail(site: SiteInfo): void {
    this.detailChanged = false;
    this.detailSiteId = site.id;
    this.detailSiteName = site.site;
    this.showDetailSheet = true;
  }

  private async deleteSite(site: SiteInfo): Promise<void> {
    if (!await confirmAction(this.getUIContext(), '删除站点', `确定移除「${site.nickname || site.name}」及其站点配置？`, true)) return;
    try {
      await Http.delete<Object>(`${API.MYSITE_LIST}/${site.id}`);
      await this.load(false);
    } catch {
      promptAction.showToast({ message: '删除站点失败' });
    }
  }

  @Builder
  private levelPopover() {
    SiteLevelPopover({ site: this.levelSite, config: this.levelConfig, close: () => this.levelVisible = false })
  }

  build() {
    Stack() {
      if (this.loading) {
        LoadingView()
      } else if (this.error.length > 0) {
        Column({ space: 12 }) {
          ErrorView(this.error)
          Button('重试')
            .onClick(() => this.load())
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      } else {
        Column() {
          // 搜索与筛选栏
          Row({ space: 8 }) {
            TextInput({ placeholder: '名称、昵称或域名', text: this.searchText })
              .fontColor(AppTheme.currentTextPrimary)
              .placeholderColor(AppTheme.currentTextMuted)
              .placeholderFont({ size: 12 })
              .fontSize(13)
              .height(40)
              .layoutWeight(1)
              .backgroundColor(AppTheme.currentCardBackground)
              .borderRadius(10)
              .onChange((value: string) => {
                this.searchText = value;
                clearTimeout(this.searchTimer);
                this.searchTimer = setTimeout(() => this.refilter(), 250);
              })
            Button(this.filter.active() ? '已筛选' : '筛选')
              .fontSize(13)
              .height(40)
              .responseRegion(AppTheme.touchRegion(40))
              .width(this.filter.active() ? 76 : 62)
              .padding({ left: 8, right: 8 })
              .fontColor(this.filter.active() ? AppTheme.onAccent : AppTheme.currentAccent)
              .backgroundColor(this.filter.active() ? AppTheme.currentAccent : AppTheme.accentLight)
              .onClick(() => this.showFilter = true)
              .bindSheet(this.showFilter, this.filterSheet(), { radius: AppTheme.sheetRadius,
                height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground,
                onDisappear: () => this.showFilter = false
              })
              .type(ButtonType.Normal)
              .borderRadius(AppTheme.radiusButton)
              Button('更多')
              .fontSize(13)
              .height(40)
              .responseRegion(AppTheme.touchRegion(40))
              .width(62)
              .padding({ left: 8, right: 8 })
              .fontColor(AppTheme.currentAccent)
              .backgroundColor(AppTheme.accentLight)
              .accessibilityText('站点操作菜单')
              .onClick(() => this.actionsMenuVisible = !this.actionsMenuVisible)
              .bindMenu(this.actionsMenuVisible, this.siteActionsMenu(), {
                placement: Placement.BottomRight,
                backgroundColor: AppTheme.currentCardBackground,
                onDisappear: () => this.actionsMenuVisible = false
              })
              .bindSheet(this.tools, this.siteTools(), { radius: AppTheme.sheetRadius,
                height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground,
                onDisappear: () => this.tools = false
              })
                .type(ButtonType.Normal)
                .borderRadius(AppTheme.radiusButton)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8 })

          Row({ space: 8 }) {
            Text(`${AVAILABILITY[this.filter.availability]} ${this.filtered.length}/${this.sites.length} · ` +
              (this.filter.condition ? CONDITIONS[this.filter.condition] + ' · ' : '') +
              SORTS[this.filter.sort] + (this.filter.ascending ? ' ↑' : ' ↓'))
              .fontSize(12).fontColor(AppTheme.currentTextSecondary).layoutWeight(1)
            Text('刷新').fontColor(AppTheme.currentAccent).fontSize(13).padding(6)
              .responseRegion(AppTheme.touchRegion(26)).onClick(() => this.load(false))
            if (this.searchText || this.filter.active()) {
              Text('重置').fontColor(AppTheme.currentAccent).fontSize(13).padding(6)
                .onClick(() => this.applyFilter(new SiteFilter(), true))
            }
          }.width('100%').padding({ left: 16, right: 12, top: 6 })
          if (this.configFailed) {
            Text('站点配置加载失败，点击重试').fontSize(13).fontColor(AppTheme.danger).padding(8)
              .onClick(() => this.loadConfigs(this.revision))
          }
          if (!this.filtered.length) {
            ListRefresh({ refresh: () => this.load(false) }) {
              EmptyView(this.sites.length ? '未找到匹配的站点' : '暂无站点，点击右上角「＋ 更多」添加')
            }
          }
          ListRefresh({ refresh: () => this.load(false) }) {
          List({ space: 10, scroller: this.scroller }) {
            LazyForEach(this.source, (site: SiteInfo) => {
              ListItem() {
                this.siteCard(site)
              }.swipeAction({ start: this.siteSwipeStart(site), end: this.siteSwipeEnd(site), edgeEffect: SwipeEdgeEffect.Spring })
            }, (site: SiteInfo) => `${site.id}-${this.source.version}-${site.available}`)
          }
          .id('harvest-sites-content')
          .listDirection(Axis.Vertical)
          .scrollBar(BarState.Auto)
          .padding({ left: 12, right: 12, top: 8, bottom: SafeArea.bottomPadding + 80 })
          .width('100%')
          .height('100%')
          .bindSheet(this.menuVisible, this.siteMenuSheet(), { radius: AppTheme.sheetRadius,
            height: SheetSize.FIT_CONTENT, showClose: true,
            backgroundColor: AppTheme.currentCardBackground,
            dragBar: false,
            onDisappear: () => {
              this.menuVisible = false;
            }
          })
          }
        }
        .width('100%')
        .height('100%')
        .bindSheet(this.showDetailSheet, this.detailSheetBuilder(), { radius: AppTheme.sheetRadius,
          height: SheetSize.FIT_CONTENT, showClose: true,
          dragBar: false,
          onDisappear: () => {
            this.showDetailSheet = false;
            if (this.detailChanged) this.load(false);
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.showEditSheet || this.generating || this.batch !== 0, this.editFormSheet(), { radius: AppTheme.sheetRadius,
      showClose: false,
      height: SheetSize.FIT_CONTENT,
      dragBar: false,
      onDisappear: () => {
        this.showEditSheet = false;
        this.generating = false;
        this.batch = 0;
      }
    })
  }

  @Builder
  private generator() {
    SiteTemplateSheet({ configs: this.configs, close: () => this.generating = false,
      saved: () => this.loadConfigs(this.revision) })
  }

  private menuIcon(icon: Resource): SymbolGlyphModifier {
    const modifier = new SymbolGlyphModifier(icon);
    modifier.fontSize(16);
    modifier.fontColor([AppTheme.currentTextPrimary]);
    return modifier;
  }

  @Builder
  private siteActionsMenu() {
    Menu() {
      MenuItem({
        content: '添加站点',
        symbolStartIcon: this.menuIcon($r('sys.symbol.plus'))
      })
        .contentFont({ size: 14 })
        .contentFontColor(AppTheme.currentTextPrimary)
        .onClick(() => this.openEditSheet(null))
      MenuItem({
        content: '站点工具',
        symbolStartIcon: this.menuIcon($r('sys.symbol.gearshape'))
      })
        .contentFont({ size: 14 })
        .contentFontColor(AppTheme.currentTextPrimary)
        .onClick(() => this.openSiteTools())
    }
    .width(156)
    .backgroundColor(AppTheme.currentCardBackground)
    .borderRadius(AppTheme.radiusCard)
  }

  @Builder
  private siteTools() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Text('站点工具').fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
          ActionLink({ label: '完成', inline: true, action: () => this.tools = false })
        }.width('100%')
        Text('站点卡片样式').fontSize(14).fontColor(AppTheme.currentTextPrimary).width('100%')
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
          ForEach(SITE_STYLES, (label: string, index: number) => {
            ActionLink({ label: label, inline: true, selected: this.variant === index, action: () => {
              this.variant = index;
              this.refilter();
              Prefs.setString('site_card_style', String(index)).catch(() => {
                promptAction.showToast({ message: '样式仅本次生效' });
              });
            } })
          })
        }.width('100%')
        if (this.sites.length) {
          Row({ space: 10 }) {
            ActionLink({ label: '手动排序', grow: true, action: () => { this.tools = false; this.batch = 1; } }).layoutWeight(1).width('100%')
            ActionLink({ label: '批量操作', grow: true, action: () => { this.tools = false; this.batch = 2; } }).layoutWeight(1).width('100%')
          }
        }
        ActionLink({ label: '站点时间轴', action: () => {
          this.tools = false;
          this.getUIContext().getRouter().pushUrl({ url: 'pages/SiteTimelinePage' });
        } })
        ActionLink({ label: '生成站点配置', action: () => { this.tools = false; this.generating = true; } })
        ImportTools({ siteConfigs: true, imported: () => this.loadConfigs(this.revision) })
      }.width('100%').padding({ left: 16, right: 16, top: 8, bottom: SafeArea.bottomPadding + 12 })
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).align(Alignment.Top)
  }

  @Builder
  private editFormSheet() {
    if (this.batch) {
      SiteBatchSheet({ all: this.sites, filtered: this.filtered, sorting: this.batch === 1,
        close: () => this.batch = 0, refresh: sorted => {
          if (this.disposed || this.sessionRevision !== AppState.I.sessionRevision) return;
          if (sorted) {
            const filter = this.filter.copy();
            filter.sort = 18;
            filter.ascending = true;
            this.applyFilter(filter, false);
          }
          this.load(false);
        } })
    } else if (this.generating) {
      this.generator()
    } else {
      SiteEditor({ initial: this.editTarget, close: () => this.showEditSheet = false, saved: () => {
        this.showEditSheet = false;
        this.load(false);
      } })
    }
  }

  @Builder
  private detailSheetBuilder() {
    SiteDetailSheet({
      siteId: this.detailSiteId,
      siteName: this.detailSiteName,
      levels: this.detailConfig()?.levels ?? [],
        signConfigured: this.detailConfig()?.signIn ?? true,
      changed: () => this.detailChanged = true,
      onClose: () => {
        this.showDetailSheet = false;
      }
    })
  }

  private cardName(site: SiteInfo): string {
    const title = maskedName(site.site || site.name, this.privacy);
    return site.nickname && site.nickname !== site.site ? title + ' · ' + maskedName(site.nickname, this.privacy) : title;
  }

  @Builder
  private siteCard(site: SiteInfo) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        SiteBadge({ name: site.site, color: site.color,
          configLogo: SiteConfig.forBrowser(site, this.configs)?.logo ?? this.configMap.get(site.site)?.logo ?? '',
          siteUrl: site.mirror || site.url, privacy: this.privacy })
          .onClick(() => this.browseDefault(site))
        Column({ space: 3 }) {
          Text(this.cardName(site)).fontSize(this.variant === 3 ? 17 : 15).fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.currentTextPrimary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (site.latestStatusUpdatedAt) {
            Text('更新 ' + site.latestStatusUpdatedAt.replace('T', ' ').slice(0, 19)).fontSize(11)
              .fontColor(AppTheme.currentTextMuted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (!site.available) {
          Text('停用').fontSize(12).fontColor(AppTheme.currentTextMuted)
        }
        MoreIconButton({
          label: '站点操作',
          buttonSize: 44,
          buttonBackground: Color.Transparent,
          buttonForeground: AppTheme.currentTextPrimary,
          action: () => this.showSiteMenu(site)
        })
      }.width('100%').padding(this.variant === 3 ? 8 : 0).borderRadius(10)
      .backgroundColor(this.variant === 3 ? AppTheme.accentLight : Color.Transparent)
      Row({ space: 5 }) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
          space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(5) } }) {
          if (site.levelName) {
            Text(this.levelLabel(site)).fontSize(12).fontColor(AppTheme.currentAccent)
              .padding(5).borderRadius(6).backgroundColor(AppTheme.accentLight)
              .bindPopup(this.levelVisible && this.levelSite.id === site.id, {
                builder: this.levelPopover, placement: Placement.Bottom, popupColor: AppTheme.currentCardBackground,
                autoCancel: true, onStateChange: state => { if (!state.isVisible) this.levelVisible = false; }
              })
              .onClick(() => this.showLevel(site))
          }
          if (this.canSign(site)) {
            this.signBadge(site.signedToday)
          }
          if (site.mail > 0) {
            Text(`消息 ${site.mail}`).fontSize(12).fontColor(AppTheme.currentTextPrimary)
              .backgroundColor(AppTheme.warningLight).padding(5).borderRadius(6)
          }
          if (site.notice > 0) {
            Text(`公告 ${site.notice}`).fontSize(12).fontColor(AppTheme.currentTextPrimary)
              .backgroundColor(AppTheme.dangerLight).padding(5).borderRadius(6)
          }
        }.layoutWeight(1)
        CompactIconButton({ label: '刷新信息', symbol: $r('sys.symbol.arrow_clockwise'), buttonSize: 30,
          busy: this.refreshingSites.includes(site.id), disabled: this.signingSites.includes(site.id),
          action: () => this.refreshSite(site) })
        CompactIconButton({ label: '详情', symbol: $r('sys.symbol.info_circle'), buttonSize: 30,
          action: () => this.openDetail(site) })
        if (this.canSign(site) && !site.signedToday) {
          CompactIconButton({ label: '签到', symbol: $r('sys.symbol.checkmark_circle'), buttonSize: 30,
            busy: this.signingSites.includes(site.id), disabled: this.refreshingSites.includes(site.id),
            action: () => this.signIn(site) })
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      SiteMetrics({ site: site, variant: this.variant })
      if (!this.privacy && site.tags.length) {
        Text(site.tags.join('  ·  ')).fontSize(12).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(AppTheme.currentTextSecondary).width('100%')
      }
    }.width('100%').padding(12).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
    .onClick(() => this.openDetail(site))
    .gesture(LongPressGesture().onAction(() => this.showSiteMenu(site)))
  }

  /** 站点操作菜单：改为 bindSheet 底部菜单（1:1 对应 site_action_menu.dart） */
  private showSiteMenu(site: SiteInfo): void {
    this.menuSite = site;
    const config = SiteConfig.forBrowser(site, this.configs) ?? new SiteConfig({});
    this.targets = config.targets(site);
    this.menuVisible = true;
  }

  /** 辅种（带确认，1:1 对应原项目「确认执行辅种」对话框） */
  private repeatSite(site: SiteInfo): void {
    AlertDialog.show({
      title: '确认执行辅种',
      message: `确定对站点「${site.name}」执行辅种任务吗？`,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '执行',
        action: () => {
          Http.get<Object>(API.siteRepeat(site.id))
            .then(() => promptAction.showToast({ message: `${site.name} 辅种任务已执行` }))
            .catch(() => promptAction.showToast({ message: `${site.name} 辅种执行失败` }));
        }
      }
    });
  }

  /** 通用菜单行 */
  @Builder
  private menuRow(label: string, color: string, action: () => void) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor(color)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .onClick(() => {
      this.menuVisible = false;
      action();
    })
  }

  /** 站点菜单 sheet 内容 */
  @Builder
  private siteMenuSheet() {
    Scroll() {
      Column({ space: 2 }) {
        Text(this.menuSite !== null ? this.cardName(this.menuSite) : '')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextMuted)
          .padding({ left: 16, top: 14, bottom: 6 })
          .width('100%')
        this.menuRow('查看详情', AppTheme.currentTextPrimary, () => this.openDetail(this.menuSite!))
        this.menuRow('刷新', AppTheme.currentTextPrimary, () => this.refreshSite(this.menuSite!))
        if (this.menuSite !== null && this.canSign(this.menuSite) && !this.menuSite.signedToday) {
          this.menuRow('签到', AppTheme.currentAccent, () => this.signIn(this.menuSite!))
        }
        this.menuRow('辅种', AppTheme.currentTextPrimary, () => this.repeatSite(this.menuSite!))
        this.menuRow('编辑', AppTheme.currentTextPrimary, () => this.openEditSheet(this.menuSite))
        this.menuRow('删除站点', AppTheme.danger, () => this.deleteSite(this.menuSite!))
        if (this.targets.length) {
          Divider().color(AppTheme.currentBorder)
          Text('站点浏览').fontSize(13).fontColor(AppTheme.currentTextSecondary).width('100%').padding(14)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            ForEach(this.targets, (target: BrowseTarget) => {
              ActionLink({ label: target.label, inline: true, action: () => this.browse(target) })
            }, (target: BrowseTarget) => target.label)
          }.padding({ left: 16, right: 16 })
          Text('外部浏览器打开').fontSize(13).fontColor(AppTheme.currentTextSecondary).width('100%').padding(14)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            ForEach(this.targets, (target: BrowseTarget) => {
              ActionLink({ label: target.label, inline: true, action: () => this.browseExternal(target) })
            }, (target: BrowseTarget) => target.label)
          }.padding({ left: 16, right: 16 })
        }
      }.width('100%').padding({ bottom: SafeArea.bottomPadding + 16 })
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).align(Alignment.Top)
  }

  private browseDefault(site: SiteInfo): void {
    const config = SiteConfig.forBrowser(site, this.configs) ?? new SiteConfig({});
    this.targets = config.targets(site);
    this.menuSite = site;
    const base = site.mirror.trim() || site.url.trim();
    const origin = browserOrigin(base);
    const messageTarget = site.mail > 0 ? this.targets.find(item => item.label === '消息中心') : undefined;
    let target = messageTarget ?? this.targets.find(item => item.label === '首页');
    if (site.mail > 0 && !messageTarget && origin) {
      const config = SiteConfig.forBrowser(site, this.configs);
      const structure = config?.structure.toLowerCase() ?? '';
      const fallback = structure.includes('nexus') || structure.includes('np') ? 'messages.php' :
        structure.includes('discuz') ? 'home.php?mod=space&do=pm' : '';
      if (fallback) target = new BrowseTarget('消息中心', origin + '/' + fallback);
    }
    if (target) this.browse(target);
    else promptAction.showToast({ message: '站点没有可用网址' });
  }

  private async browseExternal(target: BrowseTarget): Promise<void> {
    this.menuVisible = false;
    try {
      await CrossPlatform.openUrl(target.address);
    } catch {
      promptAction.showToast({ message: '无法打开外部浏览器' });
    }
  }

  private browse(target: BrowseTarget): void {
    if (!this.menuSite) return;
    this.menuVisible = false;
    const title = (this.menuSite.nickname || this.menuSite.site) + ' · ' + target.label;
    this.getUIContext().getRouter().pushUrl({ url: 'pages/SiteBrowserPage',
      params: { 'url': target.address, 'name': title, 'targets': this.targets,
        'siteId': this.menuSite.site, 'siteNumericId': this.menuSite.id, 'siteRecord': this.menuSite.toJson(), 'cookie': this.menuSite.cookie, 'localStorage': this.menuSite.localStorage,
        'userAgent': this.menuSite.userAgent } as Record<string, Object> })
      .catch(() => { promptAction.showToast({ message: '无法打开站点' }); });
  }

  @Builder
  private signBadge(signed: boolean) {
    Row({ space: 3 }) {
      Text(signed ? '✓' : '⏰')
        .fontSize(10)
        .fontColor(signed ? AppTheme.success : AppTheme.warning)
      Text(signed ? '已签' : '未签')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(signed ? AppTheme.success : AppTheme.warning)
    }
    .padding({ left: 6, right: 6, top: 3, bottom: 3 })
    .borderRadius(6)
    .backgroundColor(signed ? AppTheme.successLight : AppTheme.warningLight)
    .border({ width: 0.5, color: signed ? AppTheme.tint(AppTheme.success, '33') : AppTheme.tint(AppTheme.warning, '33') })
  }
}
