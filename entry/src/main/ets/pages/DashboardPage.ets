import { CARDS, DashboardLayout, Designation, accountAge } from '../model/DashboardLayout';
import { DesignationTitle } from '../components/DesignationTitle';
import { ChartSettings } from '../components/ChartSettings';
import { DashboardTools } from '../components/DashboardTools';
import { DashboardCacheTools } from '../components/DashboardCacheTools';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { TreemapChart } from '../components/TreemapChart';
import { EmptyView, LoadingView, formatCompact, formatCompactBytes } from '../components/Widgets';

import { DashboardData, KvItem, SiteStatus, TransferRecord, maskedName, TrendScale, VolumeTile } from '../model/Dashboard';
import { Prefs } from '../common/Prefs';
import { SafeArea } from '../common/SafeArea';
import { ActionLink, RetryPanel } from '../components/PageControls';
import { FormHeader } from '../components/FormControls';
import { ServerMonitor } from '../components/ServerMonitor';
import { ScreenshotService, ScreenshotTarget } from '../common/Screenshot';
import { Clipboard } from '../common/Clipboard';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';
import { CompactIconButton } from '../components/CompactIconButton';

@Component
export struct DashboardPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @StorageLink('shellTab') shellTab: number = 2;
  @Prop @Watch('autoRefresh') refreshRevision: number = 0;
  @State layout: DashboardLayout = new DashboardLayout();
  @State editing: boolean = false;
  @State weeks: boolean = false;
  @State uidDistribution: KvItem[] = [];
  @State uidError: string = '';
  @State designation: Designation = new Designation(0);
  private uidSerial: number = 0;
  private scroller: Scroller = new Scroller();
  private screenshotTarget: ScreenshotTarget = new ScreenshotTarget('harvest-dashboard-content', this.scroller);
  @State tools: boolean = false;
  @State cacheTools: boolean = false;
  @State data: DashboardData | null = null;
  @State siteStatuses: SiteStatus[] = [];
  @State treemapTooltipVisible: boolean = false;
  @State treemapTooltipName: string = '';
  @State treemapTooltipUploaded: number = 0;
  @State treemapTooltipDownloaded: number = 0;
  @State treemapTooltipCloseSignal: number = 0;
  @State uploadDistribution: KvItem[] = [];
  @State downloadDistribution: KvItem[] = [];
  @State seedDistribution: KvItem[] = [];
  @State emailDistribution: KvItem[] = [];
  @State usernameDistribution: KvItem[] = [];
  @State trendPoints: TransferRecord[] = [];
  @State monthPoints: TransferRecord[] = [];
  @State days: number = 7;
  @State focus: number = 0;
  @State monthFocus: number = 0;
  @State detailVisible: boolean = false;
  @State detailTitle: string = '';
  @State detailPage: number = 0;
  @State detailCount: number = 0;
  @State detailRows: string[] = [];
  private detailValues: string[] = [];
  @State dailyScale: TrendScale = new TrendScale([], []);
  @State monthlyScale: TrendScale = new TrendScale([], []);
  @StorageLink('privacyMode') privacy: boolean = false;
  @State loading: boolean = true;
  @State refreshing: boolean = false;
  @State error: string = '';
  @State revision: number = 0;
  private disposed: boolean = false;

  aboutToAppear(): void {
    ScreenshotService.register(2, this.screenshotTarget);
    this.init();
  }

  private async init(): Promise<void> {
    const saved = await Prefs.getJson<Record<string, Object>>('dashboard_cards');
    this.layout = new DashboardLayout(saved);
    this.privacy = await Prefs.getString('privacy_mode') === 'true';
    this.weeks = await Prefs.getString('dashboard_p_age_weeks') === 'true';
    // 兼容 H03 之前单独保存的趋势周期，并在本次打开时迁移到布局设置。
    const legacyDays = Number(await Prefs.getString('dashboard_phone_trend_days'));
    if (!saved?.['trendDays'] && [1, 7, 30].includes(legacyDays)) this.layout.trendDays = legacyDays;
    this.days = this.layout.trendDays;
    if (!this.disposed) this.load();
  }

  aboutToDisappear(): void {
    ScreenshotService.unregister(2, this.screenshotTarget);
    this.disposed = true;
  }

  private autoRefresh(): void {
    if (this.shellTab !== 2) return;
    if (!this.loading && !this.refreshing) this.load();
  }

  private async load(): Promise<void> {
    if (this.refreshing) return;
    this.refreshing = true;
    this.error = '';
    try {
      const raw = await Http.get<Record<string, Object>>(API.DASHBOARD_DATA, { 'days': '30' });
      if (this.disposed) return;
      if (!raw || Array.isArray(raw) || typeof raw !== 'object') throw new Error('仪表盘数据格式异常');
      const data = new DashboardData(raw);
      this.data = data;
      this.designation = new Designation(this.num('siteCount'));
      this.updateUid();
      this.siteStatuses = data.statusList.filter(site => !!site.name && site.uploaded > 0)
        .sort((a, b) => b.uploaded - a.uploaded);
      this.uploadDistribution = DashboardData.top(data.uploadIncrementDataList);
      this.downloadDistribution = DashboardData.top(data.downloadIncrementDataList);
      this.seedDistribution = DashboardData.top(data.seedDataList);
      this.emailDistribution = DashboardData.top(data.emailCount);
      this.usernameDistribution = DashboardData.top(data.usernameCount);
      this.monthPoints = data.trend(12, true);
      this.monthFocus = Math.max(0, this.monthPoints.length - 1);
      this.selectDays(this.days);
      this.revision++;
    } catch (e) {
      if (!this.disposed) this.error = e instanceof Error ? e.message : '仪表盘数据加载失败';
    } finally {
      if (!this.disposed) {
        this.loading = false;
        this.refreshing = false;
      }
    }
  }

  private async updateUid(): Promise<void> {
    const version = ++this.uidSerial;
    if (this.layout.hidden.includes('uid')) {
      this.uidDistribution = [];
      return;
    }
    try {
      const sites = await Http.get<Record<string, Object>[]>(API.MYSITE_LIST);
      if (this.disposed || version !== this.uidSerial) return;
      this.uidDistribution = DashboardLayout.uidCounts(sites);
      this.uidError = '';
    } catch {
      if (!this.disposed && version === this.uidSerial) this.uidError = 'UID 统计获取失败';
    }
  }

  private selectDays(days: number): void {
    if (![1, 7, 30].includes(days)) return;
    this.days = days;
    this.layout.trendDays = days;
    this.trendPoints = this.data?.trend(days) ?? [];
    this.dailyScale = new TrendScale(this.trendPoints, this.layout.chartMetrics);
    this.monthlyScale = new TrendScale(this.monthPoints, this.layout.chartMetrics);
    this.focus = Math.max(0, this.trendPoints.length - 1);
  }

  private async togglePrivacy(): Promise<void> {
    const next = !this.privacy;
    try {
      await Prefs.setString('privacy_mode', String(next));
      this.privacy = next;
      this.revision++;
    } catch {
      this.error = '未能保存隐私设置';
    }
  }

  private toggleAccountAgeUnit(): void {
    this.weeks = !this.weeks;
    Prefs.setString('dashboard_p_age_weeks', String(this.weeks)).catch(() => {
      this.error = '未能保存 P 龄显示单位';
    });
  }

  private num(key: string): number {
    return this.data?.totals[key] ?? 0;
  }

  private metricVisible(key: string): boolean {
    return this.layout.metricVisible(key);
  }

  private chartMetricVisible(key: string): boolean {
    return this.layout.chartMetricVisible(key);
  }

  private chartMetricsLabel(): string {
    const labels: string[] = [];
    if (this.chartMetricVisible('upload')) labels.push('上传');
    if (this.chartMetricVisible('download')) labels.push('下载');
    if (this.chartMetricVisible('published')) labels.push('发种');
    return labels.join(' / ');
  }

  @Builder
  private chartsPanel() {
    ChartSettings({ initial: this.layout, close: () => this.editing = false, saved: value => {
      this.layout = value;
      this.selectDays(value.trendDays);
      this.revision++;
      this.editing = false;
      this.updateUid();
    } })
  }

  @Builder
  private toolsPopover() {
    DashboardTools({ close: () => this.tools = false, changed: () => this.load() })
  }

  @Builder
  private cachePopover() {
    DashboardCacheTools({ close: () => this.cacheTools = false, changed: () => this.load() })
  }

  private openTools(): void {
    this.tools = !this.tools;
    this.cacheTools = false;
  }

  private openCacheTools(): void {
    this.cacheTools = !this.cacheTools;
    this.tools = false;
  }

  @Builder
  private summary() {
    Row({ space: 8 }) {
      Column({ space: 4 }) {
        Text(`${this.num('siteCount')} 个站点`)
          .fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
        if (this.data?.updatedAt) {
          Text(this.data.updatedAt.replace('T', ' ').slice(0, 19)).fontSize(12).fontColor(AppTheme.currentTextMuted)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Row({ space: 6 }) {
        CompactIconButton({ label: '刷新仪表盘', symbol: $r('sys.symbol.arrow_clockwise'),
          buttonSize: 32, busy: this.refreshing, action: () => this.load() })
        CompactIconButton({ label: '卡片设置', symbol: $r('sys.symbol.gearshape'),
          buttonSize: 32, action: () => this.editing = true })
          .bindSheet(this.editing, this.chartsPanel(), { radius: AppTheme.sheetRadius,
            height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground,
            onDisappear: () => this.editing = false
          })
        CompactIconButton({ label: '仪表盘工具', symbol: $r('sys.symbol.wrench_and_screwdriver'),
          buttonSize: 32, selected: this.tools, foreground: this.tools ? AppTheme.onAccent : AppTheme.currentAccent,
          action: () => this.openTools() })
          .bindPopup(this.tools, {
            builder: this.toolsPopover, placement: Placement.Bottom, popupColor: AppTheme.currentCardBackground,
            autoCancel: true, onStateChange: state => { if (!state.isVisible) this.tools = false; }
          })
        CompactIconButton({ label: '清理服务器缓存', symbol: $r('sys.symbol.trash'),
          buttonSize: 32, selected: this.cacheTools,
          foreground: this.cacheTools ? AppTheme.onAccent : AppTheme.currentAccent,
          action: () => this.openCacheTools() })
          .bindPopup(this.cacheTools, {
            builder: this.cachePopover, placement: Placement.Bottom, popupColor: AppTheme.currentCardBackground,
            autoCancel: true, onStateChange: state => { if (!state.isVisible) this.cacheTools = false; }
          })
        CompactIconButton({ label: this.privacy ? '显示名称' : '隐藏名称',
          symbol: this.privacy ? $r('sys.symbol.eye') : $r('sys.symbol.eye_slash'), buttonSize: 32,
          selected: this.privacy, foreground: this.privacy ? AppTheme.onAccent : AppTheme.currentAccent,
          action: () => this.togglePrivacy() })
      }.alignItems(VerticalAlign.Center)
    }.width('100%').alignItems(VerticalAlign.Center)
    if (this.error) {
      Text(this.error).fontColor(AppTheme.danger).fontSize(14).width('100%')
    }
    if (this.data?.earliestSite['site'] || this.metricVisible('pAge')) {
      Row({ space: 12 }) {
        if (this.data?.earliestSite['site']) {
          Text(`最早加入 ${maskedName(String(this.data.earliestSite['site']), this.privacy)} · ${String(this.data.earliestSite['time_join'] ?? '').slice(0, 10)}`)
            .fontSize(13).fontColor(AppTheme.currentTextSecondary).layoutWeight(1)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Blank().layoutWeight(1)
        }
        if (this.metricVisible('pAge')) {
          Row({ space: 5 }) {
            Text('P 龄').fontSize(12).fontColor(AppTheme.currentTextSecondary)
            Text(accountAge(String(this.data?.earliestSite['time_join'] ?? ''), this.weeks))
              .fontSize(13).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentAccent)
          }.alignItems(VerticalAlign.Center)
          .onClick(() => this.toggleAccountAgeUnit()).accessibilityText('切换 P 龄的年或周显示')
        }
      }.width('100%').alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  private transfers() {
    Column({ space: 12 }) {
      Row({ space: 6 }) {
        Text('传输趋势').fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
        ForEach([1, 7, 30], (days: number) => {
              ActionLink({ label: days === 1 ? '今日' : days === 7 ? '本周' : '本月', grow: true,
            selected: days === this.days, action: () => {
              this.selectDays(days);
              Prefs.setJson('dashboard_cards', this.layout).catch(() => { this.error = '未能保存趋势周期'; });
            } }).layoutWeight(1).width('100%')
        })
      }.width('100%')
      if (this.trendPoints.length && this.days > 1) {
        this.trendBars(this.trendPoints, false)
      } else if (this.days === 1) {
        Text(this.todayTrendText())
          .fontSize(14).fontColor(AppTheme.currentTextSecondary)
      } else {
        Text('当前时段暂无传输记录').fontSize(14).fontColor(AppTheme.currentTextSecondary).padding(12)
      }
    }.width('100%').padding(14).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
  }

  private todayTrendText(): string {
    const values: string[] = [];
    if (this.chartMetricVisible('upload')) values.push(`上传 ${formatCompactBytes(this.num('todayUploadIncrement'))}`);
    if (this.chartMetricVisible('download')) values.push(`下载 ${formatCompactBytes(this.num('todayDownloadIncrement'))}`);
    if (this.chartMetricVisible('published')) values.push(`累计发种 ${this.num('totalPublished')}`);
    return values.length ? `今日 ${values.join(' · ')}` : '今日暂无可显示指标';
  }

  private showDetails(title: string, rows: string[]): void {
    this.detailTitle = title;
    this.detailValues = rows;
    this.detailCount = rows.length;
    this.pageDetails(0);
    this.detailVisible = true;
  }

  private pageDetails(page: number): void {
    this.detailPage = page;
    this.detailRows = this.detailValues.slice(page * 30, (page + 1) * 30);
  }

  private showSites(date: string = '', monthly: boolean = false): void {
    const items = date ? this.data?.details(date, monthly) ?? [] : this.siteStatuses;
    this.showDetails(date || '全部站点', items.map(item => {
      const values: string[] = [];
      if (!date || this.chartMetricVisible('upload')) values.push(`↑ ${formatCompactBytes(item.uploaded)}`);
      if (!date || this.chartMetricVisible('download')) values.push(`↓ ${formatCompactBytes(item.downloaded)}`);
      if (date && this.chartMetricVisible('published')) values.push(`发种 ${item.published}`);
      return maskedName(item.name, this.privacy) + '\n' + values.join('   ');
    }));
  }

  private detailScroller: ListScroller = new ListScroller();

  @Builder
  private detailSwipeStart(row: string) {
    ListSwipeAction('复制', false, false, () => performSwipeAction(this.detailScroller, async () => { await Clipboard.copy(row); }))
  }

  @Builder
  private detailSwipeEnd(row: string) {
    ListSwipeAction('关闭', false, false, () => performSwipeAction(this.detailScroller, () => this.detailVisible = false))
  }

  @Builder
  private details() {
    Column({ space: 10 }) {
      FormHeader({ title: this.detailTitle, actionLabel: '关闭', close: () => this.detailVisible = false })
      if (!this.detailCount) {
        EmptyView('暂无站点明细')
      } else {
        ForEach([this.detailPage], (page: number) => {
          ListRefresh({ refresh: async () => { this.pageDetails(this.detailPage); } }) {
          List({ space: 6, scroller: this.detailScroller }) {
            ForEach(this.detailRows, (row: string, index: number) => {
              ListItem() {
                Text(`${page * 30 + index + 1}. ${row}`).fontSize(14).width('100%')
                  .fontColor(AppTheme.currentTextPrimary).wordBreak(WordBreak.BREAK_ALL).padding(8)
                  .backgroundColor(AppTheme.currentSurface).borderRadius(8)
              }.swipeAction({ start: this.detailSwipeStart(row), end: this.detailSwipeEnd(row), edgeEffect: SwipeEdgeEffect.Spring })
            }, (_: string, index: number) => String(index))
          }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(154) }).width('100%')
          }
        }, (page: number) => String(page))
        Row({ space: 8 }) {
          Button('上一页').height(44).layoutWeight(1).enabled(this.detailPage > 0).onClick(() => this.pageDetails(this.detailPage - 1))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
            Text(`${this.detailPage + 1} / ${Math.ceil(this.detailCount / 30)}`).fontSize(13).fontColor(AppTheme.currentTextPrimary)
          Button('下一页').height(44).layoutWeight(1).enabled((this.detailPage + 1) * 30 < this.detailCount)
            .onClick(() => this.pageDetails(this.detailPage + 1))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
  }

  build() {
    if (this.loading) {
      LoadingView()
    } else if (this.error && !this.data) {
      RetryPanel({ message: this.error, retry: () => this.load() })
    } else if (this.data === null) {
      EmptyView('暂无数据')
    } else {
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          this.summary()
          GridRow({ columns: { xs: 1, sm: 1, md: 2, lg: 2, xl: 2, xxl: 2 },
            breakpoints: { value: ['480vp', '700vp', '1100vp'], reference: BreakpointsReference.ComponentSize },
            gutter: 14 }) {
            ForEach(this.layout.visible(), (key: string) => {
              GridCol({ span: key === 'overview' || key === 'trend' || key === 'treemap' ? 2 : 1 }) {
                this.dashboardCard(key)
              }
            }, (key: string) => key === 'server' ? key :
              `${key}-${this.revision}-${key === 'trend' ? this.days : 0}`)
          }.width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 86 + SafeArea.bottomPadding })
      }
      .bindSheet(this.detailVisible, this.details(), { radius: AppTheme.sheetRadius,
        height: SheetSize.FIT_CONTENT, backgroundColor: AppTheme.currentCardBackground, showClose: false,
        onDisappear: () => { this.detailVisible = false; this.detailValues = []; this.detailRows = []; }
      })
      .align(Alignment.Top)
      .id('harvest-dashboard-content')
      .scrollBar(BarState.Auto)
      .width('100%')
      .height('100%')
    }
  }

  @Builder
  private dashboardCard(key: string) {
    if (key === 'overview') {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          if (this.metricVisible('totalUploaded')) {
            this.statCard('📤', '上传总量', formatCompactBytes(this.num('totalUploaded')), AppTheme.success)
          }
          if (this.metricVisible('totalDownloaded')) {
            this.statCard('📥', '下载总量', formatCompactBytes(this.num('totalDownloaded')), AppTheme.danger)
          }
        }
        .width('100%')

        Row({ space: 10 }) {
          if (this.metricVisible('totalSeeding')) {
            this.statCard('🌱', '做种数量', formatCompact(this.num('totalSeeding')), AppTheme.currentAccent)
          }
          if (this.metricVisible('totalSeedVol')) {
            this.statCard('💾', '做种体积', formatCompactBytes(this.num('totalSeedVol')), AppTheme.violet)
          }
        }
        .width('100%')

        Row({ space: 10 }) {
          if (this.metricVisible('totalLeeching')) {
            this.statCard('⬇️', '下载中', formatCompact(this.num('totalLeeching')), AppTheme.warning)
          }
          if (this.metricVisible('totalPublished')) {
            this.statCard('⬆️', '发种数', formatCompact(this.num('totalPublished')), AppTheme.success)
          }
        }
        .width('100%')

        Row({ space: 10 }) {
          if (this.metricVisible('todayUploadIncrement')) {
            this.statCard('📅', '今日上传', formatCompactBytes(this.num('todayUploadIncrement')), AppTheme.success)
          }
          if (this.metricVisible('todayDownloadIncrement')) {
            this.statCard('📅', '今日下载', formatCompactBytes(this.num('todayDownloadIncrement')), AppTheme.danger)
          }
        }
        .width('100%')
      }.width('100%')
    } else if (key === 'designation') {
      Column({ space: 8 }) {
        DesignationTitle({ designation: this.designation, count: this.num('siteCount') })
        Progress({ value: this.designation.percent, total: 100 }).color(AppTheme.currentAccent).width('100%')
        Text(this.designation.next).fontSize(13).fontColor(AppTheme.currentTextSecondary)
      }.alignItems(HorizontalAlign.Start).width('100%').padding(14).borderRadius(AppTheme.radiusCard)
      .backgroundColor(AppTheme.currentCardBackground)
    } else if (key === 'server') {
      ServerMonitor()
    } else if (key === 'trend') {
      this.transfers()
    } else if (key === 'month') {
      if (this.monthPoints.length && this.chartMetricsLabel()) this.chartSection(CARDS[key], this.chartMetricsLabel(), key)
      else this.emptyChart(CARDS[key])
    } else if (key === 'published' && this.chartMetricVisible('published')) {
      if (this.monthPoints.length) this.chartSection(CARDS[key], '近 12 个月', key)
      else this.emptyChart(CARDS[key])
    } else if (key === 'treemap') {
      if (this.siteStatuses.length) this.treemapSection(CARDS[key], `${this.siteStatuses.length} 个站点`)
      else this.emptyChart(CARDS[key])
    } else if (key === 'upload') {
      if (this.uploadDistribution.length) this.chartSection(CARDS[key], `前 ${Math.min(this.uploadDistribution.length, 10)} 站`, key)
      else this.emptyChart(CARDS[key])
    } else if (key === 'download') {
      if (this.downloadDistribution.length) this.chartSection(CARDS[key], `前 ${Math.min(this.downloadDistribution.length, 10)} 站`, key)
      else this.emptyChart(CARDS[key])
    } else if (key === 'seed') {
      if (this.seedDistribution.length) this.chartSection(CARDS[key], `前 ${Math.min(this.seedDistribution.length, 10)} 站`, key)
      else this.emptyChart(CARDS[key])
    } else if (key === 'email') {
      if (this.emailDistribution.length) this.chartSection(CARDS[key], `${this.emailDistribution.length} 个邮箱`, key)
      else this.emptyChart(CARDS[key])
    } else if (key === 'username') {
      if (this.usernameDistribution.length) this.chartSection(CARDS[key], `${this.usernameDistribution.length} 个账号`, key)
      else this.emptyChart(CARDS[key])
    } else if (key === 'uid') {
      if (this.uidError) {
        RetryPanel({ message: this.uidError, retry: () => this.updateUid() })
      } else if (this.uidDistribution.length) {
        this.chartSection(CARDS[key], `${this.uidDistribution.length} 个 UID`, key)
      } else {
        this.emptyChart(CARDS[key])
      }
    }
  }

  @Builder
  private emptyChart(title: string) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Column().width(3).height(16).borderRadius(2).backgroundColor(AppTheme.currentBorder)
        Text(title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
      }.width('100%')
      Text('暂无数据').fontSize(13).fontColor(AppTheme.currentTextMuted).padding({ top: 14, bottom: 14 })
    }.width('100%').padding(14).borderRadius(AppTheme.radiusCard)
      .backgroundColor(AppTheme.currentCardBackground).border({ width: 0.5, color: AppTheme.currentBorder })
  }

  @Builder
  private treemapTooltip() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(this.treemapTooltipName).fontSize(15).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('×').width(28).height(28).fontSize(20).textAlign(TextAlign.Center)
          .fontColor(AppTheme.currentTextSecondary).accessibilityText('关闭数据提示').onClick(() => {
            this.treemapTooltipVisible = false;
            this.treemapTooltipCloseSignal++;
          })
      }.width('100%')
      Row({ space: 8 }) {
        Text('↑ 上传').fontSize(13).fontColor(AppTheme.currentTextSecondary)
        Text(formatCompactBytes(this.treemapTooltipUploaded)).fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.success)
        Blank()
        if (this.treemapTooltipDownloaded > 0) {
          Text('↓ 下载').fontSize(13).fontColor(AppTheme.currentTextSecondary)
          Text(formatCompactBytes(this.treemapTooltipDownloaded) +
            (this.treemapTooltipDownloaded > this.treemapTooltipUploaded ?
              ` (${Math.round(this.treemapTooltipDownloaded / this.treemapTooltipUploaded * 100)}%)` : ''))
            .fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.danger)
        }
      }.width('100%')
    }
    .width('100%').padding({ left: 12, right: 12, top: 8, bottom: 9 })
    .backgroundColor(AppTheme.currentSurface).borderRadius(AppTheme.radiusCard)
    .border({ width: 1, color: AppTheme.tint(AppTheme.currentAccent, '66') })
  }

  @Builder
  private treemapSection(title: string, subtitle: string) {
    Column({ space: 8 }) {
      if (this.treemapTooltipVisible) {
        this.treemapTooltip()
      }
      this.chartSection(title, subtitle, 'treemap')
    }.width('100%')
  }

  @Builder
  private chartSection(title: string, subtitle: string, chartType: string) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Column()
          .width(3)
          .height(16)
          .borderRadius(2)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [['#38BDF8', 0], ['#0EA5E9', 1]]
          })
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
        Blank()
        Text(subtitle).constraintSize({ maxWidth: '48%' }).textAlign(TextAlign.End)
          .fontSize(11)
          .fontColor(AppTheme.currentTextMuted)
      }
      .width('100%')

      if (chartType === 'treemap') {
        TreemapChart({
          items: this.siteStatuses.map(site => new VolumeTile(maskedName(site.name, this.privacy), site.uploaded, site.downloaded)),
          chartHeight: 240,
          displayLimit: this.layout.count,
          tooltipCloseSignal: this.treemapTooltipCloseSignal,
          tooltipChanged: (visible, name, uploaded, downloaded) => {
            this.treemapTooltipVisible = visible;
            this.treemapTooltipName = name;
            this.treemapTooltipUploaded = uploaded;
            this.treemapTooltipDownloaded = downloaded;
          }
        })
        ActionLink({ label: '全部站点', action: () => this.showSites() })
      } else if (chartType === 'upload') {
        this.barList(this.uploadDistribution, AppTheme.success, 'upload')
      } else if (chartType === 'download') {
        this.barList(this.downloadDistribution, AppTheme.danger, 'download')
      } else if (chartType === 'seed') {
        this.barList(this.seedDistribution, AppTheme.currentAccent, 'seed')
      } else if (chartType === 'email') {
        this.barList(this.emailDistribution, AppTheme.warning, 'email')
      } else if (chartType === 'username') {
        this.barList(this.usernameDistribution, AppTheme.violet, 'username')
      } else if (chartType === 'uid') {
        this.barList(this.uidDistribution, AppTheme.currentAccent, 'uid')
      } else if (chartType === 'published') {
        this.barList(this.monthPoints.slice().reverse().map(item =>
          new KvItem({ 'name': item.date.slice(0, 7), 'value': item.published })), AppTheme.currentAccent, 'published')
      } else if (chartType === 'month') {
        this.trendBars(this.monthPoints, true)
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(AppTheme.radiusCard)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
    .shadow({ radius: 8, color: AppTheme.currentShadow, offsetY: 2 })
  }

  @Builder
  private barList(items: KvItem[], color: string, kind: string) {
    Column({ space: 6 }) {
      ForEach(items.slice(0, kind === 'published' ? 12 : 10), (item: KvItem, index: number) => {
        Column({ space: 5 }) {
          Row({ space: 8 }) {
            Text(`${index + 1}`).fontSize(12).fontColor(AppTheme.currentTextMuted)
            Text(kind === 'published' ? item.name : maskedName(item.name, this.privacy))
              .fontSize(13).fontColor(AppTheme.currentTextPrimary).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Text(this.formatKvValue(item, kind)).fontSize(13).fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.currentTextPrimary).constraintSize({ maxWidth: '45%' })
          }.width('100%')
          Progress({ value: this.barPercent(item, items, kind), total: 100 }).color(color)
            .backgroundColor(AppTheme.currentSurface).width('100%').style({ strokeWidth: 6 })
        }.width('100%').constraintSize({ minHeight: 42 }).justifyContent(FlexAlign.Center)
        .onClick(() => {
          if (kind === 'published') this.showSites(item.name, true);
          else this.showDistribution(items, kind);
        })
      }, (item: KvItem, index: number) => `${this.revision}-${index}`)
      if (items.length > 10 && kind !== 'published') {
        ActionLink({ label: `查看全部 ${items.length} 项`, action: () => this.showDistribution(items, kind) })
      }
    }.width('100%')
  }

  private showDistribution(items: KvItem[], kind: string): void {
    this.showDetails(CARDS[kind], items.map(item => maskedName(item.name, this.privacy) + ' · ' + this.formatKvValue(item, kind)));
  }

  @Builder
  private trendBars(points: TransferRecord[], monthly: boolean) {
      Row({ space: 1 }) {
      ForEach(points, (point: TransferRecord, index: number) => {
        Row({ space: 1 }) {
            if (this.chartMetricVisible('upload')) {
              Column().layoutWeight(1).height((monthly ? this.monthlyScale : this.dailyScale).height(point.uploaded)).borderRadius(3)
                .backgroundColor(AppTheme.currentAccent)
            }
            if (this.chartMetricVisible('download')) {
              Column().layoutWeight(1).height((monthly ? this.monthlyScale : this.dailyScale).height(point.downloaded)).borderRadius(3)
                .backgroundColor(AppTheme.warning)
            }
            if (this.chartMetricVisible('published')) {
              Column().layoutWeight(1).height((monthly ? this.monthlyScale : this.dailyScale).height(point.published, true)).borderRadius(3)
                .backgroundColor(AppTheme.success)
            }
        }.height(96).alignItems(VerticalAlign.Bottom).layoutWeight(1)
        .opacity((monthly ? this.monthFocus : this.focus) === index ? 1 : 0.55)
        .accessibilityText(this.pointAccessibilityText(point))
        .onClick(() => {
          if (monthly) this.monthFocus = index;
          else this.focus = index;
        })
      }, (point: TransferRecord) => `${this.revision}-${this.days}-${point.date}`)
    }.width('100%').height(96).alignItems(VerticalAlign.Bottom)
    Row() {
      Text(points[0].date.slice(0, 10)).fontSize(11).fontColor(AppTheme.currentTextMuted)
      Blank()
      Text(points[points.length - 1].date.slice(0, 10)).fontSize(11).fontColor(AppTheme.currentTextMuted)
    }.width('100%')
    Row() {
      if (this.chartMetricVisible('upload')) {
        Text('上传').fontColor(AppTheme.currentAccent).fontSize(12)
      }
      if (this.chartMetricVisible('download')) {
        Text('  下载').fontColor(AppTheme.warning).fontSize(12)
      }
      if (this.chartMetricVisible('published')) {
        Text('  发种（独立刻度）').fontColor(AppTheme.success).fontSize(12)
      }
    }
    Row({ space: 6 }) {
      Button('‹').height(44).width(44).fontSize(24).fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
        .accessibilityText('上一期').enabled((monthly ? this.monthFocus : this.focus) > 0)
        .onClick(() => { if (monthly) this.monthFocus--; else this.focus--; })
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
        Text(this.pointAccessibilityText(points[monthly ? this.monthFocus : this.focus])).fontSize(13)
        .fontColor(AppTheme.currentTextPrimary).textAlign(TextAlign.Center).layoutWeight(1)
      Button('›').height(44).width(44).fontSize(24).fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
        .accessibilityText('下一期').enabled((monthly ? this.monthFocus : this.focus) < points.length - 1)
        .onClick(() => { if (monthly) this.monthFocus++; else this.focus++; })
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%')
    ActionLink({ label: '站点明细', action: () => {
      const point = (monthly ? this.monthPoints : this.trendPoints)[monthly ? this.monthFocus : this.focus];
      if (point) this.showSites(point.date, monthly);
    } })
  }

  private barPercent(item: KvItem, items: KvItem[], kind: string): number {
    if (items.length === 0) {
      return 0;
    }
    const max = kind === 'published' ? Math.max(...items.map(i => i.value)) : items[0].value;
    if (max <= 0 || item.value <= 0) {
      return 0;
    }
    return Math.max((item.value / max) * 100, 4);
  }

  private formatKvValue(item: KvItem, kind: string): string {
    if (kind === 'upload' || kind === 'download' || kind === 'seed') {
      return formatCompactBytes(item.value);
    }
    return formatCompact(item.value);
  }

  private pointAccessibilityText(point: TransferRecord): string {
    if (!point) return '';
    const values: string[] = [];
    if (this.chartMetricVisible('upload')) values.push(`上传 ${formatCompactBytes(point.uploaded)}`);
    if (this.chartMetricVisible('download')) values.push(`下载 ${formatCompactBytes(point.downloaded)}`);
    if (this.chartMetricVisible('published')) values.push(`发种 ${point.published}`);
    return `${point.date} ${values.join(' ')}`;
  }

  @Builder
  private statCard(icon: string, label: string, value: string, color: string) {
    Row({ space: 12 }) {
      Column() {
        Text(icon)
          .fontSize(20)
      }
      .width(44)
      .height(44)
      .justifyContent(FlexAlign.Center)
      .borderRadius(12)
      .linearGradient({
        direction: GradientDirection.RightBottom,
        colors: [[AppTheme.tint(color, '1A'), 0], [AppTheme.tint(color, '0D'), 1]]
      })
      .border({ width: 0.5, color: AppTheme.tint(color, '26') })

      Column({ space: 4 }) {
        Text(label)
          .fontSize(12)
          .fontColor(AppTheme.currentTextMuted)
        Text(value)
          .fontSize(16).maxLines(1).minFontSize(10).maxFontSize(16)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontWeight(FontWeight.Bold)
          .fontColor(color)
          .shadow({ radius: 6, color: AppTheme.tint(color, '33'), offsetY: 0 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .alignItems(VerticalAlign.Center)
    .layoutWeight(1)
    .padding(AppTheme.spaceInner)
    .borderRadius(AppTheme.radiusCard)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
    .shadow({ radius: 8, color: AppTheme.currentShadow, offsetY: 2 })
  }
}
