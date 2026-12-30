import { promptAction, router } from '@kit.ArkUI';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { WsClient } from '../common/WsClient';
import { Logger } from '../common/Logger';
import { PreloadService } from '../common/PreloadService';
import { Downloader, DownloaderSpeedData } from '../model/Models';
import { AppTheme } from '../common/AppTheme';
import { EmptyView, ErrorView, LoadingView, formatSize, formatSpeed } from '../components/Widgets';
import { SafeArea } from '../common/SafeArea';
import { DownloaderEditor } from '../components/DownloaderEditor';
import { CategorySheet } from '../components/CategorySheet';
import { PushTorrentSheet } from '../components/PushTorrentSheet';

enum DownloadPanel {
  Push, Edit, Categories
}

/**
 * 下载器卡片（独立 @ComponentV2）：接收 downloader 与 speed 对象。
 * 配合 ForEach 速度感知 key：数据变化 → key 变化 → 卡片重建传入新 speed。
 */
@ComponentV2
struct DownloaderCardItem {
  @Require @Param downloader: Downloader;
  @Require @Param speed: DownloaderSpeedData | undefined;
  @Event onPanel: (panel: DownloadPanel, downloader: Downloader) => void = () => {};
  @Local menuVisible: boolean = false;

  private typeColor(): string {
    return this.downloader.clientType === 'transmission' ? AppTheme.transmission : AppTheme.currentAccent;
  }

  private typeLabel(): string {
    return this.downloader.clientType === 'transmission' ? 'TR' : 'QB';
  }

  private typeName(): string {
    return this.downloader.clientType === 'transmission' ? 'Transmission' : 'qBittorrent';
  }

  private get online(): boolean {
    return this.speed !== undefined;
  }

  private uploadedText(): string {
    return this.speed !== undefined ? formatSize(this.speed.info.uploadedSession) : '0 B';
  }

  private downloadedText(): string {
    return this.speed !== undefined ? formatSize(this.speed.info.downloadedSession) : '0 B';
  }

  private uploadSpeedText(): string {
    return this.speed !== undefined ? formatSpeed(this.speed.info.uploadSpeed) : '--';
  }

  private downloadSpeedText(): string {
    return this.speed !== undefined ? formatSpeed(this.speed.info.downloadSpeed) : '--';
  }

  private isUploading(): boolean {
    return this.speed !== undefined && this.speed.info.uploadSpeed > 0;
  }

  private isDownloading(): boolean {
    return this.speed !== undefined && this.speed.info.downloadSpeed > 0;
  }

  private uploadLimitText(): string {
    const limit = this.speed !== undefined ? this.speed.info.uploadLimit : 0;
    return limit > 0 ? formatSpeed(limit) : '不限速';
  }

  private downloadLimitText(): string {
    const limit = this.speed !== undefined ? this.speed.info.downloadLimit : 0;
    return limit > 0 ? formatSpeed(limit) : '不限速';
  }

  private speedLimitEnabled(): boolean {
    return this.speed !== undefined && this.speed.info.speedLimitEnabled;
  }

  private activeCount(): number {
    return this.speed !== undefined ? this.speed.info.activeTorrentCount : 0;
  }

  private totalCount(): number {
    return this.speed !== undefined ? this.speed.info.totalTorrentCount : 0;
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
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: this.online
            ? [[this.typeColor(), 0], [AppTheme.tint(this.typeColor(), '99'), 1]]
            : [[AppTheme.textDisabled, 0], [AppTheme.tint(AppTheme.textDisabled, '66'), 1]]
        })
        .borderRadius({ topLeft: 14, bottomLeft: 14 })

      // 卡片内容
      Column({ space: 10 }) {
        // 头部：类型徽章 + 名称 + 在线标识
        Row({ space: 10 }) {
          // 类型徽章（渐变圆形 + 图标）
          Column() {
            Text(this.downloader.clientType === 'transmission' ? '🧲' : '🌀')
              .fontSize(16)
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
              Text(this.downloader.name)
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

            Text(`${this.typeName()} · ${this.downloader.url}`)
              .fontSize(10)
              .fontColor(AppTheme.currentTextMuted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // ⋯ 操作菜单
          Text('⋯')
            .fontSize(14)
            .fontColor(AppTheme.currentTextMuted)
            .padding(4)
            .onClick(() => this.showDownloaderMenu())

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
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: this.online ? AppTheme.tint(this.typeColor(), '33') : AppTheme.currentBorder })
    .shadow({ radius: this.online ? 12 : 6, color: this.online ? AppTheme.tint(this.typeColor(), '14') : '#0A000000', offsetY: 3 })
    .width('100%')
    .onClick(() => {
      // 1:1 对应原项目：点击下载器卡片进入种子管理页
      router.pushUrl({
        url: 'pages/TorrentsPage',
        params: { 'id': Number(this.downloader.id), 'name': this.downloader.name } as Record<string, Object>
      });
    })
    .gesture(LongPressGesture().onAction(() => this.showDownloaderMenu()))
    .bindSheet(this.menuVisible, this.downloaderMenuSheet(), { radius: AppTheme.sheetRadius,
      height: 462,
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
    Column({ space: 2 }) {
      Text(this.downloader.name)
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.currentTextMuted)
        .padding({ left: 16, top: 14, bottom: 6 })
        .width('100%')
      this.menuRow('种子管理', AppTheme.currentTextPrimary, () => {
        router.pushUrl({
          url: 'pages/TorrentsPage',
          params: { 'id': Number(this.downloader.id), 'name': this.downloader.name } as Record<string, Object>
        });
      })
      this.menuRow('推送种子', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Push, this.downloader))
      this.menuRow('编辑下载器', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Edit, this.downloader))
      if (this.downloader.clientType !== 'transmission') {
        this.menuRow('分类与标签', AppTheme.currentTextPrimary, () => this.onPanel(DownloadPanel.Categories, this.downloader))
      }
      this.menuRow('测试连接', AppTheme.currentTextPrimary, () => this.testConn())
      this.menuRow('辅种', AppTheme.currentTextPrimary, () => this.repeatDownloader())
      this.menuRow(this.speedLimitEnabled() ? '关闭限速' : '开启限速', AppTheme.currentTextPrimary, () => {
        Http.get<Object>(`${API.DOWNLOADER_TOGGLE_LIMIT}${this.downloader.id}`, { 'state': String(!this.speedLimitEnabled()) })
          .then(() => promptAction.showToast({ message: `${this.downloader.name} 限速模式已切换` }))
          .catch(() => promptAction.showToast({ message: '限速切换失败' }));
      })
    }
    .width('100%')
    .padding({ bottom: SafeArea.bottomPadding })
  }

  @Builder
  private livePanel() {
    Column({ space: 10 }) {
      // 固定最小高度，避免有/无数据切换时卡片高度突变导致列表跳动
      if (this.online) {
        // 主指标行：已上传/已下载（累计 + 实时速度大字 + 限速指示）
        Row({ space: 10 }) {
          this.speedTile('↑', '上传', this.uploadedText(),
            this.uploadSpeedText(), AppTheme.currentAccent, this.isUploading(),
            this.uploadLimitText(), this.speedLimitEnabled())
          this.speedTile('↓', '下载', this.downloadedText(),
            this.downloadSpeedText(), AppTheme.danger, this.isDownloading(),
            this.downloadLimitText(), this.speedLimitEnabled())
        }
        .width('100%')

        // 额外指标行（药丸标签）
        Row({ space: 6 }) {
          this.metricPill('🔥', '活跃', `${this.activeCount()}`, AppTheme.currentAccent)
          this.metricPill('📦', '总数', `${this.totalCount()}`, AppTheme.currentTextMuted)
          if (this.freeSpace() > 0) {
            this.metricPill('💾', '剩余', formatSize(this.freeSpace()), AppTheme.currentTextMuted)
          }
          if (this.ratio() > 0) {
            this.metricPill('⚖️', '分享率', this.ratio().toFixed(2), AppTheme.violet)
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

          Text('等待实时连接')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.currentTextSecondary)
          Text('连接后显示实时速度与累计流量')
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

  @Builder
  private speedTile(icon: string, label: string, total: string, speed: string, color: string, active: boolean, limitText: string, limitEnabled: boolean) {
    Column({ space: 8 }) {
      // 标签行：方向图标 + 名称 + 限速锁
      Row({ space: 4 }) {
        Text(icon)
          .fontSize(12)
          .fontColor(active ? color : AppTheme.textDisabled)
          .fontWeight(FontWeight.Bold)
        Text(label)
          .fontSize(11)
          .fontColor(AppTheme.currentTextMuted)
        Blank()
        if (limitEnabled) {
          Text('🔒')
            .fontSize(9)
        }
      }
      .width('100%')

      // 实时速度大字（核心视觉焦点）
      Text(active ? speed : '--')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(active ? color : AppTheme.currentTextPrimary)
        .maxLines(1)
        .shadow({ radius: active ? 8 : 0, color: active ? AppTheme.tint(color, '40') : '#00000000', offsetY: 0 })

      // 累计总量 + 限速说明
      Row({ space: 4 }) {
        Text(`累计 ${total}`)
          .fontSize(10)
          .fontColor(AppTheme.currentTextMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        if (limitEnabled) {
          Text(`· 限速 ${limitText}`)
            .fontSize(10)
            .fontColor(AppTheme.warning)
            .fontWeight(FontWeight.Medium)
        } else {
          Text('· 不限速')
            .fontSize(10)
            .fontColor(AppTheme.currentTextMuted)
        }
      }
      .width('100%')
    }
    .layoutWeight(1)
    .padding(10)
    .borderRadius(10)
    .backgroundColor(active ? AppTheme.tint(color, '0C') : AppTheme.currentBackground)
    .border({ width: 1, color: active ? AppTheme.tint(color, '26') : AppTheme.currentBorder })
  }

  @Builder
  private metricPill(icon: string, label: string, value: string, color: string) {
    Row({ space: 4 }) {
      Text(icon)
        .fontSize(11)
      Column({ space: 1 }) {
        Text(label)
          .fontSize(8)
          .fontColor(AppTheme.currentTextMuted)
        Text(value)
          .fontSize(11)
          .fontColor(color)
          .fontWeight(FontWeight.Bold)
      }
      .alignItems(HorizontalAlign.Start)
    }
    .padding({ left: 8, right: 10, top: 5, bottom: 5 })
    .borderRadius(10)
    .backgroundColor(AppTheme.tint(color, '0D'))
    .border({ width: 0.5, color: AppTheme.tint(color, '1A') })
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }
}

/**
 * 下载页：下载器列表 + WebSocket 实时速度。
 * 对应 modules/download/download_page.dart 与 downloader_card.dart。
 * 卡片抽成独立 @ComponentV2，@param 传入速度数据驱动刷新。
 */
@ComponentV2
export struct DownloadsPage {
  @Param refreshRevision: number = 0;

  @Monitor('refreshRevision')
  autoRefresh(): void {
    if (!this.loading && !this.pushVisible) this.load(true);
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
  // 速度数据 Map：每帧新引用触发父组件刷新，ForEach 重建卡片
  @Local speedMap: Map<string, DownloaderSpeedData> = new Map();
  private wsClient: WsClient | null = null;
  private wsPollTimer: number = -1;

  aboutToAppear(): void {
    // 优先读启动预加载缓存，实现秒开（无 Loading 闪烁）
    const cached = PreloadService.getDownloaders();
    if (cached.length > 0) {
      this.downloaders = cached;
      this.loading = false;
      this.speedMap = PreloadService.getSpeeds();
    }
    // 无论是否有缓存，都后台刷新一次保证数据最新
    this.load(cached.length > 0);
    this.connectWs();
  }

  aboutToDisappear(): void {
    this.serial++;
    this.disconnectWs();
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
      if (Array.isArray(raw)) {
        const list = (raw as Array<Record<string, Object>>).map(Downloader.fromJson);
        this.downloaders = list;
        this.listVersion++;
        this.error = '';
        // 同步刷新预加载缓存
        PreloadService.updateDownloaders(list);
      }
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
    this.wsClient = new WsClient();
    this.wsClient.connect(API.DOWNLOADER_STATUS_WS, (data: Record<string, Object>) => {
      this.handleWsFrame(data);
    }, 1);
    this.wsPollTimer = setInterval(() => {
      if (this.wsClient !== null) {
        this.wsConnected = this.wsClient.isConnected;
      }
    }, 2000) as number;
  }

  private disconnectWs(): void {
    if (this.wsPollTimer >= 0) {
      clearInterval(this.wsPollTimer);
      this.wsPollTimer = -1;
    }
    if (this.wsClient !== null) {
      this.wsClient.disconnect();
      this.wsClient = null;
    }
  }

  private handleWsFrame(data: Record<string, Object>): void {
    // 更新速度数据，新 Map 引用触发父组件刷新
    const keys = Object.keys(data);
    let changed = false;
    for (const key of keys) {
      const raw = data[key];
      if (raw !== null && raw !== undefined && typeof raw === 'object') {
        const downloader = this.downloaders.find(d => d.matchesWsKey(key));
        if (downloader !== undefined) {
          const parsed = DownloaderSpeedData.fromJson(downloader.id, raw as Record<string, Object>);
          this.speedMap.set(downloader.id, parsed);
          // 同步更新预加载缓存，保证下次进入页面速度数据最新
          PreloadService.updateSpeed(downloader.id, parsed);
          changed = true;
        }
      }
    }
    if (changed) {
      // 新 Map 引用触发 @Local 变化，父组件刷新
      this.speedMap = new Map(this.speedMap);
    }
  }

  @Builder
  private pushSheet() {
    if (this.panel === DownloadPanel.Edit) {
      DownloaderEditor({ initial: this.pushTarget, close: () => this.pushVisible = false, saved: () => {
        this.pushVisible = false;
        PreloadService.clear();
        this.speedMap = new Map();
        this.load();
      } })
    } else if (this.panel === DownloadPanel.Categories) {
      CategorySheet({ downloaderId: this.pushTarget?.id ?? '', close: () => this.pushVisible = false })
    } else {
      PushTorrentSheet({ initialDownloader: this.pushTarget, close: () => this.pushVisible = false })
    }
  }

  build() {
    Column({ space: 8 }) {
      // 顶部状态栏
      Row({ space: 8 }) {
        Row({ space: 4 }) {
          Circle({ width: 8, height: 8 })
            .fill(this.wsConnected ? AppTheme.success : AppTheme.textDisabled)
          Text(this.wsConnected ? '实时连接' : '离线')
            .fontSize(12)
            .fontColor(this.wsConnected ? AppTheme.success : AppTheme.textDisabled)
        }
        Blank()
        Button('刷新')
          .fontSize(12)
          .height(28)
          .fontColor(AppTheme.currentTextMuted)
          .backgroundColor(AppTheme.currentSurface)
          .onClick(() => this.load(true))
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
          Button('添加下载器').height(36).fontSize(13).backgroundColor(AppTheme.currentAccent).onClick(() => {
          this.pushTarget = null;
          this.panel = DownloadPanel.Edit;
          this.pushVisible = true;
        })
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })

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
        EmptyView('暂无下载器，可添加 qBittorrent 或 Transmission')
      } else {
        List({ space: 10 }) {
          ForEach(this.downloaders, (d: Downloader) => {
            ListItem() {
              DownloaderCardItem({
                downloader: d,
                speed: this.speedMap.get(d.id),
                onPanel: (panel: DownloadPanel, downloader: Downloader) => {
                  this.panel = panel;
                  this.pushTarget = downloader;
                  this.pushVisible = true;
                }
              })
            }
          }, (d: Downloader) => `${d.id}-${this.listVersion}`)
        }
        .listDirection(Axis.Vertical)
        .scrollBar(BarState.Auto)
        .padding({ left: 12, right: 12, bottom: 80 })
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.pushVisible, this.pushSheet(), { radius: AppTheme.sheetRadius,
      height: SheetSize.LARGE,
      onDisappear: () => this.pushVisible = false
    })
  }
}
