import { promptAction, router } from '@kit.ArkUI';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { WsClient } from '../common/WsClient';
import { ScreenshotService, ScreenshotTarget } from '../common/Screenshot';
import { ActionLink, confirmAction, MoreIconButton } from '../components/PageControls';
import { downloaderFlag, downloaderSummary, downloaderTotalSpeed, DownloaderStatus, DownloaderTotalSpeed } from '../model/DownloaderStatus';
import { PreloadService } from '../common/PreloadService';
import { Downloader, DownloaderSpeedData } from '../model/Models';
import { AppTheme } from '../common/AppTheme';
import { EmptyView, ErrorView, LoadingView, formatSize, formatSpeed } from '../components/Widgets';
import { SafeArea } from '../common/SafeArea';
import { TrackerDomainSheet } from '../components/TrackerDomainSheet';
import { DownloaderPreferencesSheet } from '../components/DownloaderPreferencesSheet';
import { DownloaderEditor } from '../components/DownloaderEditor';
import { CategorySheet } from '../components/CategorySheet';
import { PushTorrentSheet } from '../components/PushTorrentSheet';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

enum DownloadPanel {
  Push, Edit, Categories, Preferences, Domains, Active, Repeat, Remove, Limit
}

type JsonMap = Record<string, Object>;

@ComponentV2
struct DownloaderCardItem {
  @Require @Param downloader: Downloader;
  @Require @Param speed: DownloaderSpeedData | undefined;
  @Param privacy: boolean = false;
  @Param capturing: boolean = false;
  @Event onPanel: (panel: DownloadPanel, downloader: Downloader) => void = () => {};
  @Local menuVisible: boolean = false;

  private typeColor(): string {
    return this.downloader.clientType === 'transmission' ? AppTheme.transmission : AppTheme.currentAccent;
  }

  private typeLabel(): string {
    return this.downloader.clientType === 'transmission' ? 'TR' : 'QB';
  }

  private get online(): boolean {
    return this.downloader.isActive && this.speed?.available === true;
  }

  private isUploading(): boolean {
    return this.speed !== undefined && this.speed.info.uploadSpeed > 0;
  }

  private isDownloading(): boolean {
    return this.speed !== undefined && this.speed.info.downloadSpeed > 0;
  }

  private stateLabel(): string {
    if (!this.downloader.isActive) return '已停用';
    if (!this.speed) return '等待实时连接';
    return this.speed.online ? '暂未收到速度数据' : '下载器离线';
  }

  private openTorrents(): void {
    router.pushUrl({ url: 'pages/TorrentsPage', params: {
      'id': Number(this.downloader.id), 'name': this.downloader.name, 'clientType': this.downloader.clientType
    } as JsonMap });
  }

  private freeSpace(): number {
    return this.speed !== undefined ? this.speed.info.freeSpace : 0;
  }

  private ratio(): number {
    return this.speed !== undefined ? this.speed.info.ratio : 0;
  }

  /** 测试下载器连接（GET 请求） */
  private async testConn(): Promise<void> {
    try {
      const result = await Http.get<Record<string, Object>>(API.downloaderTest(this.downloader.id));
      const version = String(result?.['version'] ?? '');
      promptAction.showToast({ message: version.length > 0 ? `${this.downloader.name} 连接成功 (${version})` : `${this.downloader.name} 连接成功` });
    } catch (e) {
      promptAction.showToast({ message: `${this.downloader.name} 连接失败` });
    }
  }

  build() {
    Row({ space: 0 }) {
      // 左侧类型色条（渐变，在线时更亮）
      Column()
        .width(4)
        .constraintSize({ minHeight: 100 })
        .alignSelf(ItemAlign.Stretch)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: this.online
            ? [[this.typeColor(), 0], [AppTheme.tint(this.typeColor(), '99'), 1]]
            : [[AppTheme.textDisabled, 0], [AppTheme.tint(AppTheme.textDisabled, '66'), 1]]
        })
        .borderRadius({ topLeft: AppTheme.radiusCard, bottomLeft: AppTheme.radiusCard })

      // 卡片内容
      Column({ space: 10 }) {
        // 头部：类型徽章 + 名称 + 在线标识
        Row({ space: 10 }) {
          // 类型徽章（渐变圆形 + 图标）
          Column() {
            Text(this.typeLabel()).fontSize(13).fontWeight(FontWeight.Bold).fontColor(Color.White)
          }
          .width(38)
          .height(38)
          .justifyContent(FlexAlign.Center)
          .borderRadius(19)
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: [[this.typeColor(), 0], [AppTheme.tint(this.typeColor(), 'CC'), 1]]
          })
          .shadow({ radius: 8, color: AppTheme.tint(this.typeColor(), '40'), offsetY: 2 })

          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text(this.capturing ? '下载器' : this.downloader.name || this.typeLabel() + ' #' + this.downloader.id)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppTheme.currentTextPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)

              // LIVE 徽标（在线且传输中）
              if (this.online && (this.isUploading() || this.isDownloading())) {
                Row({ space: 3 }) {
                  Circle({ width: 5, height: 5 })
                    .fill(AppTheme.success)
                  Text('LIVE')
                    .fontSize(8)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(AppTheme.success)
                }
                .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                .borderRadius(4)
                .backgroundColor(AppTheme.successLight)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text((this.downloader.isActive ? '已启用' : '已停用') + ' · ' +
              (this.downloader.participates ? '参与辅种' : '不参与辅种') +
              (this.online && this.speed?.info.alternativeSpeedEnabled ? ' · 备用限速' : ''))
              .fontSize(12).fontColor(AppTheme.currentTextSecondary)
            if (!this.capturing && !this.privacy && this.downloader.url) {
              Text(this.downloader.url).fontSize(11).fontColor(AppTheme.currentTextMuted)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // ⋯ 操作菜单
          MoreIconButton({ label: '下载器操作', buttonForeground: AppTheme.currentTextSecondary,
            action: () => this.showDownloaderMenu() })

          // 连接状态圆点
          if (this.online) {
            Stack() {
              Circle({ width: 12, height: 12 })
                .fill(AppTheme.tint(AppTheme.success, '26'))
              Circle({ width: 7, height: 7 })
                .fill(AppTheme.success)
            }
            .width(12)
            .height(12)
          } else {
            Circle({ width: 7, height: 7 })
              .fill(AppTheme.textDisabled)
          }
        }
        .width('100%')

        // 实时数据面板
        this.livePanel()
      }
      .padding({ left: 12, right: 12, top: 12, bottom: 12 })
      .layoutWeight(1)
    }
    .borderRadius(AppTheme.radiusCard)
    .clip(true)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: this.online ? AppTheme.tint(this.typeColor(), '33') : AppTheme.currentBorder })
    .shadow({ radius: this.online ? 12 : 6, color: this.online ? AppTheme.tint(this.typeColor(), '14') : '#0A000000', offsetY: 3 })
    .width('100%')
    .onClick(() => this.openTorrents())
    .gesture(LongPressGesture().onAction(() => this.showDownloaderMenu()))
    .bindSheet(this.menuVisible, this.downloaderMenuSheet(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT, showClose: true,
      backgroundColor: AppTheme.currentCardBackground,
      dragBar: false,
      onDisappear: () => {
        this.menuVisible = false;
      }
    })
  }

  /** 下载器操作菜单：bindSheet 底部菜单（1:1 对应 downloader_card_menu.dart） */
  private showDownloaderMenu(): void {
    this.menuVisible = true;
  }

  /** 辅种（带确认） */
  private repeatDownloader(): void {
    AlertDialog.show({
      title: '确认执行辅种',
      message: `确定对下载器「${this.downloader.name}」执行辅种任务吗？`,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '执行',
        action: () => {
          Http.get<Object>(`${API.DOWNLOADER_REAPEAT}/${this.downloader.id}`)
            .then(() => promptAction.showToast({ message: `${this.downloader.name} 辅种任务已执行` }))
            .catch(() => promptAction.showToast({ message: `${this.downloader.name} 辅种执行失败` }));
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

  /** 下载器菜单 sheet 内容 */
  @Builder
  private downloaderMenuSheet() {
    Scroll() {
      Column({ space: 2 }) {
        Text(this.downloader.name || this.typeLabel() + ' #' + this.downloader.id)
          .fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
          .padding({ left: 16, top: 14, right: 48, bottom: 10 }).width('100%')
        this.menuRow('种子管理', AppTheme.currentTextPrimary, () => this.openTorrents())
        this.menuRow('推送种子', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Push, this.downloader))
        this.menuRow('编辑下载器', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Edit, this.downloader))
        if (this.downloader.clientType !== 'transmission') {
          this.menuRow('内置 RSS', AppTheme.currentTextPrimary, () => {
            router.pushUrl({ url: 'pages/QbRssPage', params: { 'id': this.downloader.id } as JsonMap });
          })
          this.menuRow('分类与标签', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Categories, this.downloader))
        }
        this.menuRow('下载器偏好', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Preferences, this.downloader))
        this.menuRow('替换 Tracker 域名', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Domains, this.downloader))
        this.menuRow('测试连接', AppTheme.currentTextPrimary, () => this.testConn())
        this.menuRow('执行辅种', AppTheme.currentTextPrimary, () => this.repeatDownloader())
        Divider().color(AppTheme.currentBorder)
        this.menuRow(this.downloader.isActive ? '停用下载器' : '启用下载器', AppTheme.currentTextPrimary,
          () => this.onPanel(DownloadPanel.Active, this.downloader))
        this.menuRow(this.downloader.participates ? '不参与辅种' : '参与辅种', AppTheme.currentTextPrimary,
          () => this.onPanel(DownloadPanel.Repeat, this.downloader))
        if (this.online && this.speed?.info.alternativeSpeedKnown) {
          this.menuRow(this.speed?.info.alternativeSpeedEnabled ? '关闭备用限速' : '开启备用限速',
            AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Limit, this.downloader))
        }
        this.menuRow('删除下载器', AppTheme.danger, () => this.onPanel(DownloadPanel.Remove, this.downloader))
      }.width('100%').padding({ bottom: SafeArea.bottomPadding + 12 })
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).align(Alignment.Top)
  }

  @Builder
  private livePanel() {
    Column({ space: 10 }) {
      // 固定最小高度，避免有/无数据切换时卡片高度突变导致列表跳动
      if (this.online) {
        // 主指标行：已上传/已下载（累计 + 实时速度大字 + 限速指示）
        Row({ space: 10 }) {
          DownloaderRate({ speed: this.speed!, up: true }).layoutWeight(1)
          DownloaderRate({ speed: this.speed!, up: false }).layoutWeight(1)
        }
        .width('100%')

        // 额外指标行（药丸标签）
        Row({ space: 6 }) {
          DownloaderMetric({ icon: '🔥', label: '活跃', value: String(this.speed!.info.activeTorrentCount),
            color: AppTheme.currentAccent }).layoutWeight(1)
          DownloaderMetric({ icon: '📦', label: '总数', value: String(this.speed!.info.totalTorrentCount),
            color: AppTheme.currentTextMuted }).layoutWeight(1)
          if (this.freeSpace() > 0) {
            DownloaderMetric({ icon: '💾', label: '剩余', value: formatSize(this.freeSpace()),
              color: AppTheme.currentTextMuted }).layoutWeight(1)
          }
          if (this.ratio() > 0) {
            DownloaderMetric({ icon: '⚖️', label: '分享率', value: this.ratio().toFixed(2),
              color: AppTheme.violet }).layoutWeight(1)
          }
        }
        .width('100%')
      } else {
        // 无实时数据：等待连接提示（与有数据面板高度一致，避免跳动）
        Column({ space: 8 }) {
          Column() {
            Text('📡')
              .fontSize(26)
              .opacity(0.35)
          }
          .width(48)
          .height(48)
          .justifyContent(FlexAlign.Center)
          .borderRadius(24)
          .backgroundColor(AppTheme.tint(this.typeColor(), '0D'))
          .border({ width: 1, color: AppTheme.tint(this.typeColor(), '1A') })

          Text(this.stateLabel())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.currentTextSecondary)
          Text(this.downloader.isActive ? '连接后显示实时速度与累计流量' : '启用后恢复实时状态更新')
            .fontSize(10)
            .fontColor(AppTheme.currentTextMuted)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .height(120)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 132 })
    .padding(AppTheme.spaceInner)
    .borderRadius(12)
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: [[AppTheme.tint(this.typeColor(), '0C'), 0], [AppTheme.tint(this.typeColor(), '04'), 1]]
    })
    .border({ width: 0.5, color: AppTheme.tint(this.typeColor(), '1A') })
  }

}

// 动态值由子组件订阅。普通 @Builder 的字符串入参只在首次构建时求值。
@ComponentV2
struct DownloaderRate {
  @Require @Param speed: DownloaderSpeedData;
  @Require @Param up: boolean;

  private get rate(): number { return this.up ? this.speed.info.uploadSpeed : this.speed.info.downloadSpeed; }
  private get limit(): number { return this.up ? this.speed.info.uploadLimit : this.speed.info.downloadLimit; }
  private get tint(): string { return this.up ? AppTheme.currentAccent : AppTheme.danger; }

  build() {
    Column({ space: 8 }) {
      Row({ space: 4 }) {
        Text(this.up ? '↑' : '↓').fontSize(12).fontWeight(FontWeight.Bold)
          .fontColor(this.rate > 0 ? this.tint : AppTheme.textDisabled)
        Text(this.up ? '上传' : '下载').fontSize(11).fontColor(AppTheme.currentTextMuted)
        Blank()
        if (this.limit > 0) {
          Text('🔒').fontSize(9)
        }
      }.width('100%')
      Text(formatSpeed(this.rate)).fontSize(16).fontWeight(FontWeight.Bold)
        .fontColor(this.rate > 0 ? this.tint : AppTheme.currentTextPrimary).maxLines(1)
      Text('累计 ' + formatSize(this.up ? this.speed.info.uploadedSession : this.speed.info.downloadedSession))
        .fontSize(11).fontColor(AppTheme.currentTextMuted).maxLines(1)
      Text(this.limit > 0 ? '限速 ' + formatSpeed(this.limit) : '不限速').fontSize(11)
        .fontColor(this.limit > 0 ? AppTheme.warning : AppTheme.currentTextMuted).maxLines(1)
    }.width('100%').padding(10).borderRadius(AppTheme.radiusCard)
    .backgroundColor(this.rate > 0 ? AppTheme.tint(this.tint, '0C') : AppTheme.currentBackground)
    .border({ width: 1, color: this.rate > 0 ? AppTheme.tint(this.tint, '26') : AppTheme.currentBorder })
  }
}

@ComponentV2
struct DownloaderMetric {
  @Require @Param icon: string;
  @Require @Param label: string;
  @Require @Param value: string;
  @Require @Param color: string;

  build() {
    Row({ space: 4 }) {
      Text(this.icon).fontSize(11)
      Column({ space: 1 }) {
        Text(this.label).fontSize(10).fontColor(AppTheme.currentTextMuted)
        Text(this.value).fontSize(11).maxLines(1).minFontSize(9).maxFontSize(11)
          .fontColor(this.color).fontWeight(FontWeight.Bold)
      }.alignItems(HorizontalAlign.Start)
    }.width('100%').padding({ left: 3, right: 3, top: 5, bottom: 5 })
    .borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.tint(this.color, '0D'))
    .border({ width: 0.5, color: AppTheme.tint(this.color, '1A') }).justifyContent(FlexAlign.Center)
  }
}

@ComponentV2
export struct DownloadsPage {
  @Param refreshRevision: number = 0;
  @Param active: boolean = true;
  @Param privacy: boolean = false;
  @Param capturing: boolean = false;

  @Monitor('refreshRevision')
  autoRefresh(): void {
    if (this.active && !this.loading && !this.pushVisible && !this.busy) this.load(true);
  }

  @Local downloaders: Downloader[] = [];
  @Local pushVisible: boolean = false;
  @Local panel: DownloadPanel = DownloadPanel.Push;
  @Local listVersion: number = 0;
  private serial: number = 0;
  @Local pushTarget: Downloader | null = null;
  @Local loading: boolean = true;
  @Local error: string = '';
  @Local wsConnected: boolean = false;
  @Local realtimePaused: boolean = false;
  @Local speedMap: Map<string, DownloaderSpeedData> = new Map();
  @Local busy: boolean = false;
  private alive: boolean = false;
  private status: DownloaderStatus = new DownloaderStatus();
  private wsClient: WsClient | null = null;
  private expiryTimer: number = -1;
  private lastFrame: number = 0;
  private scroller: ListScroller = new ListScroller();
  private screenshotTarget: ScreenshotTarget = new ScreenshotTarget('harvest-downloaders', this.scroller);

  aboutToAppear(): void {
    this.alive = true;
    ScreenshotService.register(3, this.screenshotTarget);
    this.downloaders = PreloadService.getDownloaders();
    this.loading = !PreloadService.ready;
    this.visibilityChanged();
  }

  aboutToDisappear(): void {
    this.alive = false;
    ScreenshotService.unregister(3, this.screenshotTarget);
    this.serial++;
    this.disconnectWs();
  }

  @Monitor('active')
  visibilityChanged(): void {
    if (!this.alive) return;
    if (!this.active) {
      this.disconnectWs();
      return;
    }
    if (!this.pushVisible && !this.busy) this.load(!this.loading);
    this.connectWs();
  }

  private async load(silent: boolean = false): Promise<void> {
    const request = ++this.serial;
    if (!silent) {
      this.loading = true;
      this.error = '';
    }
    try {
      const raw = await Http.get<Object>(API.DOWNLOADER_LIST);
      if (request !== this.serial) return;
      if (!Array.isArray(raw)) throw new Error('下载器列表格式异常');
      const list = (raw as JsonMap[]).map(Downloader.fromJson);
      this.downloaders = list;
      this.listVersion++;
      this.speedMap = this.status.snapshot(list, Date.now());
      this.error = '';
      PreloadService.updateDownloaders(list);
    } catch (e) {
      if (request !== this.serial) return;
      if (silent) promptAction.showToast({ message: '下载器列表刷新失败' });
      if (!silent) {
        this.error = '下载器列表加载失败';
      }
    } finally {
      if (request === this.serial) {
        this.loading = false;
      }
    }
  }

  private connectWs(): void {
    if (!this.active || this.wsClient || this.realtimePaused) return;
    this.lastFrame = Date.now();
    this.wsClient = new WsClient();
    this.wsClient.connect(API.DOWNLOADER_STATUS_WS, (data: JsonMap) => {
      this.lastFrame = Date.now();
      this.status.update(this.downloaders, data, this.lastFrame);
      this.speedMap = this.status.snapshot(this.downloaders, Date.now());
    }, 2, 0, connected => {
      this.wsConnected = connected;
      if (!connected) this.clearSpeeds();
    });
    this.expiryTimer = setInterval(() => {
      const now = Date.now();
      if (this.downloaders.some(item => item.isActive) && this.wsClient?.reconnectIfSilent(18000)) {
        this.disconnectWs();
        this.connectWs();
        return;
      }
      const current = this.status.snapshot(this.downloaders, now);
      if (current.size !== this.speedMap.size) this.speedMap = current;
    }, 2000);
  }

  private toggleRealtime(): void {
    if (this.realtimePaused) this.resumeRealtime();
    else this.pauseRealtime();
  }

  @Builder
  private downloaderSwipeStart(item: Downloader) {
    ListSwipeAction('编辑', false, this.busy, () => performSwipeAction(this.scroller, () => this.operate(DownloadPanel.Edit, item)))
  }

  @Builder
  private downloaderSwipeEnd(item: Downloader) {
    ListSwipeAction(this.realtimePaused ? '继续实时' : '暂停实时', false, this.busy,
      () => performSwipeAction(this.scroller, () => this.toggleRealtime()))
  }

  private totalSpeed(): DownloaderTotalSpeed {
    return downloaderTotalSpeed(this.downloaders, this.speedMap);
  }

  private clearSpeeds(): void {
    this.status.clear();
    this.speedMap = new Map();
  }

  private pauseRealtime(): void {
    this.realtimePaused = true;
    this.disconnectWs(true);
  }

  private resumeRealtime(): void {
    this.realtimePaused = false;
    this.connectWs();
    this.load(true);
  }

  private disconnectWs(preserve: boolean = false): void {
    clearInterval(this.expiryTimer);
    this.expiryTimer = -1;
    this.wsClient?.disconnect();
    this.wsClient = null;
    this.wsConnected = false;
    if (!preserve) this.clearSpeeds();
  }

  private async operate(panel: DownloadPanel, item: Downloader): Promise<void> {
    if (this.busy || this.pushVisible || !this.active) return;
    if ([DownloadPanel.Push, DownloadPanel.Edit, DownloadPanel.Categories, DownloadPanel.Preferences,
      DownloadPanel.Domains].includes(panel)) {
      this.panel = panel;
      this.pushTarget = item;
      this.pushVisible = true;
      return;
    }
    this.busy = true;
    const path = API.DOWNLOADER_LIST + '/' + item.id;
    const prompt = this.getUIContext().getPromptAction();
    try {
      if (panel === DownloadPanel.Limit) {
        const current = this.speedMap.get(item.id);
        if (!current?.available || !current.info.alternativeSpeedKnown) throw new Error('未获取限速模式');
        const enabled = !current.info.alternativeSpeedEnabled;
        const result = await Http.get<JsonMap>(API.DOWNLOADER_TOGGLE_LIMIT + item.id, { 'state': String(enabled) });
        if (result?.['enabled'] !== enabled) throw new Error('未确认开启状态');
        if (!this.alive) return;
        this.clearSpeeds();
        prompt.showToast({ message: enabled ? '已开启备用限速' : '已关闭备用限速' });
        return;
      }
      if (panel === DownloadPanel.Remove) {
        if (!await confirmAction(this.getUIContext(), '删除下载器',
          '确定删除「' + item.name + '」的连接配置？关联方案需重新选择下载器，不删除下载文件。', true)) return;
        if (!this.alive || !this.active) return;
        const affected = await Http.delete<number>(path);
        if (!affected) throw new Error('未删除');
      } else {
        const active = panel === DownloadPanel.Active;
        const result = await Http.put<JsonMap>(path, downloaderFlag(item, active));
        const updated = Downloader.fromJson(result);
        if (updated.id !== item.id || (active ? updated.isActive === item.isActive : updated.brush === item.brush)) {
          throw new Error('变更未生效');
        }
      }
      if (!this.alive) return;
      PreloadService.clear();
      await this.load(true);
      if (this.alive) prompt.showToast({ message: panel === DownloadPanel.Remove ? '已删除下载器' : '已更新下载器' });
    } catch {
      if (this.alive) prompt.showToast({ message: '操作未确认，请刷新后核对下载器状态' });
    } finally {
      this.busy = false;
    }
  }

  @Builder
  private pushSheet() {
    if (this.panel === DownloadPanel.Edit) {
      DownloaderEditor({ initial: this.pushTarget, close: () => this.pushVisible = false, saved: () => {
        this.pushVisible = false;
        PreloadService.clear();
        this.clearSpeeds();
        this.load();
      } })
    } else if (this.panel === DownloadPanel.Domains) {
      TrackerDomainSheet({ initialId: this.pushTarget?.id ?? '', downloaders: this.downloaders,
        close: () => this.pushVisible = false })
    } else if (this.panel === DownloadPanel.Preferences) {
      DownloaderPreferencesSheet({ downloaderId: this.pushTarget?.id ?? '', transmission: this.pushTarget?.clientType === 'transmission',
        close: () => this.pushVisible = false, saved: () => {
          this.pushVisible = false;
          this.clearSpeeds();
        } })
    } else if (this.panel === DownloadPanel.Categories) {
      CategorySheet({ downloaderId: this.pushTarget?.id ?? '', close: () => this.pushVisible = false })
    } else {
      PushTorrentSheet({ initialDownloader: this.pushTarget, close: () => this.pushVisible = false })
    }
  }

  build() {
    Column({ space: 8 }) {
      // 顶部状态栏与实时总速度
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Row({ space: 4 }) {
            Circle({ width: 7, height: 7 })
              .fill(this.realtimePaused ? AppTheme.warning : (this.wsConnected ? AppTheme.success : AppTheme.textDisabled))
            Text(this.realtimePaused ? '已暂停' : (this.wsConnected ? '实时连接' : '离线'))
              .fontSize(11)
              .fontColor(this.realtimePaused ? AppTheme.warning : (this.wsConnected ? AppTheme.success : AppTheme.textDisabled))
          }
          Blank()
          Text('总速度 ↓ ' + formatSpeed(this.totalSpeed().download) + ' ↑ ' + formatSpeed(this.totalSpeed().upload))
            .fontSize(12).fontColor(AppTheme.currentTextPrimary).fontWeight(FontWeight.Medium)
            .maxFontSize(12).minFontSize(9).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          ActionLink({ label: this.realtimePaused ? '继续实时' : '暂停实时', inline: true, compact: true,
            selected: !this.realtimePaused, action: () => this.realtimePaused ? this.resumeRealtime() : this.pauseRealtime() })
        }.width('100%')
        Row({ space: 6 }) {
          Text(downloaderSummary(this.downloaders)).fontSize(11).fontColor(AppTheme.currentTextSecondary)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.busy) {
            LoadingProgress().width(18).height(18).color(AppTheme.currentAccent)
          }
          ActionLink({ label: '刷新', inline: true, compact: true, disabled: this.loading || this.busy,
            action: () => this.load(true) })
          ActionLink({ label: '添加', inline: true, compact: true, selected: true, action: () => {
            this.pushTarget = null;
            this.panel = DownloadPanel.Edit;
            this.pushVisible = true;
          } })
        }.width('100%')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 4 }).enabled(!this.busy)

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
      } else if (this.downloaders.length === 0) {
        ListRefresh({ refresh: () => this.load(true) }) {
          EmptyView('暂无下载器，可添加 qBittorrent 或 Transmission')
        }
      } else {
        ListRefresh({ refresh: () => this.load(true) }) {
          List({ space: 10, scroller: this.scroller }) {
          ForEach(this.downloaders, (d: Downloader) => {
            ListItem() {
              DownloaderCardItem({
                downloader: d,
                speed: this.speedMap.get(d.id),
                privacy: this.privacy, capturing: this.capturing,
                onPanel: (panel: DownloadPanel, downloader: Downloader) => this.operate(panel, downloader)
              })
            }.swipeAction({ start: this.downloaderSwipeStart(d), end: this.downloaderSwipeEnd(d), edgeEffect: SwipeEdgeEffect.Spring })
          }, (d: Downloader) => `${d.id}-${this.listVersion}`)
        }
        .id(this.screenshotTarget.id).enabled(!this.busy)
        .listDirection(Axis.Vertical)
        .scrollBar(BarState.Auto)
        .padding({ left: 12, right: 12, bottom: 80 })
          .width('100%')
          .height('100%')
        }
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.pushVisible, this.pushSheet(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT, showClose: false,
      onDisappear: () => this.pushVisible = false
    })
  }
}
