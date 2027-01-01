import { router } from '@kit.ArkUI';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { WsClient } from '../common/WsClient';
import { SiteInfo, Torrent } from '../model/Models';
import { AppTheme } from '../common/AppTheme';
import { EmptyView, LoadingView, formatSize, formatSpeed, formatRatio } from '../components/Widgets';
import { SafeArea } from '../common/SafeArea';

import { Downloader } from '../model/Models';
import { PreloadService } from '../common/PreloadService';
import { TorrentFeed } from '../model/TorrentSnapshot';
import { TorrentChoices, TorrentFilter, TORRENT_STATES, TorrentStats, speedCurve } from '../model/TorrentFilter';
import { TorrentFilterSheet } from '../components/TorrentFilterSheet';
import { ActionLink } from '../components/PageControls';

import { TorrentInspector } from '../components/TorrentInspector';
import { TorrentActions } from '../components/TorrentActions';
import { selectedRows } from '../model/TorrentControl';
import { FormHeader, FormSwitch } from '../components/FormControls';
import { Prefs } from '../common/Prefs';
import { Logger } from '../common/Logger';
import { SiteConfig } from '../model/SiteConfig';
import { TrackerSiteMatcher } from '../model/TrackerSites';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

const TABLE_COLUMNS: string[] = ['状态', '进度', '大小', '下载速度', '上传速度', '分享率', '分类', '标签', 'Tracker'];
type JsonMap = Record<string, Object>;

/** 状态颜色，对应 torrent_list_status.dart */
class StatusColor {
  static readonly downloading = '#60A5FA';
  static readonly seeding = '#4ADE80';
  static readonly waiting = '#FBBF24';
  static readonly stopped = '#9CA3AF';
  static readonly error = '#EF4444';
}

/** 状态 → 颜色/标签（对应 statusColor） */
function statusColor(t: Torrent): string {
  if (t.error !== 0) {
    return StatusColor.error;
  }
  switch (t.status) {
    case 4:
    case 3:
      return StatusColor.downloading;
    case 6:
    case 5:
      return StatusColor.seeding;
    case 1:
    case 2:
      return StatusColor.waiting;
    default:
      return StatusColor.stopped;
  }
}

function statusLabel(t: Torrent): string {
  if (t.error) return '错误';
  switch (t.status) {
    case 0: return '已停止';
    case 1: return '等待校验';
    case 2: return '校验中';
    case 3: return '等待下载';
    case 4: return '下载中';
    case 5: return '等待做种';
    case 6: return '做种中';
    default: return '已停止';
  }
}

/** 剩余时间格式化（对应 _etaText） */
function etaText(t: Torrent): string {
  if (t.leftUntilDone <= 0 || t.rateDownload <= 0) {
    return '';
  }
  const seconds = Math.floor(t.leftUntilDone / t.rateDownload);
  if (seconds < 60) {
    return `${seconds}s`;
  }
  if (seconds < 3600) {
    return `${Math.floor(seconds / 60)}m ${seconds % 60}s`;
  }
  if (seconds < 86400) {
    return `${Math.floor(seconds / 3600)}h ${Math.floor((seconds % 3600) / 60)}m`;
  }
  return `${Math.floor(seconds / 86400)}d ${Math.floor((seconds % 86400) / 3600)}h`;
}

/** 种子卡片（1:1 复刻 TorrentTile）：状态点+名称+进度条+速度+信息行 */
@ComponentV2
struct TorrentTile {
  @Require @Param torrent: Torrent;
  @Param siteName: string = '';

  build() {
    Column({ space: 8 }) {
      // 名称行：状态点 + 名称
      Row({ space: 10 }) {
        Circle({ width: 8, height: 8 })
          .fill(statusColor(this.torrent))
        Text(this.torrent.name.length > 0 ? this.torrent.name : '(无名称)')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.currentTextPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .alignItems(VerticalAlign.Top)
      .width('100%')

      // 进度条 + 百分比
      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Start }) {
          Column()
            .width('100%')
            .height(4)
            .borderRadius(3)
            .backgroundColor(AppTheme.currentBorder)
          Column()
            .width(`${Math.min(100, Math.max(0, this.torrent.percentDone * 100))}%`)
            .height(4)
            .borderRadius(3)
            .backgroundColor(statusColor(this.torrent))
        }
        .width('100%')
        .layoutWeight(1)

        Text(`${(Math.min(1, Math.max(0, this.torrent.percentDone)) * 100).toFixed(1)}%`)
          .fontSize(10)
          .fontColor(AppTheme.currentTextMuted)
      }
      .width('100%')

      // 数据行：大小 + 速度 + 分享率
      Row({ space: 12 }) {
        Text(formatSize(this.torrent.sizeWhenDone))
          .fontSize(11)
          .fontColor(AppTheme.currentTextMuted)
        Row({ space: 3 }) {
          Text('↓')
            .fontSize(11)
            .fontColor(this.torrent.rateDownload > 0 ? StatusColor.downloading : AppTheme.currentTextMuted)
          Text(formatSpeed(this.torrent.rateDownload))
            .fontSize(11)
            .fontColor(this.torrent.rateDownload > 0 ? StatusColor.downloading : AppTheme.currentTextMuted)
        }
        Row({ space: 3 }) {
          Text('↑')
            .fontSize(11)
            .fontColor(this.torrent.rateUpload > 0 ? StatusColor.seeding : AppTheme.currentTextMuted)
          Text(formatSpeed(this.torrent.rateUpload))
            .fontSize(11)
            .fontColor(this.torrent.rateUpload > 0 ? StatusColor.seeding : AppTheme.currentTextMuted)
        }
        Blank()
        Text(`R ${formatRatio(this.torrent.uploadRatio)}`)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.torrent.uploadRatio >= 1.0 ? StatusColor.seeding : AppTheme.currentTextMuted)
      }
      .width('100%')

      // 信息行：tracker 标签 + 状态 + ETA
      Row({ space: 6 }) {
        if (this.torrent.trackerHost.length > 0) {
          Text(this.siteName || this.torrent.trackerHost)
            .fontSize(9)
            .fontColor(AppTheme.currentTextMuted)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(AppTheme.currentSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '45%' })
        }
        Text(statusLabel(this.torrent))
          .fontSize(9)
          .fontColor(statusColor(this.torrent))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor(AppTheme.tint(statusColor(this.torrent), '1A'))
        if (etaText(this.torrent).length > 0) {
          Text(`⏱ ${etaText(this.torrent)}`)
            .fontSize(9)
            .fontColor(AppTheme.currentTextMuted)
        }
        Blank()
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(AppTheme.radiusCard)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
    .width('100%')
  }
}

enum TorrentPanel { Filters, Devices, Actions, Inspector, Columns }

@ComponentV2
struct TorrentCell {
  @Require @Param row: Torrent;
  @Require @Param field: string;
  @Param siteName: string = '';
  private value(): string {
    switch (this.field) {
      case '状态': return statusLabel(this.row);
      case '进度': return (100 * this.row.percentDone).toFixed(1) + '%';
      case '大小': return formatSize(this.row.sizeWhenDone);
      case '下载速度': return formatSpeed(this.row.rateDownload);
      case '上传速度': return formatSpeed(this.row.rateUpload);
      case '分享率': return formatRatio(this.row.uploadRatio);
      case '分类': return this.row.category;
      case '标签': return this.row.labels.join('、');
      default: return this.siteName || this.row.trackerHost;
    }
  }
  build() {
    Text(this.value() || '—').fontSize(12).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .fontColor(this.field === '状态' ? statusColor(this.row) : AppTheme.currentTextSecondary)
      .textAlign(TextAlign.End).width('100%')
  }
}

@Component
struct ForegroundWatch {
  @StorageLink('appForeground') @Watch('changed') foreground: boolean = true;
  change: (foreground: boolean) => void = () => {};

  aboutToAppear(): void { this.change(this.foreground); }
  private changed(): void { this.change(this.foreground); }

  build() {
    Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
  }
}

@Entry
@ComponentV2
struct TorrentsPage {
  @Local rows: Torrent[] = [];
  @Local siteMatcher: TrackerSiteMatcher = new TrackerSiteMatcher([], []);
  @Local total: number = 0;
  @Local loading: boolean = true;
  @Local error: string = '';
  private appForeground: boolean = true;
  private pageVisible: boolean = true;
  @Local filter: TorrentFilter = new TorrentFilter();
  @Local name: string = '';
  @Local downloaderId: number = 0;
  @Local transmission: boolean = false;
  @Local stats: TorrentStats = new TorrentStats([]);
  @Local samples: TorrentStats[] = [];
  @Local connection: string = '连接中';
  @Local livePaused: boolean = false;
  @Local visible: boolean = false;
  @Local panel: TorrentPanel = TorrentPanel.Filters;
  @Local current: Torrent | null = null;
  @Local wide: boolean = false;
  @Local columns: string[] = TABLE_COLUMNS.slice(0, 4);
  @Local selecting: boolean = false;
  @Local selection: Set<string> = new Set();
  private targets: Torrent[] = [];
  private targetDevice: number = 0;
  @Local choices: TorrentChoices = new TorrentChoices([]);
  private devices: Downloader[] = [];
  private siteSerial: number = 0;
  private feed: TorrentFeed = new TorrentFeed();
  private ws: WsClient = new WsClient();
  private active: boolean = false;
  private timer: number = -1;
  private started: number = 0;
  private pending: number = 0;
  private scroller: ListScroller = new ListScroller();
  private sessionEnd: () => void = () => {
    this.stop();
    this.visible = false;
    this.rows = [];
    this.total = 0;
    this.current = null;
    this.endSelection();
    this.targets = [];
    this.downloaderId = 0;
    this.devices = [];
    this.error = '账号已切换，请返回下载器列表';
    this.loading = false;
  };

  aboutToAppear(): void {
    const params = router.getParams() as JsonMap;
    this.downloaderId = Number(params?.['id']);
    this.name = String(params?.['name'] ?? '种子管理');
    this.transmission = params?.['clientType'] === 'transmission';
    this.devices = PreloadService.getDownloaders();
    Http.addSessionCleanup(this.sessionEnd);
    Prefs.getJson<string[]>('torrent_columns').then(cols => {
      if (Array.isArray(cols) && this.downloaderId) this.columns = TABLE_COLUMNS.filter(c => cols.includes(c));
    }).catch(() => {});
    this.appForeground = AppStorage.get<boolean>('appForeground') !== false;
    if (this.appForeground) this.start();
    this.loadTrackerSites();
  }

  onPageShow(): void {
    this.pageVisible = true;
    this.appForeground = AppStorage.get<boolean>('appForeground') !== false;
    if (AppStorage.get<boolean>('appForeground') !== false) this.start();
  }

  onPageHide(): void {
    this.pageVisible = false;
    this.stop();
  }

  private async loadTrackerSites(): Promise<void> {
    const serial = ++this.siteSerial;
    try {
      const values = await Promise.all([
        Http.get<Object>(API.MYSITE_LIST, { 'cached': 'true' }),
        Http.get<Object>(API.WEBSITE_LIST)
      ]);
      if (serial !== this.siteSerial) return;
      const siteRaw = values[0];
      const configRaw = values[1];
      const siteRows: Record<string, Object>[] = Array.isArray(siteRaw) ?
        (siteRaw as Record<string, Object>[]) : [];
      const configRows: Record<string, Object>[] = Array.isArray(configRaw) ?
        (configRaw as Record<string, Object>[]) : [];
      const sites = siteRows.filter(row => !!row && typeof row === 'object').map(SiteInfo.fromJson);
      const configs = configRows.filter(row => !!row && typeof row === 'object').map(row => new SiteConfig(row));
      this.siteMatcher = new TrackerSiteMatcher(sites, configs);
      if (this.panel === TorrentPanel.Filters) {
        this.choices = new TorrentChoices(this.feed.rows, host => this.siteMatcher.display(host));
      }
    } catch {
      // 站点配置读取失败时继续显示原始 Tracker 域名。
    }
  }

  private trackerSiteName(item: Torrent): string {
    for (const host of item.trackerHosts.concat([item.tracker, item.trackerHost])) {
      const match = this.siteMatcher.match(host);
      if (match) return match.name;
    }
    return item.trackerHost;
  }

  private foregroundChanged(foreground: boolean): void {
    this.appForeground = foreground;
    if (!foreground) this.stop();
    else if (this.pageVisible && this.downloaderId > 0) this.start();
  }
  aboutToDisappear(): void {
    this.siteSerial++;
    this.pageVisible = false;
    Http.removeSessionCleanup(this.sessionEnd);
    this.stop();
  }

  private stop(): void {
    Logger.info('[Torrent] stop · ' + this.connection);
    this.active = false;
    clearInterval(this.timer);
    this.timer = -1;
    this.ws.disconnect();
    this.feed.reset();
    this.pending = 0;
    this.connection = '已暂停';
    this.samples = [];
    this.stats = new TorrentStats([]);
  }

  private start(): void {
    if (this.active || this.livePaused) return;
    if (!Number.isSafeInteger(this.downloaderId) || this.downloaderId <= 0) {
      this.loading = false;
      this.error = '下载器编号无效，请返回重新选择';
      return;
    }
    this.active = true;
    Logger.info('[Torrent] start · ' + this.downloaderId);
    this.error = '';
    this.openStream();
  }

  private openStream(): void {
    this.started = Date.now();
    this.connection = '连接中';
    this.loading = !this.rows.length;
    this.ws.connect(API.DOWNLOADER_TORRENTS_WS, (data: JsonMap) => {
      if (!this.active || this.livePaused || (data['downloader_id'] && Number(data['downloader_id']) !== this.downloaderId)) return;
      try {
        if (this.feed.accept(data, Date.now())) {
          this.connection = '实时';
          this.updated();
        } else if (!this.feed.ready && !this.pending) this.load();
      } catch {
        this.connection = '数据异常';
      }
    }, this.transmission ? 8 : 4, this.downloaderId, connected => {
      if (!this.active || this.livePaused) return;
      this.connection = connected ? (this.feed.live(Date.now()) ? '实时' : '连接中') : '重连中';
    });
    // 服务端订阅后立即送首帧。先等待首帧，避免大库首次同时解码两份全量。
    this.timer = setInterval(() => {
      const now = Date.now();
      this.ws.reconnectIfSilent(18000);
      if (!this.feed.live(now) && this.connection === '实时') this.connection = '等待刷新';
      if (!this.pending && now - this.started >= 3000 && this.feed.polling(now)) this.load();
    }, 1000);
  }

  private pauseLive(): void {
    if (this.livePaused) return;
    this.livePaused = true;
    clearInterval(this.timer);
    this.timer = -1;
    this.ws.disconnect();
    this.pending = 0;
    this.loading = false;
    this.connection = '已暂停';
  }

  private resumeLive(): void {
    this.livePaused = false;
    this.error = '';
    if (!this.active) this.start();
    else this.openStream();
  }

  private async load(): Promise<void> {
    if (this.pending || !this.active) return;
    const serial = this.feed.begin(Date.now());
    this.pending = serial;
    this.loading = true;
    try {
      const data = await Http.get<JsonMap>(API.downloaderMain(String(this.downloaderId)));
      if (this.feed.accept(data, Date.now(), serial)) {
        this.connection = this.livePaused ? '已暂停' :
          (this.ws.isConnected && this.feed.live(Date.now()) ? '实时' : '轮询');
        this.updated();
      }
    } catch {
      if (this.feed.current(serial)) {
        this.connection = this.livePaused ? '已暂停' : '离线';
        this.error = this.total ? '刷新失败，保留上次快照' : '种子列表读取失败，请检查下载器连接';
        this.loading = false;
      }
    } finally {
      if (this.pending === serial) this.pending = 0;
    }
  }

  private updated(): void {
    this.loading = false;
    this.error = '';
    this.total = this.feed.rows.length;
    this.stats = new TorrentStats(this.feed.rows);
    this.samples = this.samples.slice(-29).concat([this.stats]);
    this.rows = this.filter.apply(this.feed.rows);
    if (this.current) {
      const id = this.current.identity;
      this.current = this.feed.rows.find(item => item.identity === id) ?? null;
      if (!this.current && this.panel === TorrentPanel.Inspector) this.visible = false;
    }
    this.pruneSelection();
  }

  private apply(filter: TorrentFilter): void {
    this.filter = filter;
    this.rows = filter.apply(this.feed.rows);
    this.pruneSelection();
    if (this.rows.length) this.scroller.scrollToIndex(0);
  }

  private switchTo(device: Downloader): void {
    this.visible = false;
    if (Number(device.id) === this.downloaderId) return;
    this.stop();
    this.downloaderId = Number(device.id);
    this.transmission = device.clientType === 'transmission';
    this.name = device.name;
    this.endSelection();
    this.filter = new TorrentFilter();
    this.current = null;
    this.total = 0;
    this.rows = [];
    this.start();
  }

  private open(panel: TorrentPanel): void {
    if (panel === TorrentPanel.Filters) this.choices = new TorrentChoices(this.feed.rows,
        host => this.siteMatcher.display(host));
    this.panel = panel;
    this.visible = true;
  }

  private pruneSelection(): void {
    if (!this.selection.size) return;
    const kept = selectedRows(this.rows, this.selection);
    if (kept.length !== this.selection.size) this.selection = new Set(kept.map(row => row.identity));
  }

  private endSelection(): void {
    this.selecting = false;
    this.selection = new Set();
  }

  private select(item: Torrent): void {
    if (this.selecting) {
      const next = new Set<string>(this.selection);
      if (next.has(item.identity)) next.delete(item.identity);
      else next.add(item.identity);
      this.selection = next;
    } else {
      this.current = item;
      if (!this.wide) this.open(TorrentPanel.Inspector);
    }
  }

  @Builder
  private torrentSwipeStart(item: Torrent) {
    ListSwipeAction('详情', false, this.selecting, () => performSwipeAction(this.scroller, () => this.showTorrentDetail(item)))
  }

  @Builder
  private torrentSwipeEnd(item: Torrent) {
    ListSwipeAction('操作', false, this.selecting, () => performSwipeAction(this.scroller, () => this.showTorrentActions(item)))
  }

  private showTorrentDetail(item: Torrent): void {
    this.current = item;
    if (!this.wide) this.open(TorrentPanel.Inspector);
  }

  private showTorrentActions(item: Torrent): void {
    this.current = item;
    this.endSelection();
    this.actions();
  }

  private actions(): void {
    this.targets = this.selecting ? selectedRows(this.rows, this.selection) : (this.current ? [this.current] : []);
    if (!this.targets.length) return;
    this.targetDevice = this.downloaderId;
    this.open(TorrentPanel.Actions);
  }

  private valid(): boolean {
    if (!this.active || this.downloaderId !== this.targetDevice || !this.feed.ready || this.error ||
      !this.targets.length || !['实时', '轮询'].includes(this.connection)) return false;
    const existing = new Set(this.feed.rows.map(row => row.identity));
    return this.targets.every(row => existing.has(row.identity));
  }

  private changeColumn(label: string, show: boolean): void {
    this.columns = TABLE_COLUMNS.filter(col => label === col ? show : this.columns.includes(col));
    Prefs.setJson('torrent_columns', this.columns).catch(() =>
      this.getUIContext().getPromptAction().showToast({ message: '列设置仅本次有效' }));
  }

  onBackPress(): boolean {
    if (this.visible) {
      this.visible = false;
      return true;
    }
    if (this.selecting) {
      this.endSelection();
      return true;
    }
    return false;
  }

  @Builder
  private sheet() {
    if (this.panel === TorrentPanel.Filters) {
      TorrentFilterSheet({ draft: this.filter.copy(), choices: this.choices, close: () => this.visible = false,
        apply: filter => {
          this.visible = false;
          this.apply(filter);
        } })
    } else if (this.panel === TorrentPanel.Devices) {
      Column({ space: 12 }) {
        Row() {
          Text('切换下载器').fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
          Blank()
          ActionLink({ label: '取消', inline: true, action: () => this.visible = false })
        }.width('100%')
        List({ space: 10 }) {
          ForEach(this.devices, (item: Downloader) => {
            ListItem() {
              ActionLink({ label: (item.clientType === 'transmission' ? 'Tr · ' : 'Qb · ') + item.name,
                selected: Number(item.id) === this.downloaderId, action: () => this.switchTo(item) })
            }
          }, (item: Downloader) => item.id)
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(103) })
      }.constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding(16)
    } else if (this.panel === TorrentPanel.Columns) {
      Column({ space: 10 }) {
        FormHeader({ title: '表格列', actionLabel: '完成', close: () => this.visible = false })
        Scroll() {
          Column({ space: 10 }) {
            ForEach(TABLE_COLUMNS, (label: string) => {
              FormSwitch({ label: label, checked: this.columns.includes(label),
                change: v => this.changeColumn(label, v) })
            }, (label: string) => label)
          }
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(105) })
      }.width('100%').padding(16)
    } else if (this.panel === TorrentPanel.Actions) {
      TorrentActions({ targets: this.targets, tr: this.transmission, deviceId: this.downloaderId, deviceName: this.name,
        close: () => this.visible = false, valid: () => this.valid(), saved: message => {
          this.visible = false;
          this.endSelection();
          this.getUIContext().getPromptAction().showToast({ message: message });
          this.load();
        } })
    } else if (this.current) {
      TorrentInspector({ item: this.current, deviceId: this.downloaderId, matcher: this.siteMatcher, close: () => this.visible = false,
        operate: () => this.actions() })
    }
  }

  @Builder
  private rate(up: boolean) {
    Row({ space: 4 }) {
      Text(up ? '↑' : '↓').fontSize(16).fontWeight(FontWeight.Bold)
        .fontColor(up ? AppTheme.success : AppTheme.currentAccent)
      Text(this.connection === '实时' || this.connection === '轮询' || this.livePaused ?
        formatSpeed(up ? this.stats.upload : this.stats.download) : '—')
        .fontColor(AppTheme.currentTextPrimary).fontWeight(FontWeight.Medium)
        .maxFontSize(13).minFontSize(10).maxLines(1).layoutWeight(1)
      if (this.samples.length > 1 && (this.connection === '实时' || this.connection === '轮询')) {
        Polyline().width(52).height(20).points(speedCurve(this.samples.map(s => up ? s.upload : s.download)))
          .stroke(up ? AppTheme.success : AppTheme.currentAccent).strokeWidth(1.5).fill(Color.Transparent)
      }
    }.layoutWeight(1)
  }

  @Builder
  private statusBar() {
    Column({ space: 5 }) {
      Row({ space: 12 }) {
        this.rate(false)
        Divider().vertical(true).height(16).color(AppTheme.currentBorder)
        this.rate(true)
        ActionLink({ label: this.livePaused ? '继续实时' : '暂停实时', inline: true, compact: true,
          selected: !this.livePaused, disabled: !this.downloaderId,
          action: () => this.livePaused ? this.resumeLive() : this.pauseLive() })
      }.width('100%')
      Row({ space: 8 }) {
        Circle({ width: 7, height: 7 }).fill(this.connection === '实时' ? AppTheme.success : AppTheme.warning)
        Text(this.connection).fontSize(11).fontColor(AppTheme.currentTextSecondary)
        Blank()
        Text('下载 ' + this.stats.downloading).fontSize(11).fontColor(AppTheme.currentTextSecondary)
        Text('做种 ' + this.stats.seeding).fontSize(11).fontColor(AppTheme.currentTextSecondary)
        Text('停止 ' + this.stats.stopped).fontSize(11).fontColor(AppTheme.currentTextSecondary)
        Text(this.rows.length + ' / ' + this.total).fontSize(11).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
      }.width('100%')
    }.width('100%').padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
  }

  @Builder
  private torrentToolbar() {
    Row({ space: 6 }) {
      Button('‹').type(ButtonType.Circle).width(40).height(40).fontSize(28)
        .backgroundColor(Color.Transparent).fontColor(AppTheme.currentTextPrimary)
        .accessibilityText('返回').onClick(() => router.back())
      Text(this.name + (this.devices.length > 1 ? ' ▾' : '')).fontWeight(FontWeight.Bold).fontSize(17)
        .fontColor(AppTheme.currentTextPrimary).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .onClick(() => { if (this.devices.length > 1) this.open(TorrentPanel.Devices); })
      if (this.wide) {
        ActionLink({ label: '表格列', inline: true, action: () => this.open(TorrentPanel.Columns) })
      }
      ActionLink({ label: this.selecting ? '完成' : '多选', inline: true, action: () => {
        if (this.selecting) this.endSelection();
        else this.selecting = true;
      } })
      ActionLink({ label: this.loading ? '刷新中' : '刷新', disabled: this.loading || !this.downloaderId,
        inline: true, compact: true, action: () => this.load() })
    }.width('100%').padding({ left: 4, right: 12 })
    Row() {
      this.statusBar()
    }.width('100%').padding({ left: 12, right: 12 })
    Row({ space: 8 }) {
      TextInput({ placeholder: '搜索种子名称', text: this.filter.query }).layoutWeight(1).height(36)
        .fontSize(14).fontColor(AppTheme.currentTextPrimary).placeholderColor(AppTheme.currentTextMuted)
        .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
        .cancelButton({ style: CancelButtonStyle.INPUT }).onChange(value => {
          const filter = this.filter.copy();
          filter.query = value;
          this.apply(filter);
        })
      ActionLink({ label: '筛选', inline: true, selected: this.filter.advanced,
        action: () => this.open(TorrentPanel.Filters) })
    }.padding({ left: 12, right: 12 }).width('100%')
    Scroll() {
      Row({ space: 6 }) {
        ForEach(TORRENT_STATES, (label: string, index: number) => {
          Text(label).fontSize(12).fontWeight(this.filter.state === index ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.filter.state === index ? AppTheme.onAccent : AppTheme.currentTextSecondary)
            .padding({ left: 10, right: 10, top: 8, bottom: 8 }).borderRadius(AppTheme.radiusButton)
            .backgroundColor(this.filter.state === index ? AppTheme.currentAccent : AppTheme.currentSurface)
            .onClick(() => {
              const filter = this.filter.copy();
              filter.state = index;
              this.apply(filter);
            })
        }, (label: string) => label)
      }.padding({ left: 12, right: 12 })
    }.scrollable(ScrollDirection.Horizontal).width('100%').scrollBar(BarState.Off).align(Alignment.Start)
  }

  @Builder
  private list() {
    if (this.wide) {
      Scroll() {
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            Text('名称').layoutWeight(1).fontSize(13).fontColor(AppTheme.currentTextMuted)
            ForEach(this.columns, (label: string) => {
              Text(label).fontSize(13).fontColor(AppTheme.currentTextMuted).width(78).textAlign(TextAlign.End)
            }, (label: string) => label)
          }.padding({ left: 12, right: 12 }).width('100%')
          this.torrentRows()
        }.height('100%').constraintSize({ minWidth: '100%' }).width(260 + this.columns.length * 84)
      }.scrollable(ScrollDirection.Horizontal).align(Alignment.Start).layoutWeight(1).height('100%')
    } else {
      this.torrentRows()
    }
  }

  @Builder
  private torrentRows() {
    ListRefresh({ refresh: async () => { await this.load(); } }) {
    List({ space: 8, scroller: this.scroller }) {
      Repeat<Torrent>(this.rows).each((row: RepeatItem<Torrent>) => {
        ListItem() {
          Row({ space: 6 }) {
            if (this.selecting) {
              Text(this.selection.has(row.item.identity) ? '✓' : '○').fontSize(20).fontColor(AppTheme.currentAccent)
                .width(24).textAlign(TextAlign.Center)
            }
            if (this.wide) {
              Text(row.item.name).fontSize(13).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              ForEach(this.columns, (label: string) => {
                TorrentCell({ row: row.item, field: label, siteName: this.trackerSiteName(row.item) }).width(78)
              }, (label: string) => label)
            } else {
              TorrentTile({ torrent: row.item, siteName: this.trackerSiteName(row.item) }).layoutWeight(1)
            }
          }.width('100%').constraintSize({ minHeight: 44 })
          .backgroundColor(this.wide && this.current?.identity === row.item.identity ? AppTheme.accentLight : Color.Transparent)
        }.onClick(() => this.select(row.item)).gesture(LongPressGesture().onAction(() => {
          this.showTorrentActions(row.item);
        })).swipeAction({ start: this.torrentSwipeStart(row.item), end: this.torrentSwipeEnd(row.item), edgeEffect: SwipeEdgeEffect.Spring })
      }).key((item: Torrent) => item.identity).virtualScroll()
    }.cachedCount(4).scrollBar(BarState.Auto).width('100%').height('100%')
    .padding({ left: 12, right: 12, bottom: 8 })
    }
  }

  build() {
    Column({ space: 10 }) {
      this.torrentToolbar()
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger)
      }
      if (this.selecting) {
        Row({ space: 8 }) {
          Text('已选 ' + this.selection.size).fontSize(13).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
          ActionLink({ label: '全选结果', inline: true, action: () => this.selection = new Set(this.rows.map(t => t.identity)) })
          ActionLink({ label: '清空', inline: true, action: () => this.selection = new Set() })
          ActionLink({ label: '操作', inline: true, selected: true, disabled: !this.selection.size, action: () => this.actions() })
        }.width('100%').padding({ left: 12, right: 12 })
      }
      if (this.rows.length && this.wide) {
        Row({ space: 12 }) {
          this.list()
          Column() {
            if (this.current) {
              Scroll() {
                TorrentInspector({ item: this.current, deviceId: this.downloaderId, wide: true,
                  close: () => this.current = null, operate: () => {
                    this.endSelection();
                    this.actions();
                  } })
              }.align(Alignment.Top).height('100%')
            } else {
              EmptyView('选择种子查看详情')
            }
          }.width(320).height('100%').backgroundColor(AppTheme.currentCardBackground)
          .borderRadius(AppTheme.radiusCard)
        }.width('100%').layoutWeight(1).alignItems(VerticalAlign.Top).padding({ right: 12 })
      } else if (this.rows.length) {
        this.list()
      } else if (this.loading) {
        LoadingView()
      } else if (!this.total && !this.error) {
        ListRefresh({ refresh: async () => { await this.load(); } }) { EmptyView('暂无种子') }
      } else if (this.total) {
        ListRefresh({ refresh: async () => { await this.load(); } }) {
          Column() {
            EmptyView('当前筛选无结果')
            ActionLink({ label: '重置筛选', inline: true, action: () => this.apply(new TorrentFilter()) })
          }
        }
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
    .padding({ top: SafeArea.topPadding + 4, bottom: SafeArea.bottomPadding })
    .onAreaChange((_, area) => this.wide = Number(area.width) >= 880)
    .bindSheet(this.visible, this.sheet(), { radius: AppTheme.sheetRadius, height: SheetSize.FIT_CONTENT, showClose: false,
      backgroundColor: AppTheme.currentCardBackground, dragBar: false,
      onDisappear: () => { this.visible = false; this.targets = []; } })
  }
}
